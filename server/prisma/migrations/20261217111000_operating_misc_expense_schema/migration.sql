BEGIN;

-- 运营杂费：财务直接录入即入账并上传付款截图；按类别映射或「其他」选择的结算方式
-- 对用户与公司/仅公司/仅用户账户过账，每名结算对象一条资金批次。入账后只能整单作废冲正。
CREATE TYPE "operating_misc_expense_category" AS ENUM (
  'AD_ACCOUNT_OPENING',
  'ACCOUNT_PAGE_BM_LINE',
  'UNBAN_CERTIFICATION',
  'REPAIR',
  'RENT_PROPERTY',
  'UTILITY_AIRCON_HEAT',
  'OFFICE_DRINKING_WATER',
  'PUBLIC_VPN',
  'TAIWAN_ACCOUNT_TRANSFER',
  'MACHINE_VIEWING_SHARED',
  'OTHER'
);

CREATE TYPE "operating_misc_expense_settlement_mode" AS ENUM (
  'USER_COMPANY_SHARE',
  'COMPANY_FULL',
  'USER_FULL'
);

CREATE TYPE "operating_misc_expense_status" AS ENUM (
  'POSTED',
  'VOIDED'
);

CREATE TABLE "operating_misc_expenses" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "expense_no" VARCHAR(64) NOT NULL,
  "numbering_issuance_id" UUID NOT NULL,
  "category" "operating_misc_expense_category" NOT NULL,
  "settlement_mode" "operating_misc_expense_settlement_mode" NOT NULL,
  "total_amount_cny" DECIMAL(30, 2) NOT NULL,
  "remark" VARCHAR(500),
  "payment_proof_media_asset_id" UUID NOT NULL,
  "status" "operating_misc_expense_status" NOT NULL DEFAULT 'POSTED',
  "submitted_by_user_id" UUID NOT NULL,
  "submitted_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "voided_at" TIMESTAMPTZ(6),
  "voided_by_user_id" UUID,
  "void_reason" VARCHAR(500),
  "request_key_hash" BYTEA NOT NULL,
  "request_fingerprint_hash" BYTEA NOT NULL,
  "version" INTEGER NOT NULL DEFAULT 1,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

  CONSTRAINT "operating_misc_expenses_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "operating_misc_expenses_number_format_check"
    CHECK ("expense_no" ~ '^[A-Z0-9_./-]{1,64}$'),
  CONSTRAINT "operating_misc_expenses_total_amount_check"
    CHECK ("total_amount_cny" > 0 AND "total_amount_cny" = round("total_amount_cny", 2)),
  CONSTRAINT "operating_misc_expenses_remark_shape_check"
    CHECK ("remark" IS NULL OR ("remark" = btrim("remark") AND length("remark") BETWEEN 1 AND 500)),
  CONSTRAINT "operating_misc_expenses_void_reason_shape_check"
    CHECK ("void_reason" IS NULL OR ("void_reason" = btrim("void_reason") AND length("void_reason") > 0)),
  CONSTRAINT "operating_misc_expenses_request_key_hash_check"
    CHECK (octet_length("request_key_hash") = 32),
  CONSTRAINT "operating_misc_expenses_request_fingerprint_hash_check"
    CHECK (octet_length("request_fingerprint_hash") = 32),
  CONSTRAINT "operating_misc_expenses_version_positive_check"
    CHECK ("version" >= 1),
  -- 固定类别只允许对应结算方式；只有 OTHER 可在三种方式中任选。
  CONSTRAINT "operating_misc_expenses_category_mode_shape_check"
    CHECK (
      (
        "category" = 'OTHER'
        AND "settlement_mode" IN ('USER_COMPANY_SHARE', 'COMPANY_FULL', 'USER_FULL')
      )
      OR (
        "category" IN ('RENT_PROPERTY', 'UTILITY_AIRCON_HEAT', 'OFFICE_DRINKING_WATER')
        AND "settlement_mode" = 'COMPANY_FULL'
      )
      OR (
        "category" IN (
          'AD_ACCOUNT_OPENING',
          'ACCOUNT_PAGE_BM_LINE',
          'UNBAN_CERTIFICATION',
          'REPAIR',
          'PUBLIC_VPN',
          'TAIWAN_ACCOUNT_TRANSFER',
          'MACHINE_VIEWING_SHARED'
        )
        AND "settlement_mode" = 'USER_COMPANY_SHARE'
      )
    ),
  CONSTRAINT "operating_misc_expenses_void_shape_check"
    CHECK (
      (
        "status" = 'POSTED'
        AND "voided_at" IS NULL
        AND "voided_by_user_id" IS NULL
        AND "void_reason" IS NULL
      )
      OR (
        "status" = 'VOIDED'
        AND "voided_at" IS NOT NULL
        AND "voided_by_user_id" IS NOT NULL
        AND "void_reason" IS NOT NULL
      )
    )
);

CREATE TABLE "operating_misc_expense_postings" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "expense_id" UUID NOT NULL,
  "user_id" UUID,
  "amount" DECIMAL(30, 2) NOT NULL,
  "sort_order" SMALLINT NOT NULL,
  "fund_posting_batch_id" UUID NOT NULL,
  "fund_reversal_batch_id" UUID,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

  CONSTRAINT "operating_misc_expense_postings_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "operating_misc_expense_postings_amount_check"
    CHECK ("amount" > 0 AND "amount" = round("amount", 2)),
  CONSTRAINT "operating_misc_expense_postings_sort_order_check"
    CHECK ("sort_order" >= 0)
);

CREATE UNIQUE INDEX "operating_misc_expenses_number_key"
  ON "operating_misc_expenses" ("expense_no");
