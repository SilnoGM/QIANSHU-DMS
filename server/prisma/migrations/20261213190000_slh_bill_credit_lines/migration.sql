-- 顺联航红字冲减模型：账单行链接 + 结算“代收不回填”策略。
--
-- 1) 账单行：四列任一为负即红字行，必须挂 correction_of_line_id 与原因；
--    原行必须四列非负、未被其它红字行引用，且 COD 金额与红字行相反。
-- 2) 结算：被红字行引用的原行、以及红字行本身，结算必须 NO_BACKFILL；
--    其它行只允许 BACKFILL。策略由链接强制派生，不靠人工勾选。
--
-- 如果 Phase 0 已经先导入过负数行，本迁移会按“同唛头/同柜/同装柜日期 +
-- COD 相反”回填链接；找不到唯一原行时整条迁移失败，交由人工指定，不猜。
-- 回填只更新新增的链接/原因列，临时关闭账单行不可变触发器，事务结束即恢复。

BEGIN;

SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10min';

ALTER TABLE "slh_bill_lines"
  ADD COLUMN "correction_of_line_id" UUID,
  ADD COLUMN "correction_reason" VARCHAR(500);

ALTER TABLE "slh_bill_lines"
  ADD CONSTRAINT "slh_bill_lines_correction_of_line_id_fkey"
  FOREIGN KEY ("correction_of_line_id") REFERENCES "slh_bill_lines"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

-- 一条原行只允许一条红字行；PostgreSQL 唯一索引允许多个 NULL。
CREATE UNIQUE INDEX "slh_bill_lines_correction_of_line_id_key"
  ON "slh_bill_lines"("correction_of_line_id");

