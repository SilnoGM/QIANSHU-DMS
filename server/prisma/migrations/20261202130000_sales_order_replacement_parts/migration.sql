-- 销售订单「新订单 / 补发配件」标记：补发配件单是售后补寄，创建时不发布
-- SALES_ORDER_SUBMITTED 通知；订单编号、凭证、审计、采购与收款流程完全不变。
-- 列带默认值 false，历史订单全部按新订单口径处理，无需回填。
ALTER TABLE "sales_orders"
  ADD COLUMN "is_replacement_parts" BOOLEAN NOT NULL DEFAULT false;

-- 自检：列必须存在、非空且默认 false，避免默认值语义在后续迁移中被改坏。
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'sales_orders'
      AND column_name = 'is_replacement_parts'
      AND is_nullable = 'NO'
      AND column_default = 'false'
  ) THEN
    RAISE EXCEPTION 'sales_orders.is_replacement_parts must be NOT NULL DEFAULT false';
  END IF;
END
$$;
