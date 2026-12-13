-- 顺联航已入账冲正：允许账单代收回填收款被红字行作废。
--
-- 红字行的结算本身已经产生资金对销（DEBIT），所以这里作废 COD 收款时
-- **不再创建资金冲正批次**：`fund_reversal_batch_id` 保持 NULL，
-- `correction_settlement_id` 指向红字行的结算记录。原结算/原资金批次保持历史事实。
--
-- 形状约束在既有 COD 分支上增加两种状态：
--   未作废：作废列与 correction_settlement_id 全空；
--   已作废：作废三列齐全且 correction_settlement_id 非空。

BEGIN;

SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10min';

ALTER TABLE "sales_order_payments"
  ADD COLUMN "correction_settlement_id" UUID;

CREATE UNIQUE INDEX "sales_order_payments_correction_settlement_key"
  ON "sales_order_payments"("correction_settlement_id");

ALTER TABLE "sales_order_payments"
  ADD CONSTRAINT "sales_order_payments_correction_settlement_id_fkey"
  FOREIGN KEY ("correction_settlement_id") REFERENCES "slh_reconciliation_settlements"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "sales_order_payments" DROP CONSTRAINT "sales_order_payments_posting_shape_check";

ALTER TABLE "sales_order_payments" ADD CONSTRAINT "sales_order_payments_posting_shape_check" CHECK (
  (origin = 'LEGACY' AND fund_posting_batch_id IS NULL AND fund_reversal_batch_id IS NULL
    AND exchange_rate_id IS NULL AND exchange_rate_version_snapshot IS NULL
    AND foreign_units_per_cny_snapshot IS NULL AND exchange_rate_captured_at IS NULL
    AND slh_reconciliation_settlement_id IS NULL AND correction_settlement_id IS NULL)
  OR (origin = 'REVIEWED' AND fund_posting_batch_id IS NOT NULL
    AND exchange_rate_id IS NOT NULL AND exchange_rate_version_snapshot IS NOT NULL
    AND exchange_rate_version_snapshot > 0 AND foreign_units_per_cny_snapshot IS NOT NULL
    AND foreign_units_per_cny_snapshot > 0 AND exchange_rate_captured_at IS NOT NULL
    AND slh_reconciliation_settlement_id IS NULL AND correction_settlement_id IS NULL
    AND ((voided_at IS NULL AND fund_reversal_batch_id IS NULL)
      OR (voided_at IS NOT NULL AND fund_reversal_batch_id IS NOT NULL)))
  OR (origin = 'COD_SETTLEMENT' AND payment_method = 'BILL_COD_SETTLEMENT'
    AND exchange_rate_id IS NULL AND exchange_rate_version_snapshot IS NULL
    AND foreign_units_per_cny_snapshot IS NULL AND exchange_rate_captured_at IS NULL
    AND fund_reversal_batch_id IS NULL
    AND slh_reconciliation_settlement_id IS NOT NULL
    AND (
      (voided_at IS NULL AND voided_by_user_id IS NULL AND void_reason IS NULL
        AND correction_settlement_id IS NULL)
      OR
      (voided_at IS NOT NULL AND voided_by_user_id IS NOT NULL
        AND void_reason IS NOT NULL AND btrim(void_reason) <> ''
        AND correction_settlement_id IS NOT NULL)
    ))
);

-- 不可变触发器只放开 correction_settlement_id 与作废三列/资金冲正批次列；
-- 其它事实（金额、来源、结算锚点等）仍不可改。
CREATE OR REPLACE FUNCTION "enforce_sales_order_payment_invariants"() RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Sales order payments must be voided instead of deleted' USING ERRCODE = '23514', CONSTRAINT = 'sales_order_payments_soft_void_check';
  END IF;
  IF OLD.voided_at IS NOT NULL OR NEW.voided_at IS NULL OR
    (to_jsonb(OLD) - ARRAY['voided_at','voided_by_user_id','void_reason','fund_reversal_batch_id','correction_settlement_id']) IS DISTINCT FROM
    (to_jsonb(NEW) - ARRAY['voided_at','voided_by_user_id','void_reason','fund_reversal_batch_id','correction_settlement_id']) THEN
    RAISE EXCEPTION 'Sales order payment facts are immutable' USING ERRCODE = '23514', CONSTRAINT = 'sales_order_payments_immutable_check';
  END IF;
  RETURN NEW;
END;
$$;

-- 复查：列、唯一索引、外键与 COD 分支的两种状态都在。
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_attribute
    WHERE attrelid = 'sales_order_payments'::regclass
      AND attname = 'correction_settlement_id' AND NOT attisdropped
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = current_schema()
      AND indexname = 'sales_order_payments_correction_settlement_key'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'sales_order_payments'::regclass
      AND conname = 'sales_order_payments_posting_shape_check'
  ) THEN
    RAISE EXCEPTION 'SLH COD settlement correction migration did not finish'
      USING ERRCODE = '23514', CONSTRAINT = 'sales_order_payments_posting_shape_check';
  END IF;
END;
$$;

COMMIT;
