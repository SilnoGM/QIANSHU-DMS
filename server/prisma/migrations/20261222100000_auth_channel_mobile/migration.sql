BEGIN;

-- MobileAuthChannel
-- 只追加认证通道枚举值，供移动端 Bearer 会话与审计使用；本迁移不引用新值。
ALTER TYPE "auth_channel" ADD VALUE IF NOT EXISTS 'MOBILE';

DO $$
BEGIN
  IF (
    SELECT count(*) FROM pg_enum
    JOIN pg_type ON pg_type.oid = pg_enum.enumtypid
    WHERE pg_type.typname = 'auth_channel'
      AND pg_type.typnamespace = current_schema()::regnamespace
      AND pg_enum.enumlabel = 'MOBILE'
  ) <> 1 THEN
    RAISE EXCEPTION 'auth_channel MOBILE value missing' USING ERRCODE = '23514';
  END IF;
END $$;

COMMIT;