-- 原行/红字行配对校验：原行必须是非负数行、未挂链接；COD 金额相反；账单未被取代；
-- 禁止链式冲减。货件同一性（唛头/柜号/装柜日期）由导入与结算应用层校验。
CREATE FUNCTION enforce_slh_bill_credit_pair() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE original "slh_bill_lines"%ROWTYPE;
BEGIN
  IF NEW."correction_of_line_id" IS NULL THEN
    RETURN NEW;
  END IF;
  IF NEW."correction_of_line_id" = NEW."id" THEN
    RAISE EXCEPTION 'SLH credit line cannot reference itself'
      USING ERRCODE = '23514', CONSTRAINT = 'slh_bill_lines_credit_pair_check';
  END IF;
  SELECT * INTO original FROM "slh_bill_lines" WHERE "id" = NEW."correction_of_line_id";
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SLH credit line original does not exist'
      USING ERRCODE = '23514', CONSTRAINT = 'slh_bill_lines_credit_pair_check';
  END IF;
  IF original."correction_of_line_id" IS NOT NULL THEN
    RAISE EXCEPTION 'SLH credit line cannot reference another credit line'
      USING ERRCODE = '23514', CONSTRAINT = 'slh_bill_lines_credit_pair_check';
  END IF;
  IF original."freight_amount_cny" < 0
    OR original."cod_handling_amount_cny" < 0
    OR original."payable_amount_cny" < 0
    OR original."cod_amount_twd" < 0 THEN
    RAISE EXCEPTION 'SLH credit line original must not contain negative amounts'
      USING ERRCODE = '23514', CONSTRAINT = 'slh_bill_lines_credit_pair_check';
  END IF;
  IF (original."cod_amount_twd" IS NULL) <> (NEW."cod_amount_twd" IS NULL)
    OR (original."cod_amount_twd" IS NOT NULL AND original."cod_amount_twd" <> -NEW."cod_amount_twd") THEN
    RAISE EXCEPTION 'SLH credit line COD must be the exact opposite of its original'
      USING ERRCODE = '23514', CONSTRAINT = 'slh_bill_lines_credit_pair_check';
  END IF;
  IF EXISTS (
    SELECT 1 FROM "slh_bills" bill
    WHERE bill."id" = original."bill_id" AND bill."superseded_by_id" IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'SLH credit line original bill is superseded'
      USING ERRCODE = '23514', CONSTRAINT = 'slh_bill_lines_credit_pair_check';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER "slh_bill_lines_credit_pair_trigger"
BEFORE INSERT OR UPDATE OF "correction_of_line_id" ON "slh_bill_lines"
FOR EACH ROW EXECUTE FUNCTION enforce_slh_bill_credit_pair();

-- 存量负数行链接回填（仅在 Phase 0 已导入红字行时需要；否则 0 行）。
DO $$
DECLARE credit "slh_bill_lines"%ROWTYPE;
DECLARE candidate_count INTEGER;
DECLARE candidate_id UUID;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM "slh_bill_lines"
    WHERE "correction_of_line_id" IS NULL
      AND ("freight_amount_cny" < 0 OR "cod_handling_amount_cny" < 0
        OR "payable_amount_cny" < 0 OR "cod_amount_twd" < 0)
  ) THEN
    RETURN;
  END IF;

  EXECUTE 'ALTER TABLE "slh_bill_lines" DISABLE TRIGGER "slh_bill_lines_immutable_trigger"';

  FOR credit IN
    SELECT * FROM "slh_bill_lines"
    WHERE "correction_of_line_id" IS NULL
      AND ("freight_amount_cny" < 0 OR "cod_handling_amount_cny" < 0
        OR "payable_amount_cny" < 0 OR "cod_amount_twd" < 0)
    ORDER BY "bill_id", "line_number"
  LOOP
    SELECT count(*), min(candidate."id")
      INTO candidate_count, candidate_id
    FROM "slh_bill_lines" candidate
    JOIN "slh_bills" candidate_bill ON candidate_bill."id" = candidate."bill_id"
    WHERE candidate."id" <> credit."id"
      AND candidate."correction_of_line_id" IS NULL
      AND (candidate."freight_amount_cny" IS NULL OR candidate."freight_amount_cny" >= 0)
      AND (candidate."cod_handling_amount_cny" IS NULL OR candidate."cod_handling_amount_cny" >= 0)
      AND (candidate."payable_amount_cny" IS NULL OR candidate."payable_amount_cny" >= 0)
      AND (candidate."cod_amount_twd" IS NULL OR candidate."cod_amount_twd" >= 0)
      AND candidate."container_batch_name_text" = credit."container_batch_name_text"
      AND candidate."loading_date" = credit."loading_date"
      AND upper(regexp_replace(coalesce(candidate."shipping_mark_text", ''), '\s+', '', 'g'))
        = upper(regexp_replace(coalesce(credit."shipping_mark_text", ''), '\s+', '', 'g'))
      AND (
        (candidate."cod_amount_twd" IS NULL AND credit."cod_amount_twd" IS NULL)
        OR (candidate."cod_amount_twd" IS NOT NULL AND credit."cod_amount_twd" IS NOT NULL
          AND candidate."cod_amount_twd" = -credit."cod_amount_twd")
      )
      AND candidate_bill."superseded_by_id" IS NULL;

    IF candidate_count <> 1 THEN
      RAISE EXCEPTION 'SLH credit line % needs a manual original link (% candidates)',
        credit."id", candidate_count
        USING ERRCODE = '23514', CONSTRAINT = 'slh_bill_lines_credit_pair_check';
    END IF;

    UPDATE "slh_bill_lines"
    SET "correction_of_line_id" = candidate_id,
        "correction_reason" = '红字冲减（历史导入回填）'
    WHERE "id" = credit."id";
  END LOOP;

  EXECUTE 'ALTER TABLE "slh_bill_lines" ENABLE TRIGGER "slh_bill_lines_immutable_trigger"';
END;
$$;

-- 金额/链接最终约束：非负数行不得挂链接；负数行必须挂链接且写明原因。
ALTER TABLE "slh_bill_lines" DROP CONSTRAINT "slh_bill_lines_amount_check";
ALTER TABLE "slh_bill_lines"
  ADD CONSTRAINT "slh_bill_lines_amount_check" CHECK (
    line_number > 0 AND package_count > 0
    AND (surcharge_amount_cny IS NULL OR surcharge_amount_cny >= 0)
    AND (ntd_surcharge_amount_twd IS NULL OR ntd_surcharge_amount_twd >= 0)
    AND (
      freight_amount_cny IS NULL OR cod_handling_amount_cny IS NULL OR surcharge_amount_cny IS NULL OR payable_amount_cny IS NULL
      OR payable_amount_cny = freight_amount_cny + cod_handling_amount_cny + surcharge_amount_cny
    )
    AND (
      (
        (freight_amount_cny IS NULL OR freight_amount_cny >= 0)
        AND (cod_handling_amount_cny IS NULL OR cod_handling_amount_cny >= 0)
        AND (payable_amount_cny IS NULL OR payable_amount_cny >= 0)
        AND (cod_amount_twd IS NULL OR cod_amount_twd >= 0)
        AND correction_of_line_id IS NULL
        AND correction_reason IS NULL
      )
      OR (
        (
          freight_amount_cny < 0 OR cod_handling_amount_cny < 0
          OR payable_amount_cny < 0 OR cod_amount_twd < 0
        )
        AND correction_of_line_id IS NOT NULL
        AND correction_of_line_id <> id
        AND correction_reason IS NOT NULL
        AND btrim(correction_reason) <> ''
      )
    )
  );

