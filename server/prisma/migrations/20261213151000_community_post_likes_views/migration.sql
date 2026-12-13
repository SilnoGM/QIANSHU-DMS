BEGIN;

-- CommunityPostLikesAndViews
-- 阅读量按登录用户 UV 计：唯一 (post_id,user_id) 视图行 + 帖级计数缓存。
ALTER TABLE "community_posts"
  ADD COLUMN "view_count" INTEGER NOT NULL DEFAULT 0;

ALTER TABLE "community_posts"
  ADD CONSTRAINT "community_posts_view_count_check" CHECK ("view_count" >= 0);

CREATE TABLE "community_post_likes" (
  "post_id" UUID NOT NULL,
  "user_id" UUID NOT NULL,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

  CONSTRAINT "community_post_likes_pkey" PRIMARY KEY ("post_id", "user_id")
);

ALTER TABLE "community_post_likes"
  ADD CONSTRAINT "community_post_likes_post_id_fkey"
  FOREIGN KEY ("post_id") REFERENCES "community_posts"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "community_post_likes"
  ADD CONSTRAINT "community_post_likes_user_id_fkey"
  FOREIGN KEY ("user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

CREATE INDEX "community_post_likes_user_idx"
  ON "community_post_likes"("user_id");

CREATE TABLE "community_post_views" (
  "post_id" UUID NOT NULL,
  "user_id" UUID NOT NULL,
  "viewed_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

  CONSTRAINT "community_post_views_pkey" PRIMARY KEY ("post_id", "user_id")
);

ALTER TABLE "community_post_views"
  ADD CONSTRAINT "community_post_views_post_id_fkey"
  FOREIGN KEY ("post_id") REFERENCES "community_posts"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "community_post_views"
  ADD CONSTRAINT "community_post_views_user_id_fkey"
  FOREIGN KEY ("user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

CREATE INDEX "community_post_views_user_idx"
  ON "community_post_views"("user_id");

-- 自校验：列、约束、两表、外键与索引缺失即整体回滚。
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'community_posts'
      AND column_name = 'view_count'
      AND is_nullable = 'NO'
  ) THEN
    RAISE EXCEPTION 'community post view count missing' USING ERRCODE = '23514';
  END IF;

  IF to_regclass('community_post_likes') IS NULL OR to_regclass('community_post_views') IS NULL THEN
    RAISE EXCEPTION 'community engagement tables missing' USING ERRCODE = '23514';
  END IF;

  IF (
    SELECT count(*) FROM pg_indexes
    WHERE schemaname = current_schema()
      AND indexname IN ('community_post_likes_user_idx', 'community_post_views_user_idx')
  ) <> 2 THEN
    RAISE EXCEPTION 'community engagement indexes missing' USING ERRCODE = '23514';
  END IF;
END $$;

COMMIT;
