BEGIN;

-- 开票审核自动托管：独立全局开关 + 按提交版本的任务表 + 审计枚举 + 权限。
-- 开关只影响此后提交或重新提交的开票申请；任务表记录领取、重试与失败原因，
-- 申请单本身仍以 invoice_requests.status 为准。执行账号复用既有托管账号，
-- 并把显示名与用户名改为跨业务通用的 DMS 系统托管；账号仍保持无角色、不可登录。

ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'INVOICE_AUTO_REVIEW_SETTING_UPDATED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'INVOICE_REQUEST_AUTO_REVIEW_FAILED';

CREATE TYPE "invoice_auto_review_job_state" AS ENUM ('PENDING', 'PROCESSING', 'SUCCEEDED', 'CANCELLED', 'FAILED');

CREATE TABLE "invoice_auto_review_settings" (
  "id" VARCHAR(32) NOT NULL,
  "enabled" BOOLEAN NOT NULL DEFAULT false,
  "version" INTEGER NOT NULL DEFAULT 1,
  "updated_by_user_id" UUID,
  "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "last_scan_at" TIMESTAMPTZ(6),

  CONSTRAINT "invoice_auto_review_settings_pkey" PRIMARY KEY ("id")
);

ALTER TABLE "invoice_auto_review_settings"
  ADD CONSTRAINT "invoice_auto_review_settings_updated_by_user_id_fkey"
  FOREIGN KEY ("updated_by_user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

INSERT INTO "invoice_auto_review_settings" ("id", "enabled")
VALUES ('default', false);

CREATE TABLE "invoice_request_auto_review_jobs" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "invoice_request_id" UUID NOT NULL,
  "request_version" INTEGER NOT NULL,
  "state" "invoice_auto_review_job_state" NOT NULL DEFAULT 'PENDING',
  "attempts" INTEGER NOT NULL DEFAULT 0,
  "next_attempt_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "lease_expires_at" TIMESTAMPTZ(6),
  "last_error_code" VARCHAR(64),
  "last_error_message" VARCHAR(500),
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,
  "completed_at" TIMESTAMPTZ(6),

  CONSTRAINT "invoice_request_auto_review_jobs_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "invoice_request_auto_review_jobs_request_version_key" UNIQUE ("invoice_request_id", "request_version"),
  CONSTRAINT "invoice_request_auto_review_jobs_attempts_nonnegative_check" CHECK ("attempts" >= 0),
  CONSTRAINT "invoice_request_auto_review_jobs_request_version_positive_check" CHECK ("request_version" >= 1)
);

ALTER TABLE "invoice_request_auto_review_jobs"
  ADD CONSTRAINT "invoice_request_auto_review_jobs_invoice_request_id_fkey"
  FOREIGN KEY ("invoice_request_id") REFERENCES "invoice_requests"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

CREATE INDEX "invoice_request_auto_review_jobs_state_next_idx"
  ON "invoice_request_auto_review_jobs"("state", "next_attempt_at");

-- 开关会跳过人工复核，默认只授系统管理员；system_only=true 表示不参与角色委派。
INSERT INTO "permissions" ("id", "code", "name", "description", "system_only")
VALUES (
  '00000000-0000-4000-8000-000000002494',
  'invoice-requests:auto-review',
  '维护开票审核自动托管',
  '开启或关闭开票审核自动托管，并读取最近一次任务运行状态',
  true
);

INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE role."id" = '00000000-0000-4000-8000-000000000001'
  AND role."code" = 'system_admin'
  AND permission."code" = 'invoice-requests:auto-review';

-- 复用既有采购自动托管账号：只改显示名与登录名，保留 ID、密码哈希与无角色状态。
UPDATE "users"
SET "username" = 'dms-system-automation',
    "username_normalized" = 'dms-system-automation',
    "display_name" = 'DMS系统托管',
    "updated_at" = CURRENT_TIMESTAMP
WHERE "id" = '00000000-0000-4000-8000-000000002449'
  AND "username_normalized" = 'purchase-review-automation';

-- MigrationSelfCheck
DO $$
DECLARE
  actual_count integer;
  settings_enabled boolean;
BEGIN
  IF to_regclass('public.invoice_auto_review_settings') IS NULL THEN
    RAISE EXCEPTION 'invoice auto review migration invariant mismatch: settings table missing';
  END IF;

  IF to_regclass('public.invoice_request_auto_review_jobs') IS NULL THEN
    RAISE EXCEPTION 'invoice auto review migration invariant mismatch: jobs table missing';
  END IF;

  SELECT enabled INTO settings_enabled
  FROM "invoice_auto_review_settings"
  WHERE "id" = 'default';

  IF settings_enabled IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'invoice auto review migration invariant mismatch: default setting';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "permissions"
  WHERE "id" = '00000000-0000-4000-8000-000000002494'
    AND "code" = 'invoice-requests:auto-review'
    AND "system_only" = true;

  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'invoice auto review migration invariant mismatch: permission catalog';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "role_permissions" AS grant_entry
  JOIN "roles" AS role ON role."id" = grant_entry."role_id"
  JOIN "permissions" AS permission ON permission."id" = grant_entry."permission_id"
  WHERE role."code" = 'system_admin'
    AND permission."code" = 'invoice-requests:auto-review';

  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'invoice auto review migration invariant mismatch: system admin grant';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "users" AS user_entry
  WHERE user_entry."id" = '00000000-0000-4000-8000-000000002449'
    AND user_entry."username" = 'dms-system-automation'
    AND user_entry."username_normalized" = 'dms-system-automation'
    AND user_entry."display_name" = 'DMS系统托管';

  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'invoice auto review migration invariant mismatch: automation actor';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "users" AS user_entry
  WHERE user_entry."username_normalized" = 'purchase-review-automation';

  IF actual_count <> 0 THEN
    RAISE EXCEPTION 'invoice auto review migration invariant mismatch: legacy automation username';
  END IF;

  -- 账号必须保持无角色：任何角色都可能带来页面权限或收窄数据范围。
  SELECT count(*)::integer
  INTO actual_count
  FROM "user_roles"
  WHERE "user_id" = '00000000-0000-4000-8000-000000002449';

  IF actual_count <> 0 THEN
    RAISE EXCEPTION 'invoice auto review migration invariant mismatch: automation actor roles';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM "user_profiles"
  WHERE "user_id" = '00000000-0000-4000-8000-000000002449';

  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'invoice auto review migration invariant mismatch: automation profile';
  END IF;
END $$;

COMMIT;
