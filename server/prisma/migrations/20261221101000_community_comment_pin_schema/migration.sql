BEGIN;

-- CommunityCommentPinSchema
-- 一篇贴文最多置顶一条根评论；评论被硬删除时外键置空，软删除路径由服务端同事务清空。
ALTER TABLE "community_posts"
  ADD COLUMN "pinned_comment_id" UUID;

CREATE UNIQUE INDEX "community_posts_pinned_comment_key"
  ON "community_posts"("pinned_comment_id");

ALTER TABLE "community_posts"
  ADD CONSTRAINT "community_posts_pinned_comment_id_fkey"
  FOREIGN KEY ("pinned_comment_id") REFERENCES "community_comments"("id")
  ON DELETE SET NULL ON UPDATE RESTRICT;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'community_posts'
      AND column_name = 'pinned_comment_id'
      AND is_nullable = 'YES'
  ) THEN
    RAISE EXCEPTION 'community comment pin schema missing' USING ERRCODE = '23514';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = current_schema()
      AND tablename = 'community_posts'
      AND indexname = 'community_posts_pinned_comment_key'
  ) THEN
    RAISE EXCEPTION 'community comment pin schema missing' USING ERRCODE = '23514';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint AS constraint_entry
    JOIN pg_class AS table_entry ON table_entry.oid = constraint_entry.conrelid
    JOIN pg_namespace AS namespace_entry ON namespace_entry.oid = table_entry.relnamespace
    WHERE namespace_entry.nspname = current_schema()
      AND table_entry.relname = 'community_posts'
      AND constraint_entry.conname = 'community_posts_pinned_comment_id_fkey'
      AND constraint_entry.contype = 'f'
  ) THEN
    RAISE EXCEPTION 'community comment pin schema missing' USING ERRCODE = '23514';
  END IF;
END $$;

COMMIT;
