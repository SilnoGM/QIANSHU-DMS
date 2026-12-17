BEGIN;

-- 运营杂费通知：入账与作废两个事件。
-- 预建站内与企业微信两条渠道并默认停用；按通知中心现行约定不内置消息内容，
-- 管理员在事件配置页补充正文并启用渠道后才会发送。
INSERT INTO "notification_event_channels" (
  "event_type",
  "channel",
  "send_method",
  "enabled",
  "target_mode",
  "target_config",
  "ttl_seconds",
  "quiet_hours",
  "allow_sensitive",
  "version"
)
VALUES
  (
    'OPERATING_MISC_EXPENSE_POSTED',
    'IN_APP',
    'IN_APP',
    false,
    'COMMAND_TARGET',
    '{}'::jsonb,
    NULL,
    NULL,
    false,
    1
  ),
  (
    'OPERATING_MISC_EXPENSE_POSTED',
    'WECOM',
    'APP',
    false,
    'COMMAND_TARGET',
    '{}'::jsonb,
    86400,
    '{"enabled":true,"start":"23:00","end":"08:45","timezone":"Asia/Shanghai"}'::jsonb,
    true,
    1
  ),
  (
    'OPERATING_MISC_EXPENSE_VOIDED',
    'IN_APP',
    'IN_APP',
    false,
    'COMMAND_TARGET',
    '{}'::jsonb,
    NULL,
    NULL,
    false,
    1
  ),
  (
    'OPERATING_MISC_EXPENSE_VOIDED',
    'WECOM',
    'APP',
    false,
    'COMMAND_TARGET',
    '{}'::jsonb,
    86400,
    '{"enabled":true,"start":"23:00","end":"08:45","timezone":"Asia/Shanghai"}'::jsonb,
    true,
    1
  )
ON CONFLICT ("event_type", "channel") DO NOTHING;

-- MigrationSelfCheck
DO $$
DECLARE
  channel_count integer;
BEGIN
  SELECT count(*)::integer
  INTO channel_count
  FROM "notification_event_channels"
  WHERE "event_type" IN (
    'OPERATING_MISC_EXPENSE_POSTED',
    'OPERATING_MISC_EXPENSE_VOIDED'
  );

  IF channel_count <> 4 THEN
    RAISE EXCEPTION 'operating misc expense notification migration invariant mismatch: channels';
  END IF;
END;
$$;

COMMIT;
