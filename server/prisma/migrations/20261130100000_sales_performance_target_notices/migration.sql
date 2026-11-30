BEGIN;

-- 管理员代运营调整业绩目标后的待确认提醒：每个运营只保留最新一次调整，
-- 用递增 version 防止管理员连续修改时旧弹窗确认掉新内容。
CREATE TABLE "sales_performance_target_notices" (
  "user_id" UUID NOT NULL,
  "version" INTEGER NOT NULL DEFAULT 1,
  "changes" JSONB NOT NULL,
  "changed_by_user_id" UUID NOT NULL,
  "changed_at" TIMESTAMPTZ(6) NOT NULL,
  "acknowledged_at" TIMESTAMPTZ(6),
  "updated_at" TIMESTAMPTZ(6) NOT NULL,

  CONSTRAINT "sales_performance_target_notices_pkey" PRIMARY KEY ("user_id"),
  CONSTRAINT "sales_performance_target_notices_version_check" CHECK ("version" > 0),
  CONSTRAINT "sales_performance_target_notices_changes_check" CHECK (
    jsonb_typeof("changes") = 'array'
    AND jsonb_array_length("changes") > 0
  )
);

ALTER TABLE "sales_performance_target_notices"
  ADD CONSTRAINT "sales_performance_target_notices_user_id_fkey"
  FOREIGN KEY ("user_id") REFERENCES "users"("id")
  ON DELETE CASCADE ON UPDATE RESTRICT;

ALTER TABLE "sales_performance_target_notices"
  ADD CONSTRAINT "sales_performance_target_notices_changed_by_user_id_fkey"
  FOREIGN KEY ("changed_by_user_id") REFERENCES "users"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

-- MigrationSelfCheck
DO $$
DECLARE
  actual_count INTEGER;
BEGIN
  SELECT count(*)::integer
  INTO actual_count
  FROM information_schema.tables
  WHERE table_schema = current_schema()
    AND table_name = 'sales_performance_target_notices';
  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'sales performance target notice migration invariant mismatch: table';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM pg_constraint AS constraint_entry
  JOIN pg_class AS table_entry ON table_entry.oid = constraint_entry.conrelid
  JOIN pg_namespace AS namespace_entry ON namespace_entry.oid = table_entry.relnamespace
  WHERE namespace_entry.nspname = current_schema()
    AND table_entry.relname = 'sales_performance_target_notices'
    AND constraint_entry.conname IN (
    'sales_performance_target_notices_pkey',
    'sales_performance_target_notices_version_check',
    'sales_performance_target_notices_changes_check',
    'sales_performance_target_notices_user_id_fkey',
    'sales_performance_target_notices_changed_by_user_id_fkey'
  );
  IF actual_count <> 5 THEN
    RAISE EXCEPTION 'sales performance target notice migration invariant mismatch: constraints';
  END IF;
END $$;

COMMIT;
