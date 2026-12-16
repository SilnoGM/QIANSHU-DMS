BEGIN;

-- 表外收款取消通知：取消待发群/待确认申请后向财务群播报。
-- 预建企业微信群机器人渠道并默认停用；按通知中心现行约定不内置消息内容，
-- 管理员在事件配置页绑定内部群目标、补充正文并启用后才发送。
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
VALUES (
  'SALES_RECEIPT_CANCELLED',
  'WECOM',
  'ROBOT',
  false,
  'GROUP',
  '{"targetKeys": []}'::jsonb,
  86400,
  NULL,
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
  WHERE "event_type" = 'SALES_RECEIPT_CANCELLED'
    AND "channel" = 'WECOM'
    AND "send_method" = 'ROBOT'
    AND "target_mode" = 'GROUP'
    AND "enabled" = false;

  IF channel_count <> 1 THEN
    RAISE EXCEPTION 'sales receipt cancel notification migration invariant mismatch: channels';
  END IF;
END;
$$;

COMMIT;
