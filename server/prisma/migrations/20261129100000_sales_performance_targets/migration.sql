BEGIN;

-- 业绩目标：按用户 + 周期（自然月/自然年）唯一；金额固定台币。
-- 目标由用户自助维护当前月/年，管理员可维护任意年月；本迁移只建结构、权限与审计枚举。
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'SALES_PERFORMANCE_TARGET_UPDATED';

CREATE TYPE "sales_performance_target_period" AS ENUM ('MONTH', 'YEAR');

CREATE TABLE "sales_performance_targets" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "user_id" UUID NOT NULL,
  "period_type" "sales_performance_target_period" NOT NULL,
  "period_start" DATE NOT NULL,
  "target_amount" NUMERIC(30,2) NOT NULL,
  "created_by_user_id" UUID NOT NULL,
  "updated_by_user_id" UUID NOT NULL,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,

  CONSTRAINT "sales_performance_targets_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "sales_performance_targets_user_period_key"
    UNIQUE ("user_id", "period_type", "period_start"),
  CONSTRAINT "sales_performance_targets_amount_check" CHECK ("target_amount" > 0),
  CONSTRAINT "sales_performance_targets_period_shape_check" CHECK (
    ("period_type" = 'MONTH' AND EXTRACT(DAY FROM "period_start") = 1)
    OR (
      "period_type" = 'YEAR'
      AND EXTRACT(MONTH FROM "period_start") = 1
      AND EXTRACT(DAY FROM "period_start") = 1
    )
  )
);

ALTER TABLE "sales_performance_targets"
  ADD CONSTRAINT "sales_performance_targets_user_id_fkey"
  FOREIGN KEY ("user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "sales_performance_targets"
  ADD CONSTRAINT "sales_performance_targets_created_by_user_id_fkey"
  FOREIGN KEY ("created_by_user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "sales_performance_targets"
  ADD CONSTRAINT "sales_performance_targets_updated_by_user_id_fkey"
  FOREIGN KEY ("updated_by_user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

CREATE INDEX "sales_performance_targets_period_user_idx"
  ON "sales_performance_targets"("period_type", "period_start", "user_id");

-- 排行榜读取权限可委派给业务角色；管理页写入权限只授内置系统管理员。
INSERT INTO "permissions" ("id", "code", "name", "description", "system_only")
VALUES
  (
    '00000000-0000-4000-8000-000000002450',
    'sales-performance:read',
    '查看看板业绩',
    '查看本人业绩目标与台币业绩排行榜',
    false
  ),
  (
    '00000000-0000-4000-8000-000000002451',
    'sales-performance:manage',
    '配置业绩目标',
    '在管理员工作台查看和配置任意用户的年度、月度业绩目标',
    true
  );

INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE permission."code" = 'sales-performance:read'
  AND role."code" IN (
    'system_admin',
    'operations_staff',
    'purchasing_staff',
    'finance_staff'
  );

INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE role."id" = '00000000-0000-4000-8000-000000000001'
  AND role."code" = 'system_admin'
  AND permission."id" = '00000000-0000-4000-8000-000000002451'
  AND permission."code" = 'sales-performance:manage';

-- 迁移自检：结构、权限目录、管理员授权，以及所有已存在目标角色的读取授权。
-- 新增枚举值在同一事务内不可比较，因此不把审计枚举纳入本块。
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
    AND table_name = 'sales_performance_targets';
  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'sales performance migration invariant mismatch: table';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM pg_constraint AS constraint_entry
  JOIN pg_class AS table_entry ON table_entry.oid = constraint_entry.conrelid
  JOIN pg_namespace AS namespace_entry ON namespace_entry.oid = table_entry.relnamespace
  WHERE namespace_entry.nspname = current_schema()
    AND table_entry.relname = 'sales_performance_targets'
    AND constraint_entry.conname IN (
    'sales_performance_targets_user_period_key',
    'sales_performance_targets_amount_check',
    'sales_performance_targets_period_shape_check'
  );
  IF actual_count <> 3 THEN
    RAISE EXCEPTION 'sales performance migration invariant mismatch: constraints';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "permissions"
  WHERE "id" IN (
    '00000000-0000-4000-8000-000000002450'::uuid,
    '00000000-0000-4000-8000-000000002451'::uuid
  )
    AND "code" IN ('sales-performance:read', 'sales-performance:manage');
  IF actual_count <> 2 THEN
    RAISE EXCEPTION 'sales performance migration invariant mismatch: permission catalog';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE role."id" = '00000000-0000-4000-8000-000000000001'
    AND role."code" = 'system_admin'
    AND permission."code" = 'sales-performance:manage'
    AND permission."system_only" = true;
  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'sales performance migration invariant mismatch: manage grant';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE permission."code" = 'sales-performance:read'
    AND role."code" IN (
      'system_admin',
      'operations_staff',
      'purchasing_staff',
      'finance_staff'
    );

  SELECT count(*)::integer
  INTO expected_count
  FROM "roles"
  WHERE "code" IN (
    'system_admin',
    'operations_staff',
    'purchasing_staff',
    'finance_staff'
  );

  IF actual_count <> expected_count THEN
    RAISE EXCEPTION 'sales performance migration invariant mismatch: read grants';
  END IF;
END
$$;

COMMIT;
