BEGIN;

-- SeedOperatingMiscReadSelfPermission
-- 日常运营报表的运营本人口径需要读取本人在运营杂费中的分摊金额（postings.user_id）。
-- 既有 operating-misc-expenses:read 是财务全量视图权限，不应授予运营；新增独立
-- read-self 权限只授权给系统管理员与运营人员，财务仍持有全量 read，不额外持有本权限，
-- 避免角色权限语义混淆。该权限只用于报表本人口径，不改变财务杂费列表/详情接口门槛。
INSERT INTO "permissions" (
  "id",
  "code",
  "name",
  "description",
  "system_only"
)
VALUES (
  '00000000-0000-4000-8000-000000002495',
  'operating-misc-expenses:read-self',
  '运营杂费：查看本人分摊',
  '查看本人在运营杂费中的分摊金额与类别汇总，仅用于日常运营报表本人口径。',
  false
);

-- GrantBuiltinRoles
-- 与广告/静态节点 read-self 一致：system_admin 全量持有，operations_staff 本人口径持有。
-- 全新数据库尚未 seed 业务角色时跳过，由 seed 在创建角色时补齐同一权限。
INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE permission."code" = 'operating-misc-expenses:read-self'
  AND role."code" IN ('system_admin', 'operations_staff');

-- MigrationSelfCheck
DO $$
DECLARE
  actual_count INTEGER;
  expected_count INTEGER;
BEGIN
  SELECT count(*)::integer
  INTO actual_count
  FROM "permissions"
  WHERE "id" = '00000000-0000-4000-8000-000000002495'
    AND "code" = 'operating-misc-expenses:read-self'
    AND "name" = '运营杂费：查看本人分摊'
    AND "description" = '查看本人在运营杂费中的分摊金额与类别汇总，仅用于日常运营报表本人口径。'
    AND "system_only" = false;

  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'operating misc read-self permission migration invariant mismatch: permission catalog';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE permission."code" = 'operating-misc-expenses:read-self'
    AND role."code" IN ('system_admin', 'operations_staff');

  SELECT count(*)::integer
  INTO expected_count
  FROM "roles"
  WHERE "code" IN ('system_admin', 'operations_staff');

  IF expected_count < 1 THEN
    RAISE EXCEPTION 'operating misc read-self permission migration invariant mismatch: roles missing';
  END IF;

  IF actual_count <> expected_count THEN
    RAISE EXCEPTION 'operating misc read-self permission migration invariant mismatch: role grants';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM "role_permissions" AS grant_entry
    JOIN "roles" AS role ON role."id" = grant_entry."role_id"
    JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
    WHERE permission."code" = 'operating-misc-expenses:read-self'
      AND role."code" = 'finance_staff'
  ) THEN
    RAISE EXCEPTION 'operating misc read-self permission migration invariant mismatch: finance grant';
  END IF;
END;
$$;

COMMIT;
