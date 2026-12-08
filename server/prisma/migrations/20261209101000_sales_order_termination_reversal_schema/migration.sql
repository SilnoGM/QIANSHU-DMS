BEGIN;

-- 撤销销售单终止：记录一次受控回退的幂等事实，并把终止释放的寄仓记录单独标记。
-- 寄仓记录本身仍保持只追加语义：状态从 IN_STORAGE 推进到 VOIDED，快照不变；
-- 具体被哪次回退作废、冲正了哪些资金批次，由下面的关联表证明。
CREATE TABLE "sales_order_termination_reversals" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "sales_order_id" UUID NOT NULL,
  "actor_user_id" UUID NOT NULL,
  "reason" VARCHAR(500) NOT NULL,
  "request_key" UUID NOT NULL,
  "payload_hash" BYTEA NOT NULL,
  "expected_version" INTEGER NOT NULL,
  "result_snapshot" JSONB,
  "applied_at" TIMESTAMPTZ(6),
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "sales_order_termination_reversals_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "sales_order_termination_reversals_expected_version_check" CHECK ("expected_version" >= 1),
  CONSTRAINT "sales_order_termination_reversals_hash_length_check" CHECK (octet_length("payload_hash") = 32),
  CONSTRAINT "sales_order_termination_reversals_reason_nonblank_check" CHECK ("reason" !~ '^[[:space:]]*$')
);

CREATE UNIQUE INDEX "sales_order_termination_reversals_actor_request_key"
  ON "sales_order_termination_reversals" ("actor_user_id", "request_key");
-- 同一销售单只允许一次撤销终止；失败事务整体回滚，不会留下占位行。
CREATE UNIQUE INDEX "sales_order_termination_reversals_order_key"
  ON "sales_order_termination_reversals" ("sales_order_id");
CREATE INDEX "sales_order_termination_reversals_order_created_idx"
  ON "sales_order_termination_reversals" ("sales_order_id", "created_at" DESC, "id" DESC);

ALTER TABLE "sales_order_termination_reversals"
  ADD CONSTRAINT "sales_order_termination_reversals_sales_order_id_fkey"
  FOREIGN KEY ("sales_order_id") REFERENCES "sales_orders" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;
ALTER TABLE "sales_order_termination_reversals"
  ADD CONSTRAINT "sales_order_termination_reversals_actor_user_id_fkey"
  FOREIGN KEY ("actor_user_id") REFERENCES "users" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

CREATE TABLE "sales_order_termination_reversal_records" (
  "reversal_id" UUID NOT NULL,
  "storage_record_id" UUID NOT NULL,
  "shipment_id" UUID NOT NULL,
  "cost_fund_batch_id" UUID,
  "reversal_fund_batch_id" UUID,
  "amount_cny" NUMERIC(30, 2) NOT NULL DEFAULT 0,
  CONSTRAINT "sales_order_termination_reversal_records_pkey" PRIMARY KEY ("reversal_id", "storage_record_id"),
  CONSTRAINT "sales_order_termination_reversal_records_amount_check" CHECK ("amount_cny" >= 0)
);

-- 一条寄仓记录只能被一次撤销终止作废，纠正计划据此区分“受控作废”与来源不明的 VOIDED。
CREATE UNIQUE INDEX "sales_order_termination_reversal_records_storage_key"
  ON "sales_order_termination_reversal_records" ("storage_record_id");
CREATE INDEX "sales_order_termination_reversal_records_reversal_idx"
  ON "sales_order_termination_reversal_records" ("reversal_id");

ALTER TABLE "sales_order_termination_reversal_records"
  ADD CONSTRAINT "sales_order_termination_reversal_records_reversal_id_fkey"
  FOREIGN KEY ("reversal_id") REFERENCES "sales_order_termination_reversals" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;
ALTER TABLE "sales_order_termination_reversal_records"
  ADD CONSTRAINT "sales_order_termination_reversal_records_storage_record_id_fkey"
  FOREIGN KEY ("storage_record_id") REFERENCES "shipment_storage_records" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;
ALTER TABLE "sales_order_termination_reversal_records"
  ADD CONSTRAINT "sales_order_termination_reversal_records_shipment_id_fkey"
  FOREIGN KEY ("shipment_id") REFERENCES "purchase_order_parts" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;
ALTER TABLE "sales_order_termination_reversal_records"
  ADD CONSTRAINT "sales_order_termination_reversal_records_cost_fund_batch_id_fkey"
  FOREIGN KEY ("cost_fund_batch_id") REFERENCES "fund_posting_batches" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;
ALTER TABLE "sales_order_termination_reversal_records"
  ADD CONSTRAINT "sales_order_termination_reversal_records_reversal_fund_batch_id_fkey"
  FOREIGN KEY ("reversal_fund_batch_id") REFERENCES "fund_posting_batches" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

-- 只授予内置系统管理员：撤销终止会重开终态订单并冲正资金，不能通过角色管理下放。
INSERT INTO "permissions" (
  "id",
  "code",
  "name",
  "description",
  "system_only"
)
VALUES (
  '00000000-0000-4000-8000-000000002469',
  'sales-orders:reverse-termination',
  '撤销销售单终止',
  '将误终止且已释放寄仓的销售单退回待采购，并冲正寄仓成本退还；仅系统管理员可用',
  true
);

INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE permission."code" = 'sales-orders:reverse-termination'
  AND role."code" = 'system_admin';