CREATE UNIQUE INDEX "operating_misc_expenses_issuance_key"
  ON "operating_misc_expenses" ("numbering_issuance_id");
CREATE UNIQUE INDEX "operating_misc_expenses_proof_key"
  ON "operating_misc_expenses" ("payment_proof_media_asset_id");
CREATE UNIQUE INDEX "operating_misc_expenses_submitter_request_key"
  ON "operating_misc_expenses" ("submitted_by_user_id", "request_key_hash");
CREATE INDEX "operating_misc_expenses_status_submitted_idx"
  ON "operating_misc_expenses" ("status", "submitted_at" DESC, "id" DESC);
CREATE INDEX "operating_misc_expenses_category_submitted_idx"
  ON "operating_misc_expenses" ("category", "submitted_at" DESC, "id" DESC);
CREATE INDEX "operating_misc_expenses_submitter_submitted_idx"
  ON "operating_misc_expenses" ("submitted_by_user_id", "submitted_at" DESC, "id" DESC);

CREATE UNIQUE INDEX "operating_misc_expense_postings_posting_batch_key"
  ON "operating_misc_expense_postings" ("fund_posting_batch_id");
CREATE UNIQUE INDEX "operating_misc_expense_postings_reversal_batch_key"
  ON "operating_misc_expense_postings" ("fund_reversal_batch_id");
CREATE UNIQUE INDEX "operating_misc_expense_postings_expense_user_key"
  ON "operating_misc_expense_postings" ("expense_id", "user_id");
CREATE UNIQUE INDEX "operating_misc_expense_postings_expense_sort_key"
  ON "operating_misc_expense_postings" ("expense_id", "sort_order");
CREATE INDEX "operating_misc_expense_postings_user_idx"
  ON "operating_misc_expense_postings" ("user_id", "created_at" DESC, "id" DESC);

ALTER TABLE "operating_misc_expenses"
  ADD CONSTRAINT "operating_misc_expenses_numbering_issuance_id_fkey"
  FOREIGN KEY ("numbering_issuance_id") REFERENCES "numbering_issuances" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT,
  ADD CONSTRAINT "operating_misc_expenses_submitted_by_user_id_fkey"
  FOREIGN KEY ("submitted_by_user_id") REFERENCES "users" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT,
  ADD CONSTRAINT "operating_misc_expenses_voided_by_user_id_fkey"
  FOREIGN KEY ("voided_by_user_id") REFERENCES "users" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT,
  ADD CONSTRAINT "operating_misc_expenses_payment_proof_media_asset_id_fkey"
  FOREIGN KEY ("payment_proof_media_asset_id") REFERENCES "media_assets" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "operating_misc_expense_postings"
  ADD CONSTRAINT "operating_misc_expense_postings_expense_id_fkey"
  FOREIGN KEY ("expense_id") REFERENCES "operating_misc_expenses" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT,
  ADD CONSTRAINT "operating_misc_expense_postings_user_id_fkey"
  FOREIGN KEY ("user_id") REFERENCES "users" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT,
  ADD CONSTRAINT "operating_misc_expense_postings_fund_posting_batch_id_fkey"
  FOREIGN KEY ("fund_posting_batch_id") REFERENCES "fund_posting_batches" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT,
  ADD CONSTRAINT "operating_misc_expense_postings_fund_reversal_batch_id_fkey"
  FOREIGN KEY ("fund_reversal_batch_id") REFERENCES "fund_posting_batches" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

-- 运营杂费单号：MISC/YYYYMMDD-####，按年重置。作废也保留原单号。
DO $$
DECLARE
  rule_id UUID;
  version_id UUID;
BEGIN
  INSERT INTO "numbering_rules" (
    "rule_code", "purpose", "name", "description"
  )
  VALUES (
    'OPERATING_MISC_EXPENSE_NO',
    'BUSINESS',
    '运营杂费编号',
    '用于运营杂费记录的唯一编号'
  )
  RETURNING "id" INTO rule_id;

  INSERT INTO "numbering_rule_versions" (
    "rule_id", "revision", "status", "reset_policy", "timezone", "config_fingerprint"
  )
  VALUES (
    rule_id,
    1,
    'DRAFT',
    'YEARLY',
    'Asia/Shanghai',
    'fe88017d09f3cf0906fd0b52ebc422125cf2960d130a59cf90c0c25efa47f745'
  )
  RETURNING "id" INTO version_id;

  INSERT INTO "numbering_rule_segments" (
    "version_id", "position", "type", "fixed_value", "date_format",
    "separator_value", "sequence_width", "sequence_start_value", "sequence_step"
  )
  VALUES
    (version_id, 0, 'FIXED', 'MISC', NULL, NULL, NULL, NULL, NULL),
    (version_id, 1, 'SEPARATOR', NULL, NULL, '/', NULL, NULL, NULL),
    (version_id, 2, 'DATE', NULL, 'YYYYMMDD', NULL, NULL, NULL, NULL),
    (version_id, 3, 'SEPARATOR', NULL, NULL, '-', NULL, NULL, NULL),
    (version_id, 4, 'SEQUENCE', NULL, NULL, NULL, 4, 1, 1);

  UPDATE "numbering_rule_versions"
  SET "status" = 'ACTIVE', "published_at" = clock_timestamp()
  WHERE "id" = version_id;

  UPDATE "numbering_rules"
  SET "status" = 'ENABLED', "version" = 3, "updated_at" = clock_timestamp()
  WHERE "id" = rule_id;
END;
$$;

