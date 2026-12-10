BEGIN;

-- SalesOrderAgreedTotalAdjust
-- 2026-12-10 决策：已确认订单在「修改收款约定」中允许调整应收总额
-- （`agreed_total_amount`），差额作为价外调整（正加收、负折让）。
-- 产品小计 `line_subtotal_amount` 仍必须等于有效产品行合计，由既有延迟触发器
-- `sales_orders_line_subtotal_trigger` 锁定；定金与尾款之和仍必须等于应收总额。
ALTER TABLE "sales_orders"
  DROP CONSTRAINT "sales_orders_agreed_total_matches_lines_check";

-- 金额变更记录同样不再要求「产品小计 = 应收总额」；保留「应收总额 = 定金 + 尾款」。
ALTER TABLE "sales_order_amount_revisions"
  DROP CONSTRAINT "sales_order_amount_revisions_old_sum_check",
  DROP CONSTRAINT "sales_order_amount_revisions_new_sum_check";

ALTER TABLE "sales_order_amount_revisions"
  ADD CONSTRAINT "sales_order_amount_revisions_old_sum_check"
    CHECK (old_agreed_total_amount = old_deposit_due_amount + old_balance_due_amount),
  ADD CONSTRAINT "sales_order_amount_revisions_new_sum_check"
    CHECK (new_agreed_total_amount = new_deposit_due_amount + new_balance_due_amount);

-- MigrationSelfCheck
-- 旧的产品小计等式必须已移除；两条收窄后的修订约束必须存在且已验证。
-- 只查目录存在性，不匹配 pg_get_constraintdef 的原始文本，避免格式漂移误判。
DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'sales_orders_agreed_total_matches_lines_check'
      AND conrelid = 'sales_orders'::regclass
  ) THEN
    RAISE EXCEPTION 'sales order agreed total adjustment migration invariant mismatch: legacy constraint remains';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'sales_order_amount_revisions_old_sum_check'
      AND conrelid = 'sales_order_amount_revisions'::regclass
      AND convalidated
  ) THEN
    RAISE EXCEPTION 'sales order agreed total adjustment migration invariant mismatch: old revision sum check';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'sales_order_amount_revisions_new_sum_check'
      AND conrelid = 'sales_order_amount_revisions'::regclass
      AND convalidated
  ) THEN
    RAISE EXCEPTION 'sales order agreed total adjustment migration invariant mismatch: new revision sum check';
  END IF;
END;
$$;

COMMIT;
