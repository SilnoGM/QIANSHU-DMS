-- 部分入账：记录批次成员行是否已通过「入账已核对项」完成资金入账与 COD 回填。
-- 一行最多入账一次；入账后禁止撤销核对/修正/再次结算，完成批次时跳过。
-- 历史行保持 NULL，完成批次时仍走原有一次性入账路径。

ALTER TABLE "slh_reconciliation_batch_lines"
  ADD COLUMN "fund_posted_at" TIMESTAMPTZ(6),
  ADD COLUMN "fund_posted_by_id" UUID;

ALTER TABLE "slh_reconciliation_batch_lines"
  ADD CONSTRAINT "slh_reconciliation_batch_lines_fund_posted_pair_check"
    CHECK (("fund_posted_at" IS NULL) = ("fund_posted_by_id" IS NULL)),
  ADD CONSTRAINT "slh_reconciliation_batch_lines_fund_posted_by_id_fkey"
    FOREIGN KEY ("fund_posted_by_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

CREATE INDEX "slh_reconciliation_batch_lines_batch_fund_posted_idx"
  ON "slh_reconciliation_batch_lines"("batch_id", "fund_posted_at");

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
      FROM information_schema.columns
     WHERE table_schema = current_schema()
       AND table_name = 'slh_reconciliation_batch_lines'
       AND column_name = 'fund_posted_at'
  ) OR NOT EXISTS (
    SELECT 1
      FROM information_schema.columns
     WHERE table_schema = current_schema()
       AND table_name = 'slh_reconciliation_batch_lines'
       AND column_name = 'fund_posted_by_id'
  ) THEN
    RAISE EXCEPTION 'slh reconciliation batch line fund posting columns are missing';
  END IF;
END $$;
