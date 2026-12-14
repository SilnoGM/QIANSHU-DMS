BEGIN;

-- 采购付款已付通知：财务记录付款（含上传截图）后通知采购单创建人。
-- 预建站内与企业微信两条事件渠道，默认动态目标（采购单创建人）；
-- 按通知中心现行约定不内置任何消息内容，管理员在事件配置页补充正文并启用渠道后才会发送。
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
    'PURCHASE_PAYABLE_PAID',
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
    'PURCHASE_PAYABLE_PAID',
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
  WHERE "event_type" = 'PURCHASE_PAYABLE_PAID';

  IF channel_count <> 2 THEN
    RAISE EXCEPTION 'purchase payable paid notification migration invariant mismatch: channels';
  END IF;
END;
$$;

COMMIT;