-- 三个运营杂费业务类型：按用户分成比例、公司全担、用户全担。
INSERT INTO "fund_posting_types" (
  "id", "code", "name", "description", "business_category",
  "requires_user", "amount_sign_policy", "input_mode", "enabled", "version"
)
VALUES
  (
    '00000000-0000-4000-8000-000000002484',
    'OPERATING_MISC_SHARE',
    '运营杂费（用户与公司按比例）',
    '按用户当前分成比例从用户与公司账户扣除',
    'COST',
    true,
    'POSITIVE_ONLY',
    'STANDARD',
    true,
    1
  ),
  (
    '00000000-0000-4000-8000-000000002485',
    'OPERATING_MISC_COMPANY_FULL',
    '运营杂费（公司全担）',
    '全部从公司账户扣除',
    'COST',
    false,
    'POSITIVE_ONLY',
    'STANDARD',
    true,
    1
  ),
  (
    '00000000-0000-4000-8000-000000002486',
    'OPERATING_MISC_USER_FULL',
    '运营杂费（用户全担）',
    '按各结算对象金额全部从用户账户扣除',
    'COST',
    true,
    'POSITIVE_ONLY',
    'STANDARD',
    true,
    1
  );

INSERT INTO "fund_posting_rule_versions" (
  "id", "posting_type_id", "revision", "status", "published_at"
)
VALUES
  ('00000000-0000-4000-8000-000000002487', '00000000-0000-4000-8000-000000002484', 1, 'DRAFT', NULL),
  ('00000000-0000-4000-8000-000000002488', '00000000-0000-4000-8000-000000002485', 1, 'DRAFT', NULL),
  ('00000000-0000-4000-8000-000000002489', '00000000-0000-4000-8000-000000002486', 1, 'DRAFT', NULL);

INSERT INTO "fund_posting_rule_legs" (
  "id", "rule_version_id", "position", "account_target", "direction_policy", "amount_strategy", "adjustment_mode"
)
VALUES
  ('00000000-0000-4000-8000-000000002490', '00000000-0000-4000-8000-000000002487', 1, 'USER', 'DEBIT', 'USER_SHARE', NULL),
  ('00000000-0000-4000-8000-000000002491', '00000000-0000-4000-8000-000000002487', 2, 'COMPANY', 'DEBIT', 'COMPANY_REMAINDER', NULL),
  ('00000000-0000-4000-8000-000000002492', '00000000-0000-4000-8000-000000002488', 1, 'COMPANY', 'DEBIT', 'FULL_AMOUNT', NULL),
  ('00000000-0000-4000-8000-000000002493', '00000000-0000-4000-8000-000000002489', 1, 'USER', 'DEBIT', 'FULL_AMOUNT', NULL);

-- 分录落库只在草稿版本上允许，随后发布并指向当前版本。
UPDATE "fund_posting_rule_versions"
SET "status" = 'ACTIVE', "published_at" = CURRENT_TIMESTAMP
WHERE "id" IN (
  '00000000-0000-4000-8000-000000002487',
  '00000000-0000-4000-8000-000000002488',
  '00000000-0000-4000-8000-000000002489'
);

UPDATE "fund_posting_types"
SET "current_rule_version_id" = CASE "id"
  WHEN '00000000-0000-4000-8000-000000002484' THEN '00000000-0000-4000-8000-000000002487'::uuid
  WHEN '00000000-0000-4000-8000-000000002485' THEN '00000000-0000-4000-8000-000000002488'::uuid
  WHEN '00000000-0000-4000-8000-000000002486' THEN '00000000-0000-4000-8000-000000002489'::uuid
END
WHERE "id" IN (
  '00000000-0000-4000-8000-000000002484',
  '00000000-0000-4000-8000-000000002485',
  '00000000-0000-4000-8000-000000002486'
);

-- 运营杂费来源绑定三个业务类型；同码来源已存在时主动失败，避免覆盖已有配置。
INSERT INTO "fund_business_sources" (
  "id", "code", "name", "description", "enabled", "version"
)
VALUES (
  '00000000-0000-4000-8000-000000002483',
  'OPERATING_MISC_EXPENSE',
  '运营杂费',
  '财务录入运营杂费后的专用扣款来源',
  true,
  1
);

INSERT INTO "fund_business_source_posting_types" ("business_source_id", "posting_type_id")
SELECT source."id", posting_type."id"
FROM "fund_business_sources" AS source
CROSS JOIN "fund_posting_types" AS posting_type
WHERE source."code" = 'OPERATING_MISC_EXPENSE'
  AND posting_type."code" IN (
    'OPERATING_MISC_SHARE',
    'OPERATING_MISC_COMPANY_FULL',
    'OPERATING_MISC_USER_FULL'
  );

