BEGIN;

-- 社群帖子精选：管理员标记后进入「精选帖子」分组，并在列表/详情标题前展示精选标签。
ALTER TABLE "community_posts"
  ADD COLUMN "is_featured" BOOLEAN NOT NULL DEFAULT false;

CREATE INDEX "community_posts_featured_status_published_idx"
  ON "community_posts"("is_featured", "status", "published_at" DESC, "id" DESC);

ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'COMMUNITY_POST_FEATURED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'COMMUNITY_POST_UNFEATURED';

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'community_posts'
      AND column_name = 'is_featured'
      AND is_nullable = 'NO'
  ) THEN
    RAISE EXCEPTION 'community post is_featured column missing' USING ERRCODE = '23514';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = current_schema()
      AND tablename = 'community_posts'
      AND indexname = 'community_posts_featured_status_published_idx'
  ) THEN
    RAISE EXCEPTION 'community post featured index missing' USING ERRCODE = '23514';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_enum
    JOIN pg_type ON pg_type.oid = pg_enum.enumtypid
    WHERE pg_type.typname = 'audit_event_type'
      AND pg_type.typnamespace = current_schema()::regnamespace
      AND pg_enum.enumlabel = 'COMMUNITY_POST_FEATURED'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_enum
    JOIN pg_type ON pg_type.oid = pg_enum.enumtypid
    WHERE pg_type.typname = 'audit_event_type'
      AND pg_type.typnamespace = current_schema()::regnamespace
      AND pg_enum.enumlabel = 'COMMUNITY_POST_UNFEATURED'
  ) THEN
    RAISE EXCEPTION 'community post featured audit event missing' USING ERRCODE = '23514';
  END IF;
END $$;

COMMIT;
