BEGIN;

-- 看机预约反馈事件：预建站内与企业微信两条渠道，默认动态目标（预约提交人）。
-- 按通知中心现行约定不内置任何消息内容；管理员在事件配置页补充正文并启用渠道后才会发送。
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
    'MACHINE_VIEWING_APPOINTMENT_FEEDBACK',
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
    'MACHINE_VIEWING_APPOINTMENT_FEEDBACK',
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
  WHERE "event_type" = 'MACHINE_VIEWING_APPOINTMENT_FEEDBACK';

  IF channel_count <> 2 THEN
    RAISE EXCEPTION 'machine viewing feedback notification migration invariant mismatch: channels';
  END IF;
END;
$$;

COMMIT;
