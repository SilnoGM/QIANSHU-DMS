BEGIN;

-- 海快与海运柜次完全分表：顺联航、优集各自一张行表与一张结算表。
-- 行表同时承载「发海快写入的 DMS 段」与「账单导入/手工补全的账单段」，逐行核对与结算。
CREATE TYPE "sea_express_vendor" AS ENUM ('SLH', 'YOUJI');
CREATE TYPE "sea_express_row_status" AS ENUM ('DISPATCHED', 'BILL_ONLY', 'BILLED', 'SETTLED', 'VOID');
CREATE TYPE "sea_express_settlement_status" AS ENUM ('ACTIVE', 'REVERSED');
CREATE TYPE "sea_express_settlement_basis" AS ENUM ('SHIPMENT', 'COMPANY');
CREATE TYPE "sea_express_rate_source" AS ENUM ('EMBEDDED', 'SYSTEM', 'MANUAL');

-- 代收回填来源与审计事件追加在枚举末尾；本迁移只新增，不在同一事务内使用新值。
ALTER TYPE "sales_order_payment_origin" ADD VALUE 'SEA_EXPRESS_COD_SETTLEMENT';
ALTER TYPE "audit_event_type" ADD VALUE 'SEA_EXPRESS_DISPATCHED';
ALTER TYPE "audit_event_type" ADD VALUE 'SEA_EXPRESS_VOIDED';
ALTER TYPE "audit_event_type" ADD VALUE 'SEA_EXPRESS_BILL_IMPORTED';
ALTER TYPE "audit_event_type" ADD VALUE 'SEA_EXPRESS_ROW_UPDATED';
ALTER TYPE "audit_event_type" ADD VALUE 'SEA_EXPRESS_ROW_LINKED';
ALTER TYPE "audit_event_type" ADD VALUE 'SEA_EXPRESS_SETTLED';
ALTER TYPE "audit_event_type" ADD VALUE 'SEA_EXPRESS_SETTLEMENT_REVERSED';

-- 货件上的海快事实：与装柜事实并列，驱动在途视图、签收资格与订单回退。
ALTER TABLE "purchase_order_parts"
  ADD COLUMN "sea_express_dispatched_at" TIMESTAMPTZ(6),
  ADD COLUMN "sea_express_dispatched_by_id" UUID,
  ADD COLUMN "sea_express_dispatched_recorded_at" TIMESTAMPTZ(6),
  ADD COLUMN "sea_express_vendor" "sea_express_vendor";

