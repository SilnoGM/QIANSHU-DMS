BEGIN;

-- CommunityComments
CREATE TYPE "community_comment_status" AS ENUM ('PUBLISHED', 'DELETED');

CREATE TABLE "community_comments" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "post_id" UUID NOT NULL,
  "author_user_id" UUID NOT NULL,
  "parent_comment_id" UUID,
  "root_comment_id" UUID,
  "depth" INTEGER NOT NULL DEFAULT 0,
  "content" VARCHAR(1000) NOT NULL,
  "status" "community_comment_status" NOT NULL DEFAULT 'PUBLISHED',
  "deleted_at" TIMESTAMPTZ(6),
  "deleted_by_user_id" UUID,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

  CONSTRAINT "community_comments_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "community_comments_content_check" CHECK (char_length("content") BETWEEN 1 AND 1000),
  CONSTRAINT "community_comments_thread_shape_check" CHECK (
    (
      "parent_comment_id" IS NULL
      AND "root_comment_id" IS NULL
      AND "depth" = 0
    )
    OR (
      "parent_comment_id" IS NOT NULL
      AND "root_comment_id" IS NOT NULL
      AND "root_comment_id" <> "id"
      AND "depth" BETWEEN 1 AND 5
    )
  ),
  CONSTRAINT "community_comments_state_check" CHECK (
    (
      "status" = 'PUBLISHED'
      AND "deleted_at" IS NULL
      AND "deleted_by_user_id" IS NULL
    )
    OR (
      "status" = 'DELETED'
      AND "deleted_at" IS NOT NULL
      AND "deleted_by_user_id" IS NOT NULL
    )
  )
);

ALTER TABLE "community_comments"
  ADD CONSTRAINT "community_comments_post_id_fkey"
  FOREIGN KEY ("post_id") REFERENCES "community_posts"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "community_comments"
  ADD CONSTRAINT "community_comments_author_user_id_fkey"
  FOREIGN KEY ("author_user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "community_comments"
  ADD CONSTRAINT "community_comments_deleted_by_user_id_fkey"
  FOREIGN KEY ("deleted_by_user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "community_comments"
  ADD CONSTRAINT "community_comments_parent_comment_id_fkey"
  FOREIGN KEY ("parent_comment_id") REFERENCES "community_comments"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "community_comments"
  ADD CONSTRAINT "community_comments_root_comment_id_fkey"
  FOREIGN KEY ("root_comment_id") REFERENCES "community_comments"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

CREATE INDEX "community_comments_post_root_created_idx"
  ON "community_comments"("post_id", "root_comment_id", "created_at", "id");

CREATE INDEX "community_comments_post_parent_idx"
  ON "community_comments"("post_id", "parent_comment_id");

-- 自校验：表、形状/状态约束、自引用外键与索引缺失即整体回滚。
DO $$
BEGIN
  IF to_regclass('community_comments') IS NULL OR NOT EXISTS (
    SELECT 1 FROM pg_type
    WHERE typname = 'community_comment_status'
      AND typnamespace = current_schema()::regnamespace
  ) THEN
    RAISE EXCEPTION 'community comments schema missing' USING ERRCODE = '23514';
  END IF;

  IF (
    SELECT count(*) FROM pg_constraint AS constraint_entry
    JOIN pg_class AS table_entry ON table_entry.oid = constraint_entry.conrelid
    JOIN pg_namespace AS namespace_entry ON namespace_entry.oid = table_entry.relnamespace
    WHERE namespace_entry.nspname = current_schema()
      AND table_entry.relname = 'community_comments'
      AND constraint_entry.conname IN (
        'community_comments_thread_shape_check',
        'community_comments_state_check',
        'community_comments_parent_comment_id_fkey',
        'community_comments_root_comment_id_fkey'
      )
  ) <> 4 THEN
    RAISE EXCEPTION 'community comments constraints missing' USING ERRCODE = '23514';
  END IF;

  IF (
    SELECT count(*) FROM pg_indexes
    WHERE schemaname = current_schema()
      AND indexname IN ('community_comments_post_root_created_idx', 'community_comments_post_parent_idx')
  ) <> 2 THEN
    RAISE EXCEPTION 'community comments indexes missing' USING ERRCODE = '23514';
  END IF;
END $$;

COMMIT;
