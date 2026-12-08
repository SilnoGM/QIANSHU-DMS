-- 群机器人 @ 名单快照：动态目标只在发布事务内存在，派发阶段无法再解析，
-- 因此把静态成员与动态目标的合并结果固化到每条群投递。
-- 可空：历史投递保持 NULL，派发时回退读取当前事件配置，行为与迁移前一致。
ALTER TABLE "wecom_deliveries"
  ADD COLUMN "mention_user_ids" JSONB;

ALTER TABLE "wecom_deliveries"
  ADD CONSTRAINT "wecom_deliveries_mention_user_ids_shape_check"
  CHECK ("mention_user_ids" IS NULL OR jsonb_typeof("mention_user_ids") = 'array');

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'wecom_deliveries'
      AND column_name = 'mention_user_ids'
  ) THEN
    RAISE EXCEPTION 'wecom_deliveries.mention_user_ids missing' USING ERRCODE = '42703';
  END IF;
END $$;
