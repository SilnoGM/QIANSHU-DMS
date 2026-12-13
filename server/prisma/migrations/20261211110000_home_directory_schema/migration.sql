BEGIN;

-- HomeDirectoryAuditEvents
-- 首页常用外链与师傅名录的创建、修改、删除留痕。追加在枚举末尾与数据库顺序一致；
-- 本迁移不引用这些新值，因此可与表结构放在同一事务。
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'EXTERNAL_LINK_CREATED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'EXTERNAL_LINK_UPDATED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'EXTERNAL_LINK_DELETED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'TECHNICIAN_CREATED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'TECHNICIAN_UPDATED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'TECHNICIAN_DELETED';

-- TechnicianKind
-- 维修师傅与堆高机师傅是两个独立名单；同一人可以同时出现在两个名单。
CREATE TYPE "technician_kind" AS ENUM ('REPAIR', 'FORKLIFT');

-- ExternalLinks
-- 管理员统一配置、所有登录用户可见的首页快捷入口。url 只允许 http(s)，
-- 避免 javascript:/data: 等危险协议从后台配置进入浏览器。
CREATE TABLE "external_links" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "name" VARCHAR(60) NOT NULL,
  "url" VARCHAR(2048) NOT NULL,
  "icon_key" VARCHAR(40) NOT NULL,
  "sort_order" INTEGER NOT NULL DEFAULT 0,
  "enabled" BOOLEAN NOT NULL DEFAULT true,
  "created_by_user_id" UUID NOT NULL,
  "updated_by_user_id" UUID NOT NULL,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,

  CONSTRAINT "external_links_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "external_links_name_check" CHECK (char_length("name") BETWEEN 1 AND 60),
  CONSTRAINT "external_links_url_check"
    CHECK (char_length("url") BETWEEN 1 AND 2048 AND "url" ~ '^https?://'),
  CONSTRAINT "external_links_icon_key_check" CHECK (char_length("icon_key") BETWEEN 1 AND 40),
  CONSTRAINT "external_links_sort_order_check" CHECK ("sort_order" >= 0)
);

