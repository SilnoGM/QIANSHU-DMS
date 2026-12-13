BEGIN;

-- SeedOperationsReportWorkbenchPermission
-- 「千树运营报表」是原首页仪表盘迁入「个人首页」后的独立顶部工作台：运营、财务、
-- 采运与系统管理员都需要访问。准入码只为分组可见与直接 URL 准入服务，与业务域权限
-- 解耦；组内页面继续按 sales-performance:read、sales-orders:read 等业务码渲染数据。
-- 权限可委派（system_only = false），后续自定义角色可由角色权限管理自行勾选。
INSERT INTO "permissions" (
  "id",
  "code",
  "name",
  "description",
  "system_only"
)
VALUES (
  '00000000-0000-4000-8000-000000002470',
  'workbench:operations-report',
  '进入千树运营报表',
  '顶级导航准入：可见并进入千树运营报表-个人首页',
  false
);

-- GrantBuiltinRoles
-- 迁移负责已存在数据库的内置角色授权；全新数据库可能尚未执行角色种子，此时不创建
-- 角色、只跳过授权，seed 会为新建角色写入同一权限。system_admin 由首个认证迁移建立，
-- 任何已迁移数据库都必须存在。
INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE permission."code" = 'workbench:operations-report'
  AND role."code" IN (
    'system_admin',
    'operations_staff',
    'finance_staff',
    'purchasing_staff'
  );

-- MigrationSelfCheck
-- 权限目录、目标角色授权与 system_admin 存在性必须同时成立，否则整体回滚。
DO $$
DECLARE
  actual_count INTEGER;
  expected_count INTEGER;
BEGIN
  SELECT count(*)::integer
  INTO actual_count
  FROM "permissions"
  WHERE "id" = '00000000-0000-4000-8000-000000002470'
    AND "code" = 'workbench:operations-report'
    AND "name" = '进入千树运营报表'
    AND "description" = '顶级导航准入：可见并进入千树运营报表-个人首页'
    AND "system_only" = false;

  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'operations report workbench permission migration invariant mismatch: permission catalog';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE permission."code" = 'workbench:operations-report'
    AND role."code" IN (
      'system_admin',
      'operations_staff',
      'finance_staff',
      'purchasing_staff'
    );

  SELECT count(*)::integer
  INTO expected_count
  FROM "roles"
  WHERE "code" IN (
    'system_admin',
    'operations_staff',
    'finance_staff',
    'purchasing_staff'
  );

  IF expected_count < 1 THEN
    RAISE EXCEPTION 'operations report workbench permission migration invariant mismatch: system admin missing';
  END IF;

  IF actual_count <> expected_count THEN
    RAISE EXCEPTION 'operations report workbench permission migration invariant mismatch: role grants';
  END IF;
END;
$$;

COMMIT;
