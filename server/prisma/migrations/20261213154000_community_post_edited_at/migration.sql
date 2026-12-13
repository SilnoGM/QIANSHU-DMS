BEGIN;

-- CommunityPostEditedAt
-- publishedAt 可能来自历史/导入时间，不能用 updatedAt 推导“已编辑”；编辑时显式写入 editedAt。
ALTER TABLE "community_posts"
  ADD COLUMN "edited_at" TIMESTAMPTZ(6);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'community_posts'
      AND column_name = 'edited_at'
      AND is_nullable = 'YES'
  ) THEN
    RAISE EXCEPTION 'community post edited_at column missing' USING ERRCODE = '23514';
  END IF;
END $$;

COMMIT;
