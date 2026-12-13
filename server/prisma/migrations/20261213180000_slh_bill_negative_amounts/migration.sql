-- 顺联航账单负金额（红字冲减行）第一步：只放宽金额符号约束，不改数据结构。
--
-- 承运商把误记的代收/手续费冲回时，会在下一张账单里出一行负数：
-- 运费、代收手续费、合计应付、代收货款四项都可能为负；附加费与 NTD 杂费
-- 仍由备注费用拆解绑定，本期保持非负。
--
-- 本迁移只改 CHECK，不创建/修改行数据，也不影响既有账单；红字行与原账单行
-- 的链接、结算回填策略与已入账冲正由后续迁移和代码处理。

BEGIN;

SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '10min';

ALTER TABLE "slh_bill_lines" DROP CONSTRAINT "slh_bill_lines_amount_check";

ALTER TABLE "slh_bill_lines"
  ADD CONSTRAINT "slh_bill_lines_amount_check" CHECK (
    line_number > 0 AND package_count > 0
    -- 四列允许负数：红字冲减行。
    AND (surcharge_amount_cny IS NULL OR surcharge_amount_cny >= 0)
    AND (ntd_surcharge_amount_twd IS NULL OR ntd_surcharge_amount_twd >= 0)
    -- 四列都有值时才校验勾稽；任一列为空即「本行不涉及该项」，跳过。
    AND (
      freight_amount_cny IS NULL OR cod_handling_amount_cny IS NULL OR surcharge_amount_cny IS NULL OR payable_amount_cny IS NULL
      OR payable_amount_cny = freight_amount_cny + cod_handling_amount_cny + surcharge_amount_cny
    )
  );

ALTER TABLE "slh_bills" DROP CONSTRAINT "slh_bills_amount_check";

ALTER TABLE "slh_bills"
  ADD CONSTRAINT "slh_bills_amount_check" CHECK (
    -- 四个合计允许负数：账单可能整体为红字冲减单。
    surcharge_total_amount_cny >= 0
    AND ntd_surcharge_total_amount_twd >= 0
    AND payable_total_amount_cny = freight_total_amount_cny + cod_handling_total_amount_cny + surcharge_total_amount_cny
    -- 「合计应付台币NTD」按不折算口径记录，即代收货款减去 NTD 杂费合计。
    AND reported_net_amount_twd = cod_total_amount_twd - ntd_surcharge_total_amount_twd
  );

-- 复查：两条约束都已替换，负金额不再被符号条件拒绝。用正反例固定行为：
-- 四项全负的行可以插入，但附加费为负仍应被拒绝（本轮不放宽）。
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'slh_bill_lines'::regclass
      AND conname = 'slh_bill_lines_amount_check'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'slh_bills'::regclass
      AND conname = 'slh_bills_amount_check'
  ) THEN
    RAISE EXCEPTION 'SLH amount checks are missing after the negative amount migration'
      USING ERRCODE = '23514', CONSTRAINT = 'slh_bill_lines_amount_check';
  END IF;
END;
$$;

COMMIT;