-- 三种结算方式各自约束批次形状：业务类型、consumer、方向、金额符号与用户归属必须匹配。
ALTER TABLE "fund_posting_batches" ADD CONSTRAINT "fund_posting_batches_operating_misc_expense_shape_check" CHECK (
  "business_source_code_snapshot" IS DISTINCT FROM 'OPERATING_MISC_EXPENSE'
  OR (
    "business_category_snapshot" = 'COST'
    AND "actor_user_id" IS NOT NULL
    AND (
      (
        "posting_type_code_snapshot" = 'OPERATING_MISC_SHARE'
        AND "user_id" IS NOT NULL
        AND "user_share_rate_snapshot" BETWEEN 0 AND 100
        AND "company_share_rate_snapshot" BETWEEN 0 AND 100
        AND "user_share_rate_snapshot" + "company_share_rate_snapshot" = 100
        AND (
          ("kind" = 'BUSINESS' AND "consumer_code" = 'OPERATING_MISC_EXPENSE.PAY_SHARE' AND "business_amount" > 0)
          OR ("kind" = 'REVERSAL' AND "consumer_code" = 'OPERATING_MISC_EXPENSE.VOID_SHARE' AND "business_amount" < 0)
        )
      )
      OR (
        "posting_type_code_snapshot" = 'OPERATING_MISC_COMPANY_FULL'
        AND "user_id" IS NULL
        AND "user_share_rate_snapshot" IS NULL
        AND "company_share_rate_snapshot" IS NULL
        AND (
          ("kind" = 'BUSINESS' AND "consumer_code" = 'OPERATING_MISC_EXPENSE.PAY_COMPANY_FULL' AND "business_amount" > 0)
          OR ("kind" = 'REVERSAL' AND "consumer_code" = 'OPERATING_MISC_EXPENSE.VOID_COMPANY_FULL' AND "business_amount" < 0)
        )
      )
      OR (
        "posting_type_code_snapshot" = 'OPERATING_MISC_USER_FULL'
        AND "user_id" IS NOT NULL
        AND "user_share_rate_snapshot" BETWEEN 0 AND 100
        AND "company_share_rate_snapshot" BETWEEN 0 AND 100
        AND "user_share_rate_snapshot" + "company_share_rate_snapshot" = 100
        AND (
          ("kind" = 'BUSINESS' AND "consumer_code" = 'OPERATING_MISC_EXPENSE.PAY_USER_FULL' AND "business_amount" > 0)
          OR ("kind" = 'REVERSAL' AND "consumer_code" = 'OPERATING_MISC_EXPENSE.VOID_USER_FULL' AND "business_amount" < 0)
        )
      )
    )
  )
);

-- 资金来源投影的可跳转目标白名单必须同步新增单据类型，否则批次写入会被拒绝。
ALTER TABLE "fund_posting_batch_sources" DROP CONSTRAINT "fund_posting_batch_sources_link_shape_check";
ALTER TABLE "fund_posting_batch_sources" ADD CONSTRAINT "fund_posting_batch_sources_link_shape_check"
  CHECK (
    ("link_kind" IS NULL AND "link_id" IS NULL)
    OR (
      "link_kind" IN (
        'SALES_ORDER',
        'PURCHASE_ORDER',
        'SALES_RECEIPT',
        'INVOICE_REQUEST',
        'SLH_RECONCILIATION',
        'PACKAGING_COST',
        'SHIPMENT_STORAGE',
        'FUND_WITHDRAWAL',
        'ADVERTISING_RECHARGE',
        'PROXY_NODE_RENEWAL',
        'OPERATING_MISC_EXPENSE'
      )
      AND "link_id" ~ '^[A-Za-z0-9._:-]{1,128}$'
    )
  );

-- 财务侧查看、录入并入账、作废分别授权；运营角色不授予该页面权限。
INSERT INTO "permissions" (
  "id", "code", "name", "description", "system_only"
)
VALUES
  (
    '00000000-0000-4000-8000-000000002480',
    'operating-misc-expenses:read',
    '运营杂费：查看',
    '查看全部运营杂费记录、明细与付款截图。',
    false
  ),
  (
    '00000000-0000-4000-8000-000000002481',
    'operating-misc-expenses:create',
    '运营杂费：录入并入账',
    '录入运营杂费、上传付款截图并立即按结算方式过账。',
    false
  ),
  (
    '00000000-0000-4000-8000-000000002482',
    'operating-misc-expenses:void',
    '运营杂费：作废',
    '对已入账的运营杂费整单作废并冲正全部资金批次。',
    false
  );

INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE role."id" = '00000000-0000-4000-8000-000000000001'
  AND role."code" = 'system_admin'
  AND permission."id" IN (
    '00000000-0000-4000-8000-000000002480',
    '00000000-0000-4000-8000-000000002481',
    '00000000-0000-4000-8000-000000002482'
  )
  AND permission."code" IN (
    'operating-misc-expenses:read',
    'operating-misc-expenses:create',
    'operating-misc-expenses:void'
  );

INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE role."code" = 'finance_staff'
  AND permission."code" IN (
    'operating-misc-expenses:read',
    'operating-misc-expenses:create',
    'operating-misc-expenses:void'
  )
  AND NOT EXISTS (
    SELECT 1
    FROM "role_permissions" AS grant_entry
    WHERE grant_entry."role_id" = role."id"
      AND grant_entry."permission_id" = permission."id"
  );

-- 付款截图进入专用用途白名单，避免临时上传被其它业务域消费。
ALTER TABLE "media_assets" DROP CONSTRAINT "media_assets_upload_purpose_check";
ALTER TABLE "media_assets" ADD CONSTRAINT "media_assets_upload_purpose_check"
  CHECK (upload_purpose IS NULL OR upload_purpose IN (
    'PAYMENT_RECIPIENT_QR',
    'PURCHASE_PAYMENT_VOUCHER',
    'PACKAGING_PAYMENT_VOUCHER',
    'OCEAN_FREIGHT_SOURCE_XLSX',
    'SLH_BILL_SOURCE_XLSX',
    'INVOICE_REQUEST_DOCUMENT',
    'FUND_WITHDRAWAL_PAYMENT_PROOF',
    'USER_AVATAR',
    'ADVERTISING_RECHARGE_QR',
    'ADVERTISING_RECHARGE_PAYMENT_PROOF',
    'TECHNICIAN_PROFILE_IMAGE',
    'COMMUNITY_POST_IMAGE',
    'MACHINE_VIEWING_PHOTO_SOURCE',
    'MACHINE_VIEWING_PHOTO',
    'PROXY_NODE_RENEWAL_PAYMENT_QR',
    'PROXY_NODE_RENEWAL_PAYMENT_PROOF',
    'OPERATING_MISC_EXPENSE_PAYMENT_PROOF'
  ));

