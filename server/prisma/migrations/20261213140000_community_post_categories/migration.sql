BEGIN;

-- CommunityPostCategories
-- 社区分类调整为：行业资讯、经验分享、使用技巧、闲杂吐槽。
-- PostgreSQL 不支持删除枚举值，因此新建类型、迁移列并重命名；历史「签单战报」归入「经验分享」。
CREATE TYPE "community_post_category_new" AS ENUM (
  'INDUSTRY_NEWS',
  'EXPERIENCE',
  'TIPS',
  'CHATTER'
);

ALTER TABLE "community_posts"
  ALTER COLUMN "category" TYPE "community_post_category_new"
  USING (
    CASE "category"::text
      WHEN 'DEAL_WIN' THEN 'EXPERIENCE'
      ELSE "category"::text
    END
  )::"community_post_category_new";

DROP TYPE "community_post_category";

ALTER TYPE "community_post_category_new" RENAME TO "community_post_category";

-- 自校验：枚举值必须完全等于新顺序，且不能残留 DEAL_WIN。
DO $$
DECLARE
  actual_values TEXT[];
BEGIN
  SELECT array_agg(enumlabel ORDER BY enumsortorder)
  INTO actual_values
  FROM pg_enum
  JOIN pg_type ON pg_type.oid = pg_enum.enumtypid
  WHERE pg_type.typname = 'community_post_category'
    AND pg_type.typnamespace = current_schema()::regnamespace;

  IF actual_values IS DISTINCT FROM ARRAY['INDUSTRY_NEWS', 'EXPERIENCE', 'TIPS', 'CHATTER'] THEN
    RAISE EXCEPTION 'community post category invariant mismatch: %', actual_values
      USING ERRCODE = '23514';
  END IF;

  IF EXISTS (SELECT 1 FROM community_posts WHERE category::text = 'DEAL_WIN') THEN
    RAISE EXCEPTION 'community post category still contains DEAL_WIN' USING ERRCODE = '23514';
  END IF;
END $$;

COMMIT;
