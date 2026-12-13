BEGIN;

-- TechnicianStarred
-- 师傅星标只影响首页名录展示（姓名前标记），不改变排序与维护权限；历史记录默认 false。
ALTER TABLE "technician_contacts"
  ADD COLUMN "is_starred" BOOLEAN NOT NULL DEFAULT false;

-- 自校验：列必须存在、非空且默认 false，防止迁移静默回退。
DO $$
DECLARE
  actual_type TEXT;
  actual_nullable TEXT;
  actual_default TEXT;
BEGIN
  SELECT data_type, is_nullable, column_default
  INTO actual_type, actual_nullable, actual_default
  FROM information_schema.columns
  WHERE table_schema = current_schema()
    AND table_name = 'technician_contacts'
    AND column_name = 'is_starred';

  IF actual_type IS NULL THEN
    RAISE EXCEPTION 'technician starred column missing' USING ERRCODE = '23514';
  END IF;
  IF actual_type <> 'boolean' OR actual_nullable <> 'NO' OR actual_default NOT LIKE 'false%' THEN
    RAISE EXCEPTION 'technician starred column invariant mismatch' USING ERRCODE = '23514';
  END IF;
END $$;

COMMIT;
