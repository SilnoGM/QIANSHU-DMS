BEGIN;

-- FinanceSalesOrderRead
-- 2026-12-10 决策：财务在对账详情点击「实际已收款」查看该销售单收了哪些钱，
-- 收款弹窗按销售单 ID 读取销售订单详情。sales-orders:read 是可委派的普通业务权限，
-- 这里只授予内置财务角色；不修改 schema、权限目录、其它角色授权与任何业务数据行。
INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE role."code" = 'finance_staff'
  AND permission."code" = 'sales-orders:read'
  AND NOT EXISTS (
    SELECT 1
    FROM "role_permissions" AS grant_entry
    WHERE grant_entry."role_id" = role."id"
      AND grant_entry."permission_id" = permission."id"
  );

-- MigrationSelfCheck
-- 同一事务内证明：权限目录里该码唯一且可委派；财务角色凡存在就必须已持有该授权
-- （角色由 seed 建立，全新库此处可为空集），任一不满足即整体回滚。
DO $$
DECLARE
  delegable_total INTEGER;
  role_total INTEGER;
  grant_total INTEGER;
BEGIN
  SELECT count(*)::integer
  INTO delegable_total
  FROM "permissions"
  WHERE "code" = 'sales-orders:read'
    AND "system_only" = false;

  IF delegable_total <> 1 THEN
    RAISE EXCEPTION 'finance sales order read migration invariant mismatch: permission catalog';
  END IF;

  SELECT count(*)::integer
  INTO role_total
  FROM "roles"
  WHERE "code" = 'finance_staff';

  SELECT count(*)::integer
  INTO grant_total
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role
    ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission
    ON permission."id" = grant_entry."permission_id"
  WHERE role."code" = 'finance_staff'
    AND permission."code" = 'sales-orders:read';

  IF grant_total <> role_total THEN
    RAISE EXCEPTION 'finance sales order read migration invariant mismatch: role grants';
  END IF;
END;
$$;

COMMIT;