-- 寄仓释放资金允许全额反向：原 BUSINESS 形状保持不变；REVERSAL 只开放
-- SHIPMENT_STORAGE.RELEASE_VOID 一个 consumer，且金额必须为负、必须指向原批次。
ALTER TABLE "fund_posting_batches"
  DROP CONSTRAINT "fund_posting_batches_shipment_storage_shape_check";
ALTER TABLE "fund_posting_batches"
  ADD CONSTRAINT "fund_posting_batches_shipment_storage_shape_check" CHECK (
    "business_source_code_snapshot" IS DISTINCT FROM 'SHIPMENT_STORAGE'
    OR (
      (
        "kind" = 'BUSINESS'
        AND "actor_user_id" IS NOT NULL
        AND "user_id" IS NOT NULL
        AND "user_share_rate_snapshot" IS NOT NULL
        AND "company_share_rate_snapshot" IS NOT NULL
        AND "user_share_rate_snapshot" BETWEEN 0 AND 100
        AND "company_share_rate_snapshot" BETWEEN 0 AND 100
        AND "user_share_rate_snapshot" + "company_share_rate_snapshot" = 100
        AND "business_amount" > 0
        AND (
          (
            "consumer_code" = 'SHIPMENT_STORAGE.RELEASE'
            AND "posting_type_code_snapshot" = 'SHIPMENT_STORAGE_RELEASE'
          )
          OR (
            "consumer_code" = 'SHIPMENT_STORAGE.CLAIM'
            AND "posting_type_code_snapshot" = 'SHIPMENT_STORAGE_CLAIM'
          )
        )
      )
      OR (
        "kind" = 'REVERSAL'
        AND "actor_user_id" IS NOT NULL
        AND "user_id" IS NOT NULL
        AND "user_share_rate_snapshot" IS NOT NULL
        AND "company_share_rate_snapshot" IS NOT NULL
        AND "user_share_rate_snapshot" BETWEEN 0 AND 100
        AND "company_share_rate_snapshot" BETWEEN 0 AND 100
        AND "user_share_rate_snapshot" + "company_share_rate_snapshot" = 100
        AND "business_amount" < 0
        AND "consumer_code" = 'SHIPMENT_STORAGE.RELEASE_VOID'
        AND "posting_type_code_snapshot" = 'SHIPMENT_STORAGE_RELEASE'
        AND "reversal_of_batch_id" IS NOT NULL
      )
    )
  );

-- MigrationSelfCheck
DO $$
DECLARE
  actual_count INTEGER;
  expected_count INTEGER;
  constraint_definition TEXT;
BEGIN
  IF (SELECT count(*) FROM pg_class AS table_entry
      JOIN pg_namespace AS namespace_entry ON namespace_entry.oid = table_entry.relnamespace
      WHERE namespace_entry.nspname = current_schema()
        AND table_entry.relkind = 'r'
        AND table_entry.relname IN (
          'sales_order_termination_reversals',
          'sales_order_termination_reversal_records'
        )) <> 2
  THEN
    RAISE EXCEPTION 'sales order termination reversal migration invariant mismatch: tables missing';
  END IF;

  IF (SELECT count(*) FROM pg_indexes
      WHERE schemaname = current_schema()
        AND tablename = 'sales_order_termination_reversals'
        AND indexname IN (
          'sales_order_termination_reversals_actor_request_key',
          'sales_order_termination_reversals_order_key'
        )) <> 2
  THEN
    RAISE EXCEPTION 'sales order termination reversal migration invariant mismatch: reversal unique indexes';
  END IF;

  IF (SELECT count(*) FROM pg_indexes
      WHERE schemaname = current_schema()
        AND tablename = 'sales_order_termination_reversal_records'
        AND indexname = 'sales_order_termination_reversal_records_storage_key') <> 1
  THEN
    RAISE EXCEPTION 'sales order termination reversal migration invariant mismatch: storage marker index';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "permissions"
  WHERE "id" = '00000000-0000-4000-8000-000000002469'
    AND "code" = 'sales-orders:reverse-termination'
    AND "system_only" = true;
  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'sales order termination reversal migration invariant mismatch: permission catalog';
  END IF;

  SELECT count(*)::integer
  INTO expected_count
  FROM "roles"
  WHERE "code" = 'system_admin';

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE permission."code" = 'sales-orders:reverse-termination'
    AND role."code" = 'system_admin';
  IF actual_count <> expected_count THEN
    RAISE EXCEPTION 'sales order termination reversal migration invariant mismatch: system admin grant';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE permission."code" = 'sales-orders:reverse-termination'
    AND role."code" <> 'system_admin';
  IF actual_count <> 0 THEN
    RAISE EXCEPTION 'sales order termination reversal migration invariant mismatch: unexpected grant';
  END IF;

  SELECT pg_get_constraintdef(oid)
  INTO constraint_definition
  FROM pg_constraint
  WHERE conrelid = 'fund_posting_batches'::regclass
    AND conname = 'fund_posting_batches_shipment_storage_shape_check';
  IF constraint_definition IS NULL
    OR constraint_definition NOT LIKE '%SHIPMENT_STORAGE.RELEASE_VOID%'
    OR constraint_definition NOT LIKE '%REVERSAL%'
    OR constraint_definition NOT LIKE '%SHIPMENT_STORAGE.RELEASE%'
    OR constraint_definition NOT LIKE '%SHIPMENT_STORAGE.CLAIM%'
  THEN
    RAISE EXCEPTION 'sales order termination reversal migration invariant mismatch: fund reversal constraint';
  END IF;
END
$$;

COMMIT;