-- 运营杂费记录只允许由编号域派发单号。
CREATE FUNCTION "enforce_operating_misc_expense_number_identity"()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM "numbering_issuances" AS issuance
    JOIN "numbering_rules" AS rule ON rule."id" = issuance."rule_id"
    WHERE issuance."id" = NEW."numbering_issuance_id"
      AND issuance."generated_number" = NEW."expense_no"
      AND issuance."consumer_code" = 'OPERATING_MISC_EXPENSE.CREATE'
      AND rule."rule_code" = 'OPERATING_MISC_EXPENSE_NO'
      AND rule."purpose" = 'BUSINESS'
  ) THEN
    RAISE EXCEPTION 'operating misc expense number must match its scoped issuance'
      USING ERRCODE = '23514',
            CONSTRAINT = 'operating_misc_expenses_number_identity_check';
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER "operating_misc_expenses_identity_trigger"
BEFORE INSERT ON "operating_misc_expenses"
FOR EACH ROW
EXECUTE FUNCTION "enforce_operating_misc_expense_number_identity"();

-- 运营杂费记录是资金事实的一部分：录入内容与截图提交后不可改，只允许 POSTED → VOIDED。
CREATE FUNCTION "enforce_operating_misc_expense_transition"()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'operating misc expenses are immutable'
      USING ERRCODE = '23514',
            CONSTRAINT = 'operating_misc_expenses_immutable_check';
  END IF;

  IF NEW."id" IS DISTINCT FROM OLD."id"
    OR NEW."expense_no" IS DISTINCT FROM OLD."expense_no"
    OR NEW."numbering_issuance_id" IS DISTINCT FROM OLD."numbering_issuance_id"
    OR NEW."category" IS DISTINCT FROM OLD."category"
    OR NEW."settlement_mode" IS DISTINCT FROM OLD."settlement_mode"
    OR NEW."total_amount_cny" IS DISTINCT FROM OLD."total_amount_cny"
    OR NEW."remark" IS DISTINCT FROM OLD."remark"
    OR NEW."payment_proof_media_asset_id" IS DISTINCT FROM OLD."payment_proof_media_asset_id"
    OR NEW."submitted_by_user_id" IS DISTINCT FROM OLD."submitted_by_user_id"
    OR NEW."submitted_at" IS DISTINCT FROM OLD."submitted_at"
    OR NEW."request_key_hash" IS DISTINCT FROM OLD."request_key_hash"
    OR NEW."request_fingerprint_hash" IS DISTINCT FROM OLD."request_fingerprint_hash"
    OR NEW."created_at" IS DISTINCT FROM OLD."created_at"
  THEN
    RAISE EXCEPTION 'operating misc expense identity is immutable'
      USING ERRCODE = '23514',
            CONSTRAINT = 'operating_misc_expenses_identity_immutable_check';
  END IF;

  IF NEW."version" <> OLD."version" + 1 THEN
    RAISE EXCEPTION 'operating misc expense version must advance by one'
      USING ERRCODE = '23514',
            CONSTRAINT = 'operating_misc_expenses_version_step_check';
  END IF;

  IF NOT (OLD."status" = 'POSTED' AND NEW."status" = 'VOIDED') THEN
    RAISE EXCEPTION 'operating misc expense transition is not allowed'
      USING ERRCODE = '23514',
            CONSTRAINT = 'operating_misc_expenses_transition_check';
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER "operating_misc_expenses_transition_trigger"
BEFORE UPDATE OR DELETE ON "operating_misc_expenses"
FOR EACH ROW
EXECUTE FUNCTION "enforce_operating_misc_expense_transition"();

-- 过账明细只允许在作废时一次性回填冲正批次，其余字段与行都不可变、不可删除。
CREATE FUNCTION "enforce_operating_misc_expense_posting_transition"()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'operating misc expense postings are immutable'
      USING ERRCODE = '23514',
            CONSTRAINT = 'operating_misc_expense_postings_immutable_check';
  END IF;

  IF NEW."id" IS DISTINCT FROM OLD."id"
    OR NEW."expense_id" IS DISTINCT FROM OLD."expense_id"
    OR NEW."user_id" IS DISTINCT FROM OLD."user_id"
    OR NEW."amount" IS DISTINCT FROM OLD."amount"
    OR NEW."sort_order" IS DISTINCT FROM OLD."sort_order"
    OR NEW."fund_posting_batch_id" IS DISTINCT FROM OLD."fund_posting_batch_id"
    OR NEW."created_at" IS DISTINCT FROM OLD."created_at"
  THEN
    RAISE EXCEPTION 'operating misc expense posting identity is immutable'
      USING ERRCODE = '23514',
            CONSTRAINT = 'operating_misc_expense_postings_identity_immutable_check';
  END IF;

  IF OLD."fund_reversal_batch_id" IS NOT NULL
    OR NEW."fund_reversal_batch_id" IS NULL
  THEN
    RAISE EXCEPTION 'operating misc expense reversal batch can only be set once'
      USING ERRCODE = '23514',
            CONSTRAINT = 'operating_misc_expense_postings_reversal_identity_check';
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER "operating_misc_expense_postings_transition_trigger"
BEFORE UPDATE OR DELETE ON "operating_misc_expense_postings"
FOR EACH ROW
EXECUTE FUNCTION "enforce_operating_misc_expense_posting_transition"();