ALTER TABLE "purchase_order_parts"
  ADD CONSTRAINT "purchase_order_parts_sea_express_dispatched_by_id_fkey"
  FOREIGN KEY ("sea_express_dispatched_by_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

CREATE TABLE "slh_sea_express_rows" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "status" "sea_express_row_status" NOT NULL DEFAULT 'DISPATCHED',
  "shipment_id" UUID,
  "shipment_no" VARCHAR(64),
  "warehouse_value" VARCHAR(64),
  "warehouse_label_snapshot" VARCHAR(128),
  "customer_name" VARCHAR(128),
  "recipient_name" VARCHAR(128),
  "recipient_phone" VARCHAR(64),
  "recipient_address" VARCHAR(1000),
  "product_names" VARCHAR(1000),
  "sales_order_id" UUID,
  "sales_order_no" VARCHAR(64),
  "issuer_user_id" UUID,
  "issuer_display_name" VARCHAR(128),
  "dispatched_by_id" UUID,
  "dispatched_at" TIMESTAMPTZ(6),
  "cod_amount_twd_snapshot" NUMERIC(30,2),
  "loading_date" DATE,
  "transport_mode" VARCHAR(64) NOT NULL DEFAULT '海快',
  "warehouse_receipt_reference" VARCHAR(64),
  "carrier_mark_text" VARCHAR(255),
  "goods_name" VARCHAR(1000),
  "package_count" INTEGER,
  "gross_weight_kg" NUMERIC(18,2),
  "dimensions_raw" VARCHAR(100),
  "unit_price_amount" NUMERIC(30,2),
  "volume_cai" NUMERIC(24,2),
  "freight_amount_cny" NUMERIC(30,2),
  "tax_amount_twd" NUMERIC(30,2),
  "oversize_amount_twd" NUMERIC(30,2),
  "cod_amount_twd" NUMERIC(30,2),
  "cod_handling_amount_twd" NUMERIC(30,2),
  "delivery_fee_cny" NUMERIC(30,2),
  "payable_net_amount_cny" NUMERIC(30,2),
  "recipient_info_raw" VARCHAR(2000),
  "bill_embedded_rate" NUMERIC(30,4),
  "cod_current_amount_twd" NUMERIC(30,2),
  "cod_difference_amount_twd" NUMERIC(30,2),
  "source_file_name" VARCHAR(255),
  "source_row_number" INTEGER,
  "bill_imported_at" TIMESTAMPTZ(6),
  "bill_imported_by_id" UUID,
  "bill_overwrite_history" JSONB,
  "reconciled_at" TIMESTAMPTZ(6),
  "reconciled_by_id" UUID,
  "settled_at" TIMESTAMPTZ(6),
  "settled_by_id" UUID,
  "voided_at" TIMESTAMPTZ(6),
  "voided_by_id" UUID,
  "void_reason" VARCHAR(500),
  "version" INTEGER NOT NULL DEFAULT 1,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "slh_sea_express_rows_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "youji_sea_express_rows" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "status" "sea_express_row_status" NOT NULL DEFAULT 'DISPATCHED',
  "shipment_id" UUID,
  "shipment_no" VARCHAR(64),
  "warehouse_value" VARCHAR(64),
  "warehouse_label_snapshot" VARCHAR(128),
  "customer_name" VARCHAR(128),
  "recipient_name" VARCHAR(128),
  "recipient_phone" VARCHAR(64),
  "recipient_address" VARCHAR(1000),
  "product_names" VARCHAR(1000),
  "sales_order_id" UUID,
  "sales_order_no" VARCHAR(64),
  "issuer_user_id" UUID,
  "issuer_display_name" VARCHAR(128),
  "dispatched_by_id" UUID,
  "dispatched_at" TIMESTAMPTZ(6),
  "cod_amount_twd_snapshot" NUMERIC(30,2),
  "loading_date" DATE,
  "transport_mode" VARCHAR(64) NOT NULL DEFAULT '海快',
  "warehouse_receipt_reference" VARCHAR(64),
  "carrier_mark_text" VARCHAR(255),
  "goods_name" VARCHAR(1000),
  "package_count" INTEGER,
  "gross_weight_kg" NUMERIC(18,2),
  "dimensions_raw" VARCHAR(100),
  "unit_price_amount" NUMERIC(30,2),
  "volume_cai" NUMERIC(24,2),
  "freight_amount_cny" NUMERIC(30,2),
  "tax_amount_twd" NUMERIC(30,2),
  "oversize_amount_twd" NUMERIC(30,2),
  "cod_amount_twd" NUMERIC(30,2),
  "cod_handling_amount_twd" NUMERIC(30,2),
  "delivery_fee_cny" NUMERIC(30,2),
  "payable_net_amount_cny" NUMERIC(30,2),
  "recipient_info_raw" VARCHAR(2000),
  "bill_embedded_rate" NUMERIC(30,4),
  "cod_current_amount_twd" NUMERIC(30,2),
  "cod_difference_amount_twd" NUMERIC(30,2),
  "source_file_name" VARCHAR(255),
  "source_row_number" INTEGER,
  "bill_imported_at" TIMESTAMPTZ(6),
  "bill_imported_by_id" UUID,
  "bill_overwrite_history" JSONB,
  "reconciled_at" TIMESTAMPTZ(6),
  "reconciled_by_id" UUID,
  "settled_at" TIMESTAMPTZ(6),
  "settled_by_id" UUID,
  "voided_at" TIMESTAMPTZ(6),
  "voided_by_id" UUID,
  "void_reason" VARCHAR(500),
  "version" INTEGER NOT NULL DEFAULT 1,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "youji_sea_express_rows_pkey" PRIMARY KEY ("id")
);

ALTER TABLE "slh_sea_express_rows"
  ADD CONSTRAINT "slh_sea_express_rows_shipment_id_fkey"
  FOREIGN KEY ("shipment_id") REFERENCES "purchase_order_parts"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "slh_sea_express_rows"
  ADD CONSTRAINT "slh_sea_express_rows_sales_order_id_fkey"
  FOREIGN KEY ("sales_order_id") REFERENCES "sales_orders"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "youji_sea_express_rows"
  ADD CONSTRAINT "youji_sea_express_rows_shipment_id_fkey"
  FOREIGN KEY ("shipment_id") REFERENCES "purchase_order_parts"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "youji_sea_express_rows"
  ADD CONSTRAINT "youji_sea_express_rows_sales_order_id_fkey"
  FOREIGN KEY ("sales_order_id") REFERENCES "sales_orders"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

CREATE INDEX "slh_sea_express_rows_status_dispatched_idx"
  ON "slh_sea_express_rows"("status", "dispatched_at" DESC, "id" DESC);
