BEGIN;

-- 静态节点续费通知：申请、补收款码、完成三个事件。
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
    'PROXY_NODE_RENEWAL_PENDING',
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
    'PROXY_NODE_RENEWAL_PENDING',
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
    'PROXY_NODE_RENEWAL_PAYMENT_CODE_REQUIRED',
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
    'PROXY_NODE_RENEWAL_PAYMENT_CODE_REQUIRED',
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
    'PROXY_NODE_RENEWAL_COMPLETED',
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
    'PROXY_NODE_RENEWAL_COMPLETED',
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
    'PROXY_NODE_RENEWAL_PENDING',
    'PROXY_NODE_RENEWAL_PAYMENT_CODE_REQUIRED',
    'PROXY_NODE_RENEWAL_COMPLETED'
  );

  IF channel_count <> 6 THEN
    RAISE EXCEPTION 'proxy node renewal notification migration invariant mismatch: channels';
  END IF;
END;
$$;

COMMIT;