-- 结算对象明细与结算方式的一致性和金额守恒在提交时校验，避免绕过服务端写入半套数据。
CREATE FUNCTION "enforce_operating_misc_expense_postings"()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  target_expense_id UUID;
  expense_mode "operating_misc_expense_settlement_mode";
  expense_total DECIMAL(30, 2);
  posting_count INTEGER;
  user_posting_count INTEGER;
  company_posting_count INTEGER;
  posting_sum DECIMAL(30, 2);
BEGIN
  IF TG_TABLE_NAME = 'operating_misc_expenses' THEN
    IF TG_OP = 'DELETE' THEN
      RETURN OLD;
    END IF;
    target_expense_id := NEW."id";
  ELSE
    IF TG_OP = 'DELETE' THEN
      target_expense_id := OLD."expense_id";
    ELSE
      target_expense_id := NEW."expense_id";
    END IF;
  END IF;

  SELECT "settlement_mode", "total_amount_cny"
  INTO expense_mode, expense_total
  FROM "operating_misc_expenses"
  WHERE "id" = target_expense_id;

  IF NOT FOUND THEN
    IF TG_OP = 'DELETE' THEN
      RETURN OLD;
    END IF;
    RETURN NEW;
  END IF;

  SELECT count(*)
       , count(*) FILTER (WHERE "user_id" IS NOT NULL)
       , count(*) FILTER (WHERE "user_id" IS NULL)
       , COALESCE(sum("amount"), 0)
  INTO posting_count, user_posting_count, company_posting_count, posting_sum
  FROM "operating_misc_expense_postings"
  WHERE "expense_id" = target_expense_id;

  IF expense_mode = 'COMPANY_FULL' THEN
    IF posting_count <> 1
      OR user_posting_count <> 0
      OR company_posting_count <> 1
      OR posting_sum <> expense_total
    THEN
      RAISE EXCEPTION 'company-full operating misc expense requires one company posting equal to total'
        USING ERRCODE = '23514',
              CONSTRAINT = 'operating_misc_expenses_postings_shape_check';
    END IF;
  ELSE
    IF posting_count < 1
      OR user_posting_count <> posting_count
      OR company_posting_count <> 0
      OR posting_sum <> expense_total
    THEN
      RAISE EXCEPTION 'shared operating misc expense requires user postings whose amounts equal total'
        USING ERRCODE = '23514',
              CONSTRAINT = 'operating_misc_expenses_postings_shape_check';
    END IF;
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

CREATE CONSTRAINT TRIGGER "operating_misc_expenses_postings_shape_trigger"
AFTER INSERT OR UPDATE ON "operating_misc_expenses"
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION "enforce_operating_misc_expense_postings"();

CREATE CONSTRAINT TRIGGER "operating_misc_expense_postings_shape_trigger"
AFTER INSERT OR UPDATE OR DELETE ON "operating_misc_expense_postings"
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION "enforce_operating_misc_expense_postings"();

-- 媒体引用保护：保留最新引用函数并加入运营杂费付款截图分支。
CREATE OR REPLACE FUNCTION "enforce_ready_media_asset_reference"()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  reference_asset_id UUID;
  current_status "media_asset_status";