CREATE INDEX "slh_sea_express_rows_shipment_idx" ON "slh_sea_express_rows"("shipment_id");
CREATE INDEX "slh_sea_express_rows_receipt_idx" ON "slh_sea_express_rows"("warehouse_receipt_reference");

CREATE INDEX "youji_sea_express_rows_status_dispatched_idx"
  ON "youji_sea_express_rows"("status", "dispatched_at" DESC, "id" DESC);
CREATE INDEX "youji_sea_express_rows_shipment_idx" ON "youji_sea_express_rows"("shipment_id");
CREATE INDEX "youji_sea_express_rows_receipt_idx" ON "youji_sea_express_rows"("warehouse_receipt_reference");

-- 一个货件在同一渠道只能有一条有效海快行；作废后允许重新发海快。
CREATE UNIQUE INDEX "slh_sea_express_rows_active_shipment_key"
  ON "slh_sea_express_rows"("shipment_id")
  WHERE "status" <> 'VOID' AND "shipment_id" IS NOT NULL;
CREATE UNIQUE INDEX "youji_sea_express_rows_active_shipment_key"
  ON "youji_sea_express_rows"("shipment_id")
  WHERE "status" <> 'VOID' AND "shipment_id" IS NOT NULL;

-- 账单重复导入的幂等键：同一渠道内（入仓单号, 承运商唛头）唯一；同一文件重复导入走覆盖并留痕。
CREATE UNIQUE INDEX "slh_sea_express_rows_bill_key"
  ON "slh_sea_express_rows"("warehouse_receipt_reference", "carrier_mark_text")
  WHERE "status" <> 'VOID'
    AND "warehouse_receipt_reference" IS NOT NULL
    AND "carrier_mark_text" IS NOT NULL;
CREATE UNIQUE INDEX "youji_sea_express_rows_bill_key"
  ON "youji_sea_express_rows"("warehouse_receipt_reference", "carrier_mark_text")
  WHERE "status" <> 'VOID'
    AND "warehouse_receipt_reference" IS NOT NULL
    AND "carrier_mark_text" IS NOT NULL;

CREATE TABLE "slh_sea_express_settlements" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "row_id" UUID NOT NULL,
  "status" "sea_express_settlement_status" NOT NULL DEFAULT 'ACTIVE',
  "basis" "sea_express_settlement_basis" NOT NULL,
  "sales_order_id" UUID,
  "rate_source" "sea_express_rate_source" NOT NULL,
  "bill_embedded_rate" NUMERIC(30,4),
  "settlement_rate" NUMERIC(30,4) NOT NULL,
  "cod_amount_twd" NUMERIC(30,2),
  "ntd_surcharge_amount_twd" NUMERIC(30,2),
  "payable_amount_cny" NUMERIC(30,2),
  "settlement_amount_cny" NUMERIC(30,2),
  "allocation_snapshot" JSONB,
  "posting_batch_ids" JSONB,
  "request_key" VARCHAR(128) NOT NULL,
  "created_by_id" UUID NOT NULL,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "reversed_at" TIMESTAMPTZ(6),
  "reversed_by_id" UUID,
  "reversal_reason" VARCHAR(500),
  "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "slh_sea_express_settlements_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "youji_sea_express_settlements" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "row_id" UUID NOT NULL,
  "status" "sea_express_settlement_status" NOT NULL DEFAULT 'ACTIVE',
  "basis" "sea_express_settlement_basis" NOT NULL,
  "sales_order_id" UUID,
  "rate_source" "sea_express_rate_source" NOT NULL,
  "bill_embedded_rate" NUMERIC(30,4),
  "settlement_rate" NUMERIC(30,4) NOT NULL,
  "cod_amount_twd" NUMERIC(30,2),
  "ntd_surcharge_amount_twd" NUMERIC(30,2),
  "payable_amount_cny" NUMERIC(30,2),
  "settlement_amount_cny" NUMERIC(30,2),
  "allocation_snapshot" JSONB,
  "posting_batch_ids" JSONB,
  "request_key" VARCHAR(128) NOT NULL,
  "created_by_id" UUID NOT NULL,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "reversed_at" TIMESTAMPTZ(6),
  "reversed_by_id" UUID,
  "reversal_reason" VARCHAR(500),
  "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "youji_sea_express_settlements_pkey" PRIMARY KEY ("id")
);

