BEGIN;

-- 社群帖子：一期只做发布、作者软删除与管理员隐藏/恢复；不引入点赞、评论和图片。
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'COMMUNITY_POST_CREATED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'COMMUNITY_POST_DELETED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'COMMUNITY_POST_HIDDEN';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'COMMUNITY_POST_RESTORED';

CREATE TYPE "community_post_category" AS ENUM ('EXPERIENCE', 'DEAL_WIN', 'TIPS');
CREATE TYPE "community_post_status" AS ENUM ('PUBLISHED', 'HIDDEN', 'DELETED');

CREATE TABLE "community_posts" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "author_user_id" UUID NOT NULL,
  "category" "community_post_category" NOT NULL,
  "title" VARCHAR(120) NOT NULL,
  "content" TEXT NOT NULL,
  "status" "community_post_status" NOT NULL DEFAULT 'PUBLISHED',
  "published_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "hidden_at" TIMESTAMPTZ(6),
  "hidden_by_user_id" UUID,
  "deleted_at" TIMESTAMPTZ(6),
  "deleted_by_user_id" UUID,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,

  CONSTRAINT "community_posts_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "community_posts_title_check" CHECK (char_length("title") BETWEEN 1 AND 120),
  CONSTRAINT "community_posts_content_check" CHECK (char_length("content") BETWEEN 1 AND 5000),
  CONSTRAINT "community_posts_state_check" CHECK (
    (
      "status" = 'PUBLISHED'
      AND "hidden_at" IS NULL
      AND "hidden_by_user_id" IS NULL
      AND "deleted_at" IS NULL
      AND "deleted_by_user_id" IS NULL
    )
    OR (
      "status" = 'HIDDEN'
      AND "hidden_at" IS NOT NULL
      AND "hidden_by_user_id" IS NOT NULL
      AND "deleted_at" IS NULL
      AND "deleted_by_user_id" IS NULL
    )
    OR (
      "status" = 'DELETED'
      AND "hidden_at" IS NULL
      AND "hidden_by_user_id" IS NULL
      AND "deleted_at" IS NOT NULL
      AND "deleted_by_user_id" IS NOT NULL
    )
  )
);

ALTER TABLE "community_posts"
  ADD CONSTRAINT "community_posts_author_user_id_fkey"
  FOREIGN KEY ("author_user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "community_posts"
  ADD CONSTRAINT "community_posts_hidden_by_user_id_fkey"
  FOREIGN KEY ("hidden_by_user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "community_posts"
  ADD CONSTRAINT "community_posts_deleted_by_user_id_fkey"
  FOREIGN KEY ("deleted_by_user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

CREATE INDEX "community_posts_status_published_idx"
  ON "community_posts"("status", "published_at" DESC, "id" DESC);

CREATE INDEX "community_posts_category_status_published_idx"
  ON "community_posts"("category", "status", "published_at" DESC, "id" DESC);

-- 隐藏/恢复只开放给管理员工作台；发帖与作者删除只要求登录身份。
INSERT INTO "permissions" ("id", "code", "name", "description", "system_only")
VALUES (
  '00000000-0000-4000-8000-000000002453',
  'community:manage',
  '管理社群帖子',
  '在管理员工作台隐藏或恢复社群帖子',
  true
);

INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE role."id" = '00000000-0000-4000-8000-000000000001'
  AND role."code" = 'system_admin'
  AND permission."id" = '00000000-0000-4000-8000-000000002453'
  AND permission."code" = 'community:manage';

-- 迁移自检：表、关键约束、权限目录与管理员授权，任一缺失即整体回滚。
-- MigrationSelfCheck
DO $$
DECLARE
  actual_count INTEGER;
BEGIN
  SELECT count(*)::integer
  INTO actual_count
  FROM information_schema.tables
  WHERE table_schema = current_schema()
    AND table_name = 'community_posts';
  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'community migration invariant mismatch: table';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM pg_constraint AS constraint_entry
  JOIN pg_class AS table_entry ON table_entry.oid = constraint_entry.conrelid
  JOIN pg_namespace AS namespace_entry ON namespace_entry.oid = table_entry.relnamespace
  WHERE namespace_entry.nspname = current_schema()
    AND table_entry.relname = 'community_posts'
    AND constraint_entry.conname IN (
    'community_posts_title_check',
    'community_posts_content_check',
    'community_posts_state_check'
  );
  IF actual_count <> 3 THEN
    RAISE EXCEPTION 'community migration invariant mismatch: constraints';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "permissions"
  WHERE "id" = '00000000-0000-4000-8000-000000002453'::uuid
    AND "code" = 'community:manage'
    AND "system_only" = true;
  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'community migration invariant mismatch: permission catalog';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE role."id" = '00000000-0000-4000-8000-000000000001'
    AND role."code" = 'system_admin'
    AND permission."code" = 'community:manage';
  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'community migration invariant mismatch: manage grant';
  END IF;
END
$$;

COMMIT;
