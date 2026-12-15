-- 产品级报表统计排除标记：为 true 时该产品不进入销售报表「产品 Top 10」。
-- 只影响销售报表产品排行（按订单量 / 按销售额两种口径）；订单数、销售额、
-- 出单人、地区、履约与回款统计不受影响。历史订单同样按当前开关判定。
-- 不自动回填任何产品，存量产品默认参与统计。
ALTER TABLE "products"
  ADD COLUMN "exclude_from_sales_report" BOOLEAN NOT NULL DEFAULT false;

-- 结构自校验：列必须为布尔、非空且默认 false。
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'products'
      AND column_name = 'exclude_from_sales_report'
      AND data_type = 'boolean'
      AND is_nullable = 'NO'
      AND column_default = 'false'
  ) THEN
    RAISE EXCEPTION 'products.exclude_from_sales_report column missing or invalid';
  END IF;
END
$$;
