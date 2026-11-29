BEGIN;

-- 运营团队业绩汇总读取权限：超级管理员、采运、财务可查看全部运营人员的
-- 目标与台币订单汇总；运营人员仍按 isParticipant 优先看本人数据。
INSERT INTO "permissions" (
  "id",
  "code",
  "name",
  "description",
  "system_only"
)
VALUES (
  '00000000-0000-4000-8000-000000002454',
  'sales-performance:read-team',
  '查看运营团队业绩',
  '查看全部运营人员的业绩目标与台币订单汇总，包含已禁用或离职运营人员的历史业绩',
  false
);

-- 只授予三个只读汇总角色；operations_staff 不授予，保持本人视角优先。
INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE permission."code" = 'sales-performance:read-team'
  AND role."code" IN (
    'system_admin',
    'purchasing_staff',
    'finance_staff'
  );

-- MigrationSelfCheck
-- 角色可能尚未 seed，因此授权数按实际存在的目标角色动态核对；同时证明
-- 运营角色没有被误授，且没有授权给三个角色之外的对象。
DO $$
DECLARE
  actual_count INTEGER;
  expected_count INTEGER;
BEGIN
  SELECT count(*)::integer
  INTO actual_count
  FROM "permissions"
  WHERE "id" = '00000000-0000-4000-8000-000000002454'
    AND "code" = 'sales-performance:read-team'
    AND "name" = '查看运营团队业绩'
    AND "system_only" = false;
  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'sales performance team read migration invariant mismatch: permission catalog';
  END IF;

  SELECT count(*)::integer
  INTO expected_count
  FROM "roles"
  WHERE "code" IN (
    'system_admin',
    'purchasing_staff',
    'finance_staff'
  );

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE permission."code" = 'sales-performance:read-team'
    AND role."code" IN (
      'system_admin',
      'purchasing_staff',
      'finance_staff'
    );
  IF actual_count <> expected_count THEN
    RAISE EXCEPTION 'sales performance team read migration invariant mismatch: target role grants';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE permission."code" = 'sales-performance:read-team'
    AND role."code" NOT IN (
      'system_admin',
      'purchasing_staff',
      'finance_staff'
    );
  IF actual_count <> 0 THEN
    RAISE EXCEPTION 'sales performance team read migration invariant mismatch: unexpected grants';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE permission."code" = 'sales-performance:read-team'
    AND role."code" = 'operations_staff';
  IF actual_count <> 0 THEN
    RAISE EXCEPTION 'sales performance team read migration invariant mismatch: operations grant';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE role."code" = 'system_admin'
    AND permission."code" = 'sales-performance:read-team';
  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'sales performance team read migration invariant mismatch: system admin grant';
  END IF;
END
$$;

COMMIT;
