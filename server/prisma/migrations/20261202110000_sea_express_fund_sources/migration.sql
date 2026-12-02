BEGIN;

-- 海快结算沿用 ORDER_SETTLEMENT（收入、可正可负），无货件账单结算固定进公司账户，
-- 需要独立的公司分摊类型，避免与海运公司分摊混在同一报表。
INSERT INTO "fund_posting_types" (
  "id", "code", "name", "description", "business_category", "requires_user",
  "amount_sign_policy", "input_mode", "enabled", "version"
)
VALUES (
  '00000000-0000-4000-8000-000000002230',
  'SEA_EXPRESS_COMPANY_ALLOCATION',
  '海快公司分摊',
  '海快无货件账单结算时由公司账户承担或收取的金额',
  'REVENUE',
  false,
  'NON_ZERO_SIGNED',
  'STANDARD',
  true,
  1
)
ON CONFLICT DO NOTHING;

INSERT INTO "fund_posting_rule_versions" ("id", "posting_type_id", "revision", "status")
VALUES ('00000000-0000-4000-8000-000000002330', '00000000-0000-4000-8000-000000002230', 1, 'DRAFT')
ON CONFLICT DO NOTHING;

UPDATE "fund_posting_types"
SET "current_rule_version_id" = NULL
WHERE "id" = '00000000-0000-4000-8000-000000002230';

UPDATE "fund_posting_rule_versions"
SET "status" = 'DRAFT', "published_at" = NULL
WHERE "id" = '00000000-0000-4000-8000-000000002330';

INSERT INTO "fund_posting_rule_legs" (
  "id", "rule_version_id", "position", "account_target",
  "direction_policy", "amount_strategy", "adjustment_mode"
)
VALUES (
  '00000000-0000-4000-8000-000000002430',
  '00000000-0000-4000-8000-000000002330',
  1,
  'COMPANY',
  'FOLLOW_AMOUNT_SIGN',
  'FULL_AMOUNT',
  NULL
)
ON CONFLICT DO NOTHING;

UPDATE "fund_posting_rule_versions"
SET "status" = 'ACTIVE', "published_at" = CURRENT_TIMESTAMP
WHERE "id" = '00000000-0000-4000-8000-000000002330';

UPDATE "fund_posting_types"
SET "current_rule_version_id" = '00000000-0000-4000-8000-000000002330'
WHERE "id" = '00000000-0000-4000-8000-000000002230';

INSERT INTO "fund_business_sources" ("id", "code", "name", "description", "enabled", "version")
VALUES
  (
    '00000000-0000-4000-8000-000000002124',
    'SEA_EXPRESS_SETTLEMENT',
    '海快结算',
    '海快逐行确认结算时按销售单出单人入账的专用来源',
    true,
    1
  ),
  (
    '00000000-0000-4000-8000-000000002125',
    'SEA_EXPRESS_SETTLEMENT_COMPANY',
    '海快公司分摊',
    '海快无货件账单结算时计入公司账户的专用来源',
    true,
    1
  )
ON CONFLICT DO NOTHING;

INSERT INTO "fund_business_source_posting_types" ("business_source_id", "posting_type_id")
SELECT source."id", posting_type."id"
FROM "fund_business_sources" AS source
CROSS JOIN "fund_posting_types" AS posting_type
WHERE source."code" = 'SEA_EXPRESS_SETTLEMENT'
  AND posting_type."code" = 'ORDER_SETTLEMENT'
ON CONFLICT DO NOTHING;

INSERT INTO "fund_business_source_posting_types" ("business_source_id", "posting_type_id")
SELECT source."id", posting_type."id"
FROM "fund_business_sources" AS source
CROSS JOIN "fund_posting_types" AS posting_type
WHERE source."code" = 'SEA_EXPRESS_SETTLEMENT_COMPANY'
  AND posting_type."code" = 'SEA_EXPRESS_COMPANY_ALLOCATION'
ON CONFLICT DO NOTHING;

ALTER TABLE "fund_posting_batches"
  DROP CONSTRAINT IF EXISTS "fund_posting_batches_sea_express_settlement_shape_check";
ALTER TABLE "fund_posting_batches"
  ADD CONSTRAINT "fund_posting_batches_sea_express_settlement_shape_check"
  CHECK (
    "business_source_code_snapshot" IS DISTINCT FROM 'SEA_EXPRESS_SETTLEMENT'
    OR (
      "kind" = 'BUSINESS'
      AND "actor_user_id" IS NOT NULL
      AND "user_id" IS NOT NULL
      AND "user_share_rate_snapshot" IS NOT NULL
      AND "company_share_rate_snapshot" IS NOT NULL
      AND "user_share_rate_snapshot" BETWEEN 0 AND 100
      AND "company_share_rate_snapshot" BETWEEN 0 AND 100
      AND "user_share_rate_snapshot" + "company_share_rate_snapshot" = 100
      AND "consumer_code" = 'SEA_EXPRESS_SETTLEMENT.RECONCILE'
      AND "posting_type_code_snapshot" = 'ORDER_SETTLEMENT'
      AND "business_category_snapshot" = 'REVENUE'
    )
  );

ALTER TABLE "fund_posting_batches"
  DROP CONSTRAINT IF EXISTS "fund_posting_batches_sea_express_company_shape_check";
ALTER TABLE "fund_posting_batches"
  ADD CONSTRAINT "fund_posting_batches_sea_express_company_shape_check"
  CHECK (
    "business_source_code_snapshot" IS DISTINCT FROM 'SEA_EXPRESS_SETTLEMENT_COMPANY'
    OR (
      "kind" = 'BUSINESS'
      AND "actor_user_id" IS NOT NULL
      AND "user_id" IS NULL
      AND "user_share_rate_snapshot" IS NULL
      AND "company_share_rate_snapshot" IS NULL
      AND "consumer_code" = 'SEA_EXPRESS_SETTLEMENT_COMPANY.ALLOCATION'
      AND "posting_type_code_snapshot" = 'SEA_EXPRESS_COMPANY_ALLOCATION'
      AND "business_category_snapshot" = 'REVENUE'
    )
  );

-- MigrationSelfCheck
DO $$
DECLARE
  actual_count INTEGER;
BEGIN
  SELECT count(*)::integer INTO actual_count
  FROM "fund_business_sources"
  WHERE "code" IN ('SEA_EXPRESS_SETTLEMENT', 'SEA_EXPRESS_SETTLEMENT_COMPANY');
  IF actual_count <> 2 THEN
    RAISE EXCEPTION 'sea express fund migration invariant mismatch: sources';
  END IF;

  SELECT count(*)::integer INTO actual_count
  FROM "fund_business_source_posting_types" AS binding
  JOIN "fund_business_sources" AS source ON source."id" = binding."business_source_id"
  WHERE source."code" IN ('SEA_EXPRESS_SETTLEMENT', 'SEA_EXPRESS_SETTLEMENT_COMPANY');
  IF actual_count <> 2 THEN
    RAISE EXCEPTION 'sea express fund migration invariant mismatch: bindings';
  END IF;

  SELECT count(*)::integer INTO actual_count
  FROM "fund_posting_types"
  WHERE "code" = 'SEA_EXPRESS_COMPANY_ALLOCATION'
    AND "current_rule_version_id" = '00000000-0000-4000-8000-000000002330'::uuid;
  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'sea express fund migration invariant mismatch: company posting type';
  END IF;
END $$;

COMMIT;