BEGIN
  IF TG_TABLE_NAME = 'media_assets' THEN
    reference_asset_id := NEW."id";
  ELSIF TG_TABLE_NAME = 'container_batches' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD.source_file_id; ELSE reference_asset_id := NEW.source_file_id; END IF;
  ELSIF TG_TABLE_NAME = 'slh_bills' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD.source_file_id; ELSE reference_asset_id := NEW.source_file_id; END IF;
  ELSIF TG_TABLE_NAME = 'payment_recipient_accounts' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD.qr_media_asset_id; ELSE reference_asset_id := NEW.qr_media_asset_id; END IF;
  ELSIF TG_TABLE_NAME = 'purchase_order_payments' THEN
    reference_asset_id := NEW.recipient_qr_media_asset_id;
  ELSIF TG_TABLE_NAME = 'sales_receipt_requests' THEN
    reference_asset_id := NEW."voucher_media_asset_id";
  ELSIF TG_TABLE_NAME = 'invoice_requests' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD."document_media_asset_id"; ELSE reference_asset_id := NEW."document_media_asset_id"; END IF;
  ELSIF TG_TABLE_NAME = 'fund_withdrawal_requests' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD."payment_proof_media_asset_id"; ELSE reference_asset_id := NEW."payment_proof_media_asset_id"; END IF;
  ELSIF TG_TABLE_NAME = 'user_profiles' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD."avatar_media_asset_id"; ELSE reference_asset_id := NEW."avatar_media_asset_id"; END IF;
  ELSIF TG_TABLE_NAME = 'technician_contacts' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD."profile_image_media_asset_id"; ELSE reference_asset_id := NEW."profile_image_media_asset_id"; END IF;
  ELSIF TG_TABLE_NAME = 'machine_viewing_photos' THEN
    IF TG_OP = 'DELETE' THEN
      IF TG_NARGS > 0 AND TG_ARGV[0] = 'source' THEN
        reference_asset_id := OLD."source_media_asset_id";
      ELSE
        reference_asset_id := OLD."rendered_media_asset_id";
      END IF;
    ELSE
      IF TG_NARGS > 0 AND TG_ARGV[0] = 'source' THEN
        reference_asset_id := NEW."source_media_asset_id";
      ELSE
        reference_asset_id := NEW."rendered_media_asset_id";
      END IF;
    END IF;
  ELSIF TG_TABLE_NAME = 'advertising_recharge_requests' THEN
    IF TG_OP = 'DELETE' THEN
      reference_asset_id := COALESCE(OLD."payment_qr_media_asset_id", OLD."payment_proof_media_asset_id");
    ELSE
      reference_asset_id := COALESCE(NEW."payment_qr_media_asset_id", NEW."payment_proof_media_asset_id");
    END IF;
  ELSIF TG_TABLE_NAME = 'proxy_node_renewal_requests' THEN
    IF TG_OP = 'DELETE' THEN
      IF TG_NARGS > 0 AND TG_ARGV[0] = 'qr' THEN
        reference_asset_id := OLD."payment_qr_media_asset_id";
      ELSE
        reference_asset_id := OLD."payment_proof_media_asset_id";
      END IF;
    ELSE
      IF TG_NARGS > 0 AND TG_ARGV[0] = 'qr' THEN
        reference_asset_id := NEW."payment_qr_media_asset_id";
      ELSE
        reference_asset_id := NEW."payment_proof_media_asset_id";
      END IF;
    END IF;
  ELSIF TG_TABLE_NAME = 'operating_misc_expenses' THEN
    IF TG_OP = 'DELETE' THEN
      reference_asset_id := OLD."payment_proof_media_asset_id";
    ELSE
      reference_asset_id := NEW."payment_proof_media_asset_id";
    END IF;
  ELSIF TG_TABLE_NAME = 'notification_media' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD."media_asset_id"; ELSE reference_asset_id := NEW."media_asset_id"; END IF;
  ELSIF TG_TABLE_NAME = 'notification_rendered_message_media' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD."media_asset_id"; ELSE reference_asset_id := NEW."media_asset_id"; END IF;
  ELSIF TG_OP = 'DELETE' THEN
    reference_asset_id := OLD."media_asset_id";
  ELSE
    reference_asset_id := NEW."media_asset_id";
  END IF;

  SELECT asset."status"
  INTO current_status
  FROM "media_assets" AS asset
  WHERE asset."id" = reference_asset_id;

  IF NOT FOUND THEN
    RETURN COALESCE(NEW, OLD);
  END IF;

  IF current_status = 'READY'
    AND NOT EXISTS (
      SELECT 1
      FROM "product_media" AS reference
      WHERE reference."media_asset_id" = reference_asset_id
        AND reference."detached_at" IS NULL
    )
    AND NOT EXISTS (
      SELECT 1
      FROM "sales_order_documents" AS reference
      WHERE reference."media_asset_id" = reference_asset_id
        AND reference."detached_at" IS NULL
    )
    AND NOT EXISTS (
      SELECT 1
      FROM "purchase_order_documents" AS reference
      WHERE reference."media_asset_id" = reference_asset_id
        AND reference."detached_at" IS NULL
    )
    AND NOT EXISTS (
      SELECT 1 FROM "sales_receipt_requests" AS reference
      WHERE reference."voucher_media_asset_id" = reference_asset_id
    )
    AND NOT EXISTS (SELECT 1 FROM purchase_order_image_drafts reference WHERE reference.media_asset_id = reference_asset_id AND reference.invalidated_at IS NULL AND reference.archived_at IS NULL)
    AND NOT EXISTS (SELECT 1 FROM packaging_cost_requests reference WHERE reference.packaging_image_media_asset_id = reference_asset_id OR reference.quotation_image_media_asset_id = reference_asset_id OR reference.payment_voucher_media_asset_id = reference_asset_id OR reference.recipient_qr_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM payment_recipient_accounts reference WHERE reference.qr_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM purchase_order_payments reference WHERE reference.recipient_qr_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM container_batches reference WHERE reference.source_file_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM slh_bills reference WHERE reference.source_file_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM invoice_requests reference WHERE reference.document_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM fund_withdrawal_requests reference WHERE reference.payment_proof_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM user_profiles reference WHERE reference.avatar_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM technician_contacts reference WHERE reference.profile_image_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM advertising_recharge_requests reference WHERE reference.payment_qr_media_asset_id = reference_asset_id OR reference.payment_proof_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM proxy_node_renewal_requests reference WHERE reference.payment_qr_media_asset_id = reference_asset_id OR reference.payment_proof_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM operating_misc_expenses reference WHERE reference.payment_proof_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM notification_media reference WHERE reference.media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM notification_rendered_message_media reference WHERE reference.media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM community_post_images reference WHERE reference.media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM machine_viewing_photos reference WHERE reference.source_media_asset_id = reference_asset_id OR reference.rendered_media_asset_id = reference_asset_id)
  THEN
    RAISE EXCEPTION USING
      ERRCODE = '23514',
      MESSAGE = 'READY media asset requires an active domain reference',
      CONSTRAINT = 'media_assets_ready_reference_check';
  END IF;

  IF current_status <> 'READY' AND EXISTS (
    SELECT 1 FROM sales_receipt_requests WHERE voucher_media_asset_id = reference_asset_id
  ) THEN
    RAISE EXCEPTION 'Receipt evidence must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'sales_receipt_requests_voucher_ready_check';
  END IF;
  IF current_status <> 'READY' AND EXISTS (SELECT 1 FROM purchase_order_image_drafts WHERE media_asset_id = reference_asset_id AND invalidated_at IS NULL AND archived_at IS NULL) THEN
    RAISE EXCEPTION 'Current purchase image draft must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'purchase_order_image_drafts_ready_check';
  END IF;
  IF current_status <> 'READY' AND EXISTS (SELECT 1 FROM packaging_cost_requests WHERE packaging_image_media_asset_id = reference_asset_id OR quotation_image_media_asset_id = reference_asset_id OR payment_voucher_media_asset_id = reference_asset_id OR recipient_qr_media_asset_id = reference_asset_id) THEN
    RAISE EXCEPTION 'Packaging evidence must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'packaging_cost_requests_image_ready_check';
  END IF;
  IF EXISTS (SELECT 1 FROM payment_recipient_accounts WHERE qr_media_asset_id = reference_asset_id)
    OR EXISTS (SELECT 1 FROM purchase_order_payments WHERE recipient_qr_media_asset_id = reference_asset_id)
    OR EXISTS (SELECT 1 FROM packaging_cost_requests WHERE recipient_qr_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'PAYMENT_RECIPIENT_QR'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp') AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Recipient code must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'payment_recipient_image_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM container_batches WHERE source_file_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'DOCUMENT' AND upload_purpose = 'OCEAN_FREIGHT_SOURCE_XLSX'
      AND mime_type = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 52428800;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Ocean freight source must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'ocean_freight_source_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM slh_bills WHERE source_file_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'DOCUMENT' AND upload_purpose = 'SLH_BILL_SOURCE_XLSX'
      AND mime_type = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 52428800;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'SLH bill source must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'slh_bill_source_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM invoice_requests WHERE document_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'INVOICE_REQUEST_DOCUMENT'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Invoice document must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'invoice_requests_document_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM fund_withdrawal_requests WHERE payment_proof_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'FUND_WITHDRAWAL_PAYMENT_PROOF'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Fund withdrawal payment proof must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'fund_withdrawal_requests_proof_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM user_profiles WHERE avatar_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'USER_AVATAR'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'User avatar must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'user_profiles_avatar_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM technician_contacts WHERE profile_image_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'TECHNICIAN_PROFILE_IMAGE'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Technician profile image must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'technician_contacts_profile_image_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM community_post_images WHERE media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'COMMUNITY_POST_IMAGE'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 5242880;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Community post image must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'community_post_images_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM machine_viewing_photos WHERE source_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'MACHINE_VIEWING_PHOTO_SOURCE'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Machine viewing photo source must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'machine_viewing_photos_source_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM machine_viewing_photos WHERE rendered_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'MACHINE_VIEWING_PHOTO'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Machine viewing photo render must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'machine_viewing_photos_rendered_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM advertising_recharge_requests WHERE payment_qr_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'ADVERTISING_RECHARGE_QR'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Advertising recharge QR must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'advertising_recharge_requests_qr_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM advertising_recharge_requests WHERE payment_proof_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'ADVERTISING_RECHARGE_PAYMENT_PROOF'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Advertising recharge payment proof must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'advertising_recharge_requests_proof_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM proxy_node_renewal_requests WHERE payment_qr_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'PROXY_NODE_RENEWAL_PAYMENT_QR'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Proxy node renewal QR must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'proxy_node_renewal_requests_qr_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM proxy_node_renewal_requests WHERE payment_proof_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'PROXY_NODE_RENEWAL_PAYMENT_PROOF'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Proxy node renewal payment proof must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'proxy_node_renewal_requests_proof_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM operating_misc_expenses WHERE payment_proof_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'OPERATING_MISC_EXPENSE_PAYMENT_PROOF'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Operating misc expense payment proof must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'operating_misc_expenses_proof_ready_check';
    END IF;
  END IF;
  RETURN COALESCE(NEW, OLD);
END;
$$;

CREATE CONSTRAINT TRIGGER "operating_misc_expenses_proof_reference_trigger"
AFTER INSERT OR UPDATE OR DELETE ON "operating_misc_expenses"
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION "enforce_ready_media_asset_reference"();

DO $$
BEGIN
  IF (SELECT count(*) FROM numbering_rules
      WHERE rule_code = 'OPERATING_MISC_EXPENSE_NO' AND purpose = 'BUSINESS' AND status = 'ENABLED') <> 1
    OR (SELECT count(*) FROM numbering_rule_versions version
        JOIN numbering_rules rule ON rule.id = version.rule_id
        WHERE rule.rule_code = 'OPERATING_MISC_EXPENSE_NO' AND version.status = 'ACTIVE') <> 1
    OR (SELECT count(*) FROM fund_business_sources
        WHERE code = 'OPERATING_MISC_EXPENSE' AND enabled AND version = 1) <> 1
    OR (SELECT count(*) FROM fund_business_source_posting_types binding
        JOIN fund_business_sources source ON source.id = binding.business_source_id
        JOIN fund_posting_types posting_type ON posting_type.id = binding.posting_type_id
        WHERE source.code = 'OPERATING_MISC_EXPENSE'
          AND posting_type.code IN ('OPERATING_MISC_SHARE', 'OPERATING_MISC_COMPANY_FULL', 'OPERATING_MISC_USER_FULL')) <> 3
    OR (SELECT count(*) FROM fund_posting_types
        WHERE code IN ('OPERATING_MISC_SHARE', 'OPERATING_MISC_COMPANY_FULL', 'OPERATING_MISC_USER_FULL')
          AND enabled AND current_rule_version_id IS NOT NULL) <> 3
    OR (SELECT count(*) FROM permissions
        WHERE code IN (
          'operating-misc-expenses:read',
          'operating-misc-expenses:create',
          'operating-misc-expenses:void'
        )) <> 3
  THEN
    RAISE EXCEPTION 'operating misc expense migration verification failed';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'fund_posting_batches_operating_misc_expense_shape_check'
  ) THEN
    RAISE EXCEPTION 'operating misc expense batch shape check missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname = 'operating_misc_expenses_proof_reference_trigger'
  ) THEN
    RAISE EXCEPTION 'operating misc expense media reference trigger missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'media_assets_upload_purpose_check'
      AND pg_get_constraintdef(oid) LIKE '%''OPERATING_MISC_EXPENSE_PAYMENT_PROOF''%'
  ) THEN
    RAISE EXCEPTION 'operating misc expense media upload purpose missing';
  END IF;
END;
$$;

COMMIT;