ALTER TABLE "slh_sea_express_settlements"
  ADD CONSTRAINT "slh_sea_express_settlements_row_id_fkey"
  FOREIGN KEY ("row_id") REFERENCES "slh_sea_express_rows"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "slh_sea_express_settlements"
  ADD CONSTRAINT "slh_sea_express_settlements_sales_order_id_fkey"
  FOREIGN KEY ("sales_order_id") REFERENCES "sales_orders"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "youji_sea_express_settlements"
  ADD CONSTRAINT "youji_sea_express_settlements_row_id_fkey"
  FOREIGN KEY ("row_id") REFERENCES "youji_sea_express_rows"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "youji_sea_express_settlements"
  ADD CONSTRAINT "youji_sea_express_settlements_sales_order_id_fkey"
  FOREIGN KEY ("sales_order_id") REFERENCES "sales_orders"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

CREATE UNIQUE INDEX "slh_sea_express_settlements_row_request_key"
  ON "slh_sea_express_settlements"("row_id", "request_key");
CREATE UNIQUE INDEX "youji_sea_express_settlements_row_request_key"
  ON "youji_sea_express_settlements"("row_id", "request_key");

CREATE INDEX "slh_sea_express_settlements_row_status_idx"
  ON "slh_sea_express_settlements"("row_id", "status");
CREATE INDEX "youji_sea_express_settlements_row_status_idx"
  ON "youji_sea_express_settlements"("row_id", "status");

-- 同一行同一时刻只允许一条有效结算；撤销后保留历史，允许重新结算。
CREATE UNIQUE INDEX "slh_sea_express_settlements_active_row_key"
  ON "slh_sea_express_settlements"("row_id")
  WHERE "status" = 'ACTIVE';
CREATE UNIQUE INDEX "youji_sea_express_settlements_active_row_key"
  ON "youji_sea_express_settlements"("row_id")
  WHERE "status" = 'ACTIVE';

-- 代收回填：海运、顺联航海快、优集海快三个锚点最多一个非空。
ALTER TABLE "sales_order_payments"
  ADD COLUMN "slh_sea_express_settlement_id" UUID,
  ADD COLUMN "youji_sea_express_settlement_id" UUID;

CREATE UNIQUE INDEX "sales_order_payments_slh_sea_express_settlement_key"
  ON "sales_order_payments"("slh_sea_express_settlement_id");
CREATE UNIQUE INDEX "sales_order_payments_youji_sea_express_settlement_key"
  ON "sales_order_payments"("youji_sea_express_settlement_id");

ALTER TABLE "sales_order_payments"
  ADD CONSTRAINT "sales_order_payments_slh_sea_express_settlement_id_fkey"
  FOREIGN KEY ("slh_sea_express_settlement_id") REFERENCES "slh_sea_express_settlements"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "sales_order_payments"
  ADD CONSTRAINT "sales_order_payments_youji_sea_express_settlement_id_fkey"
  FOREIGN KEY ("youji_sea_express_settlement_id") REFERENCES "youji_sea_express_settlements"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "sales_order_payments"
  ADD CONSTRAINT "sales_order_payments_settlement_origin_check" CHECK (
    (
      CASE WHEN "slh_reconciliation_settlement_id" IS NULL THEN 0 ELSE 1 END
      + CASE WHEN "slh_sea_express_settlement_id" IS NULL THEN 0 ELSE 1 END
      + CASE WHEN "youji_sea_express_settlement_id" IS NULL THEN 0 ELSE 1 END
    ) <= 1
  );

-- 海快权限：发海快/作废归采运与运营，账单导入/核对/结算/撤销归财务。
INSERT INTO "permissions" ("id", "code", "name", "description", "system_only")
VALUES
  ('00000000-0000-4000-8000-000000002460', 'sea-express:read', '查看海快', '查看顺联航与优集海快出货登记、账单与结算状态', false),
  ('00000000-0000-4000-8000-000000002461', 'sea-express:dispatch', '发海快', '在到仓货件与采运货件页登记海快出货', false),
  ('00000000-0000-4000-8000-000000002462', 'sea-express:void', '作废海快出货', '在未对账前作废误发的海快登记', false),
  ('00000000-0000-4000-8000-000000002463', 'sea-express:reconcile', '海快账单对账', '导入账单、补全账单信息并关联货件', false),
  ('00000000-0000-4000-8000-000000002464', 'sea-express:settle', '海快结算', '逐行确认结算并触发资金入账', false),
  ('00000000-0000-4000-8000-000000002465', 'sea-express:settle-reverse', '撤销海快结算', '冲正已入账的海快结算并作废代收回填', false);

INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
JOIN "permissions" AS permission
  ON permission."code" IN ('sea-express:read', 'sea-express:dispatch', 'sea-express:void')
WHERE role."code" IN ('operations_staff', 'purchasing_staff')
ON CONFLICT DO NOTHING;

INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
JOIN "permissions" AS permission
  ON permission."code" IN (
    'sea-express:read', 'sea-express:reconcile', 'sea-express:settle', 'sea-express:settle-reverse'
  )
WHERE role."code" = 'finance_staff'
ON CONFLICT DO NOTHING;

INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE role."code" = 'system_admin'
  AND permission."id" IN (
    '00000000-0000-4000-8000-000000002460',
    '00000000-0000-4000-8000-000000002461',
    '00000000-0000-4000-8000-000000002462',
    '00000000-0000-4000-8000-000000002463',
    '00000000-0000-4000-8000-000000002464',
    '00000000-0000-4000-8000-000000002465'
  )
ON CONFLICT DO NOTHING;

-- 迁移自检：表、关键索引、权限目录与角色授权，任一缺失即整体回滚。
-- MigrationSelfCheck
DO $$
DECLARE
  actual_count INTEGER;
  granted_count INTEGER;
BEGIN
  SELECT count(*)::integer INTO actual_count
  FROM information_schema.tables
  WHERE table_schema = current_schema()
    AND table_name IN (
      'slh_sea_express_rows', 'youji_sea_express_rows',
      'slh_sea_express_settlements', 'youji_sea_express_settlements'
    );
  IF actual_count <> 4 THEN
    RAISE EXCEPTION 'sea express migration invariant mismatch: tables';
  END IF;

  SELECT count(*)::integer INTO actual_count
  FROM pg_indexes
  WHERE schemaname = current_schema()
    AND indexname IN (
      'slh_sea_express_rows_active_shipment_key',
      'youji_sea_express_rows_active_shipment_key',
      'slh_sea_express_rows_bill_key',
      'youji_sea_express_rows_bill_key',
      'slh_sea_express_settlements_active_row_key',
      'youji_sea_express_settlements_active_row_key'
    );
  IF actual_count <> 6 THEN
    RAISE EXCEPTION 'sea express migration invariant mismatch: partial indexes';
  END IF;

  SELECT count(*)::integer INTO actual_count
  FROM "permissions"
  WHERE "code" IN (
    'sea-express:read', 'sea-express:dispatch', 'sea-express:void',
    'sea-express:reconcile', 'sea-express:settle', 'sea-express:settle-reverse'
  );
  IF actual_count <> 6 THEN
    RAISE EXCEPTION 'sea express migration invariant mismatch: permissions';
  END IF;

  -- 业务角色由 seed 创建；空库迁移只校验已存在角色的授权，缺角色时跳过。
  IF EXISTS (SELECT 1 FROM "roles" WHERE "code" = 'finance_staff') THEN
    SELECT count(*)::integer INTO granted_count
    FROM "role_permissions" AS grant_row
    JOIN "roles" AS role ON role."id" = grant_row."role_id"
    JOIN "permissions" AS permission ON permission."id" = grant_row."permission_id"
    WHERE role."code" = 'finance_staff'
      AND permission."code" IN (
        'sea-express:read', 'sea-express:reconcile', 'sea-express:settle', 'sea-express:settle-reverse'
      );
    IF granted_count <> 4 THEN
      RAISE EXCEPTION 'sea express migration invariant mismatch: finance grants';
    END IF;
  END IF;

  IF EXISTS (SELECT 1 FROM "roles" WHERE "code" = 'operations_staff') THEN
    SELECT count(*)::integer INTO granted_count
    FROM "role_permissions" AS grant_row
    JOIN "roles" AS role ON role."id" = grant_row."role_id"
    JOIN "permissions" AS permission ON permission."id" = grant_row."permission_id"
    WHERE role."code" = 'operations_staff'
      AND permission."code" IN (
        'sea-express:read', 'sea-express:dispatch', 'sea-express:void'
      );
    IF granted_count <> 3 THEN
      RAISE EXCEPTION 'sea express migration invariant mismatch: operations dispatch grants';
    END IF;
  END IF;

  IF EXISTS (SELECT 1 FROM "roles" WHERE "code" = 'purchasing_staff') THEN
    SELECT count(*)::integer INTO granted_count
    FROM "role_permissions" AS grant_row
    JOIN "roles" AS role ON role."id" = grant_row."role_id"
    JOIN "permissions" AS permission ON permission."id" = grant_row."permission_id"
    WHERE role."code" = 'purchasing_staff'
      AND permission."code" IN (
        'sea-express:read', 'sea-express:dispatch', 'sea-express:void'
      );
    IF granted_count <> 3 THEN
      RAISE EXCEPTION 'sea express migration invariant mismatch: purchasing dispatch grants';
    END IF;
  END IF;
END $$;

COMMIT;