ALTER TABLE "external_links"
  ADD CONSTRAINT "external_links_created_by_user_id_fkey"
  FOREIGN KEY ("created_by_user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "external_links"
  ADD CONSTRAINT "external_links_updated_by_user_id_fkey"
  FOREIGN KEY ("updated_by_user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

CREATE INDEX "external_links_active_sort_idx"
  ON "external_links"("enabled", "sort_order", "created_at");

-- TechnicianContacts
-- 两个独立名单共用一张表，kind 区分；specialties 用 JSONB 数组保存最多 6 个专长标签。
CREATE TABLE "technician_contacts" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "kind" "technician_kind" NOT NULL,
  "name" VARCHAR(20) NOT NULL,
  "area" VARCHAR(40) NOT NULL,
  "phone" VARCHAR(24) NOT NULL,
  "line_id" VARCHAR(40),
  "specialties" JSONB NOT NULL DEFAULT '[]'::jsonb,
  "created_by_user_id" UUID NOT NULL,
  "updated_by_user_id" UUID NOT NULL,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,

  CONSTRAINT "technician_contacts_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "technician_contacts_name_check" CHECK (char_length("name") BETWEEN 1 AND 20),
  CONSTRAINT "technician_contacts_area_check" CHECK (char_length("area") BETWEEN 1 AND 40),
  CONSTRAINT "technician_contacts_phone_check"
    CHECK (char_length("phone") BETWEEN 6 AND 24 AND "phone" ~ '^[0-9+() -]+$'),
  CONSTRAINT "technician_contacts_line_id_check"
    CHECK ("line_id" IS NULL OR char_length("line_id") BETWEEN 1 AND 40),
  CONSTRAINT "technician_contacts_specialties_check"
    CHECK (jsonb_typeof("specialties") = 'array' AND jsonb_array_length("specialties") <= 6)
);

ALTER TABLE "technician_contacts"
  ADD CONSTRAINT "technician_contacts_created_by_user_id_fkey"
  FOREIGN KEY ("created_by_user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "technician_contacts"
  ADD CONSTRAINT "technician_contacts_updated_by_user_id_fkey"
  FOREIGN KEY ("updated_by_user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

CREATE INDEX "technician_contacts_kind_created_idx"
  ON "technician_contacts"("kind", "created_at" DESC);

-- Permissions
-- 外链管理只授系统管理员；师傅名录允许运营新增并维护本人记录，管理员可维护全部。
INSERT INTO "permissions" ("id", "code", "name", "description", "system_only")
VALUES
  (
    '00000000-0000-4000-8000-000000002471',
    'external-links:manage',
    '维护常用外链',
    '在首页管理弹窗创建、编辑、启停和删除常用外链',
    true
  ),
  (
    '00000000-0000-4000-8000-000000002472',
    'technicians:manage-own',
    '维护本人师傅名录',
    '新增师傅，并修改或删除本人新增的维修/堆高机师傅记录',
    false
  ),
  (
    '00000000-0000-4000-8000-000000002473',
    'technicians:manage-all',
    '管理全部师傅名录',
    '修改或删除任意用户新增的维修/堆高机师傅记录',
    true
  );

INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE role."id" = '00000000-0000-4000-8000-000000000001'
  AND role."code" = 'system_admin'
  AND permission."id" IN (
    '00000000-0000-4000-8000-000000002471',
    '00000000-0000-4000-8000-000000002472',
    '00000000-0000-4000-8000-000000002473'
  );

-- 全新数据库可能尚未执行角色种子，此时不创建运营角色、只跳过授权；seed 会补齐。
INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE role."code" = 'operations_staff'
  AND permission."code" = 'technicians:manage-own'
ON CONFLICT DO NOTHING;

-- MigrationSelfCheck
DO $$
DECLARE
  actual_count INTEGER;
  expected_count INTEGER;
BEGIN
  SELECT count(*)::integer
  INTO actual_count
  FROM information_schema.tables
  WHERE table_schema = current_schema()
    AND table_name IN ('external_links', 'technician_contacts');
  IF actual_count <> 2 THEN
    RAISE EXCEPTION 'home directory migration invariant mismatch: tables';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM pg_constraint AS constraint_entry
  JOIN pg_class AS table_entry ON table_entry.oid = constraint_entry.conrelid
  JOIN pg_namespace AS namespace_entry ON namespace_entry.oid = table_entry.relnamespace
  WHERE namespace_entry.nspname = current_schema()
    AND table_entry.relname IN ('external_links', 'technician_contacts')
    AND constraint_entry.conname IN (
      'external_links_url_check',
      'external_links_sort_order_check',
      'technician_contacts_phone_check',
      'technician_contacts_specialties_check'
    );
  IF actual_count <> 4 THEN
    RAISE EXCEPTION 'home directory migration invariant mismatch: constraints';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM pg_enum AS enum_entry
  JOIN pg_type AS type_entry ON type_entry.oid = enum_entry.enumtypid
  JOIN pg_namespace AS namespace_entry ON namespace_entry.oid = type_entry.typnamespace
  WHERE namespace_entry.nspname = current_schema()
    AND type_entry.typname = 'audit_event_type'
    AND enum_entry.enumlabel IN (
      'EXTERNAL_LINK_CREATED',
      'EXTERNAL_LINK_UPDATED',
      'EXTERNAL_LINK_DELETED',
      'TECHNICIAN_CREATED',
      'TECHNICIAN_UPDATED',
      'TECHNICIAN_DELETED'
    );
  IF actual_count <> 6 THEN
    RAISE EXCEPTION 'home directory migration invariant mismatch: audit events';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM pg_enum AS enum_entry
  JOIN pg_type AS type_entry ON type_entry.oid = enum_entry.enumtypid
  JOIN pg_namespace AS namespace_entry ON namespace_entry.oid = type_entry.typnamespace
  WHERE namespace_entry.nspname = current_schema()
    AND type_entry.typname = 'technician_kind'
    AND enum_entry.enumlabel IN ('REPAIR', 'FORKLIFT');
  IF actual_count <> 2 THEN
    RAISE EXCEPTION 'home directory migration invariant mismatch: technician kind';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "permissions"
  WHERE ("id" = '00000000-0000-4000-8000-000000002471'::uuid
      AND "code" = 'external-links:manage'
      AND "system_only" = true)
    OR ("id" = '00000000-0000-4000-8000-000000002472'::uuid
      AND "code" = 'technicians:manage-own'
      AND "system_only" = false)
    OR ("id" = '00000000-0000-4000-8000-000000002473'::uuid
      AND "code" = 'technicians:manage-all'
      AND "system_only" = true);
  IF actual_count <> 3 THEN
    RAISE EXCEPTION 'home directory migration invariant mismatch: permission catalog';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE role."id" = '00000000-0000-4000-8000-000000000001'
    AND role."code" = 'system_admin'
    AND permission."code" IN (
      'external-links:manage',
      'technicians:manage-own',
      'technicians:manage-all'
    );
  IF actual_count <> 3 THEN
    RAISE EXCEPTION 'home directory migration invariant mismatch: system admin grants';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE role."code" = 'operations_staff'
    AND permission."code" = 'technicians:manage-own';

  SELECT count(*)::integer
  INTO expected_count
  FROM "roles"
  WHERE "code" = 'operations_staff';

  IF actual_count <> expected_count THEN
    RAISE EXCEPTION 'home directory migration invariant mismatch: operations grant';
  END IF;
END;
$$;

COMMIT;
