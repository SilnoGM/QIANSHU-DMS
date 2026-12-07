BEGIN;

-- 顺联航对账页内的两处修正动作：都在「本行核对有误」的处置弹窗里发生，
-- 只属于财务对账场景，因此单独授权，不放大 sales-orders:update / container-batches:update。
INSERT INTO "permissions" (
  "id",
  "code",
  "name",
  "description",
  "system_only"
)
VALUES
  (
    '00000000-0000-4000-8000-000000002467',
    'slh-reconciliation:fix-loading-item',
    '对账页修正装柜信息',
    '在对账详情页修正本行匹配装柜行的代收货款与收货人信息，用于按账单口径纠正装柜记录',
    false
  ),
  (
    '00000000-0000-4000-8000-000000002468',
    'slh-reconciliation:adjust-sales-amount',
    '对账页修正销售金额',
    '在对账详情页按账单尾款与已收、在途收款调整销售订单总额与产品行金额',
    false
  );

-- 只授予财务与系统管理员：对账工作台的使用者是财务，其余角色不得借此改销售金额。
INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE permission."code" IN (
    'slh-reconciliation:fix-loading-item',
    'slh-reconciliation:adjust-sales-amount'
  )
  AND role."code" IN ('system_admin', 'finance_staff');

-- MigrationSelfCheck
DO $$
DECLARE
  actual_count INTEGER;
  expected_count INTEGER;
BEGIN
  SELECT count(*)::integer
  INTO actual_count
  FROM "permissions"
  WHERE "id" IN (
      '00000000-0000-4000-8000-000000002467',
      '00000000-0000-4000-8000-000000002468'
    )
    AND "system_only" = false;
  IF actual_count <> 2 THEN
    RAISE EXCEPTION 'slh reconciliation issue permissions migration invariant mismatch: permission catalog';
  END IF;

  SELECT count(*)::integer
  INTO expected_count
  FROM "roles"
  WHERE "code" IN ('system_admin', 'finance_staff');

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE permission."code" IN (
      'slh-reconciliation:fix-loading-item',
      'slh-reconciliation:adjust-sales-amount'
    )
    AND role."code" IN ('system_admin', 'finance_staff');
  IF actual_count <> expected_count * 2 THEN
    RAISE EXCEPTION 'slh reconciliation issue permissions migration invariant mismatch: target role grants';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE permission."code" IN (
      'slh-reconciliation:fix-loading-item',
      'slh-reconciliation:adjust-sales-amount'
    )
    AND role."code" NOT IN ('system_admin', 'finance_staff');
  IF actual_count <> 0 THEN
    RAISE EXCEPTION 'slh reconciliation issue permissions migration invariant mismatch: unexpected grants';
  END IF;
END
$$;

COMMIT;
