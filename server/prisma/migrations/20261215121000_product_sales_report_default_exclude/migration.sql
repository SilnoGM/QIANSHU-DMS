-- 所有产品默认不参与报表统计：列默认改为 true，并回填全部存量产品为不参与。
-- 上线后由管理员通过产品编辑页或「批量设置是否统计」显式开启需要统计的产品。
-- 只影响销售报表产品排行（产品 Top 10）；不修改 version、updated_at、审计或其它业务行。
ALTER TABLE "products"
  ALTER COLUMN "exclude_from_sales_report" SET DEFAULT true;

UPDATE "products"
SET "exclude_from_sales_report" = true
WHERE "exclude_from_sales_report" = false;

-- 结构自校验：列默认值必须为 true，且迁移后不存在仍为 false 的产品。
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
      AND column_default = 'true'
  ) THEN
    RAISE EXCEPTION 'products.exclude_from_sales_report default must be true';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM "products"
    WHERE "exclude_from_sales_report" = false
  ) THEN
    RAISE EXCEPTION 'products with exclude_from_sales_report=false remain after backfill';
  END IF;
END
$$;
