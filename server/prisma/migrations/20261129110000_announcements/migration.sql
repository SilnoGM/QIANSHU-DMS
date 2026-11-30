BEGIN;

-- 首页公告 Banner：一期只存文案与渐变主题，不引用媒体资产。
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'ANNOUNCEMENT_CREATED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'ANNOUNCEMENT_UPDATED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'ANNOUNCEMENT_DELETED';

CREATE TYPE "announcement_theme" AS ENUM ('GREEN', 'BLUE', 'PURPLE', 'AMBER');

CREATE TABLE "announcements" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "title" VARCHAR(120) NOT NULL,
  "subtitle" VARCHAR(240),
  "badge_text" VARCHAR(32),
  "cta_label" VARCHAR(32),
  "link_url" VARCHAR(2048),
  "theme" "announcement_theme" NOT NULL DEFAULT 'GREEN',
  "sort_order" INTEGER NOT NULL DEFAULT 0,
  "enabled" BOOLEAN NOT NULL DEFAULT true,
  "starts_at" TIMESTAMPTZ(6),
  "ends_at" TIMESTAMPTZ(6),
  "created_by_user_id" UUID NOT NULL,
  "updated_by_user_id" UUID NOT NULL,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,

  CONSTRAINT "announcements_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "announcements_title_check" CHECK (char_length("title") BETWEEN 1 AND 120),
  CONSTRAINT "announcements_subtitle_check"
    CHECK ("subtitle" IS NULL OR char_length("subtitle") BETWEEN 1 AND 240),
  CONSTRAINT "announcements_badge_text_check"
    CHECK ("badge_text" IS NULL OR char_length("badge_text") BETWEEN 1 AND 32),
  CONSTRAINT "announcements_cta_label_check"
    CHECK ("cta_label" IS NULL OR char_length("cta_label") BETWEEN 1 AND 32),
  CONSTRAINT "announcements_link_url_check"
    CHECK ("link_url" IS NULL OR char_length("link_url") BETWEEN 1 AND 2048),
  CONSTRAINT "announcements_sort_order_check" CHECK ("sort_order" >= 0),
  CONSTRAINT "announcements_window_check"
    CHECK ("starts_at" IS NULL OR "ends_at" IS NULL OR "ends_at" > "starts_at")
);

ALTER TABLE "announcements"
  ADD CONSTRAINT "announcements_created_by_user_id_fkey"
  FOREIGN KEY ("created_by_user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "announcements"
  ADD CONSTRAINT "announcements_updated_by_user_id_fkey"
  FOREIGN KEY ("updated_by_user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

CREATE INDEX "announcements_active_sort_idx"
  ON "announcements"("enabled", "sort_order", "starts_at", "ends_at");

-- 公告管理属于管理员工作台能力，只授内置系统管理员。
INSERT INTO "permissions" ("id", "code", "name", "description", "system_only")
VALUES (
  '00000000-0000-4000-8000-000000002452',
  'announcements:manage',
  '维护首页公告',
  '在管理员工作台创建、编辑、启停和删除首页公告 Banner',
  true
);

INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE role."id" = '00000000-0000-4000-8000-000000000001'
  AND role."code" = 'system_admin'
  AND permission."id" = '00000000-0000-4000-8000-000000002452'
  AND permission."code" = 'announcements:manage';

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
    AND table_name = 'announcements';
  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'announcements migration invariant mismatch: table';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM pg_constraint AS constraint_entry
  JOIN pg_class AS table_entry ON table_entry.oid = constraint_entry.conrelid
  JOIN pg_namespace AS namespace_entry ON namespace_entry.oid = table_entry.relnamespace
  WHERE namespace_entry.nspname = current_schema()
    AND table_entry.relname = 'announcements'
    AND constraint_entry.conname IN (
    'announcements_title_check',
    'announcements_sort_order_check',
    'announcements_window_check'
  );
  IF actual_count <> 3 THEN
    RAISE EXCEPTION 'announcements migration invariant mismatch: constraints';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "permissions"
  WHERE "id" = '00000000-0000-4000-8000-000000002452'::uuid
    AND "code" = 'announcements:manage'
    AND "system_only" = true;
  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'announcements migration invariant mismatch: permission catalog';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE role."id" = '00000000-0000-4000-8000-000000000001'
    AND role."code" = 'system_admin'
    AND permission."code" = 'announcements:manage';
  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'announcements migration invariant mismatch: manage grant';
  END IF;
END
$$;

COMMIT;