-- 结算回填策略。
CREATE TYPE "slh_cod_backfill_policy" AS ENUM ('BACKFILL', 'NO_BACKFILL');

ALTER TABLE "slh_reconciliation_settlements"
  ADD COLUMN "cod_backfill_policy" "slh_cod_backfill_policy" NOT NULL DEFAULT 'BACKFILL',
  ADD COLUMN "cod_backfill_reason" VARCHAR(500);

ALTER TABLE "slh_reconciliation_settlements"
  ADD CONSTRAINT "slh_reconciliation_settlements_backfill_reason_check"
  CHECK (
    "cod_backfill_policy" = 'BACKFILL'
    OR ("cod_backfill_reason" IS NOT NULL AND btrim("cod_backfill_reason") <> '')
  );

-- 策略与账单行链接必须一致：红字行/被引用的原行只能 NO_BACKFILL，其余只能 BACKFILL。
-- 只在插入或策略变更时校验；结算状态流转（ACTIVE→SUPERSEDED）不触发。
CREATE FUNCTION enforce_slh_cod_backfill_policy() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE line "slh_bill_lines"%ROWTYPE;
DECLARE linked BOOLEAN;
DECLARE referenced BOOLEAN;
BEGIN
  -- 状态流转（ACTIVE→SUPERSEDED）不重新校验策略，只有插入或策略变更才校验。
  IF TG_OP = 'UPDATE' AND NEW."cod_backfill_policy" = OLD."cod_backfill_policy" THEN
    RETURN NEW;
  END IF;
  SELECT * INTO line FROM "slh_bill_lines" WHERE "id" = NEW."bill_line_id";
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SLH settlement bill line does not exist'
      USING ERRCODE = '23514', CONSTRAINT = 'slh_reconciliation_settlements_backfill_policy_check';
  END IF;
  linked := line."correction_of_line_id" IS NOT NULL;
  referenced := EXISTS (
    SELECT 1 FROM "slh_bill_lines" credit
    WHERE credit."correction_of_line_id" = line."id"
  );
  IF (linked OR referenced) AND NEW."cod_backfill_policy" <> 'NO_BACKFILL' THEN
    RAISE EXCEPTION 'SLH credit line or its original must not backfill COD'
      USING ERRCODE = '23514', CONSTRAINT = 'slh_reconciliation_settlements_backfill_policy_check';
  END IF;
  IF NOT (linked OR referenced) AND NEW."cod_backfill_policy" <> 'BACKFILL' THEN
    RAISE EXCEPTION 'SLH normal bill line must backfill COD'
      USING ERRCODE = '23514', CONSTRAINT = 'slh_reconciliation_settlements_backfill_policy_check';
  END IF;
  RETURN NEW;
END;
$$;

CREATE CONSTRAINT TRIGGER "slh_reconciliation_settlements_backfill_policy_trigger"
AFTER INSERT OR UPDATE ON "slh_reconciliation_settlements"
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION enforce_slh_cod_backfill_policy();

-- 复查：列的默认值、唯一索引、策略枚举与两个触发器必须存在。
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = current_schema() AND indexname = 'slh_bill_lines_correction_of_line_id_key'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_type WHERE typname = 'slh_cod_backfill_policy'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname = 'slh_bill_lines_credit_pair_trigger'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname = 'slh_reconciliation_settlements_backfill_policy_trigger'
  ) THEN
    RAISE EXCEPTION 'SLH credit line migration did not finish'
      USING ERRCODE = '23514', CONSTRAINT = 'slh_bill_lines_credit_pair_check';
  END IF;
END;
$$;

COMMIT;
