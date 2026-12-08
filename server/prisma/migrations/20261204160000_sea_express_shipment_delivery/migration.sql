BEGIN;

-- 签收事实的载运前提要与货件实际生命周期一致：装柜货件看 loaded_at，
-- 海快货件只有 sea_express_dispatched_at（发海快要求 loaded_at 为空）。
-- 旧约束硬编码 loaded_at 非空，发海快后签收必然以 23514 回滚；
-- 本次只放宽载运前提与时序起点，四列一致性、ACTIVE 与记录时钟校验保持原样。
ALTER TABLE purchase_order_parts
  DROP CONSTRAINT purchase_order_parts_delivered_facts_check;

ALTER TABLE purchase_order_parts
  ADD CONSTRAINT purchase_order_parts_delivered_facts_check CHECK (
    (delivered_at IS NULL AND delivered_by_id IS NULL
      AND delivered_recorded_at IS NULL AND delivery_remark IS NULL)
    OR (delivered_at IS NOT NULL AND delivered_by_id IS NOT NULL
      AND delivered_recorded_at IS NOT NULL
      AND status = 'ACTIVE'
      AND (loaded_at IS NOT NULL OR sea_express_dispatched_at IS NOT NULL)
      AND delivered_at >= GREATEST(loaded_at, sea_express_dispatched_at)
      AND delivered_at <= delivered_recorded_at)
  );

-- 结构自校验：约束必须保留签收四列一致性与海快载运分支，防止口径回退。
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint AS constraint_row
    JOIN pg_class AS table_row ON table_row.oid = constraint_row.conrelid
    JOIN pg_namespace AS namespace_row ON namespace_row.oid = table_row.relnamespace
    WHERE namespace_row.nspname = current_schema()
      AND table_row.relname = 'purchase_order_parts'
      AND constraint_row.conname = 'purchase_order_parts_delivered_facts_check'
      AND constraint_row.contype = 'c'
      AND pg_get_constraintdef(constraint_row.oid) LIKE '%sea_express_dispatched_at%'
      AND pg_get_constraintdef(constraint_row.oid) LIKE '%GREATEST%'
      AND pg_get_constraintdef(constraint_row.oid) LIKE '%delivered_recorded_at%'
  ) THEN
    RAISE EXCEPTION 'Shipment delivery check must accept sea express dispatch fact'
      USING ERRCODE = '23514';
  END IF;
END $$;

COMMIT;
