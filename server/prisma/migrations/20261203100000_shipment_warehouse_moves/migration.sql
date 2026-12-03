BEGIN;

-- 货件移仓：当前仓库仍投影在 purchase_order_parts.destination_warehouse_value；
-- 本迁移新增只追加的移仓事实表、权限、审计事件，并在货件不可变触发器上开放
-- 一个严格受限的移仓分支。移仓只允许在内地仓之间发生，且必须已有同事务事件。

-- 审计事件：货件移仓。
ALTER TYPE "audit_event_type" ADD VALUE 'PURCHASE_SHIPMENT_WAREHOUSE_MOVED';

-- CreateTable
CREATE TABLE "shipment_warehouse_moves" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "shipment_id" UUID NOT NULL,
    "sequence" INTEGER NOT NULL,
    "from_warehouse_value" VARCHAR(64) NOT NULL,
    "from_warehouse_label_snapshot" VARCHAR(128),
    "to_warehouse_value" VARCHAR(64) NOT NULL,
    "to_warehouse_label_snapshot" VARCHAR(128),
    "reason" VARCHAR(500) NOT NULL,
    "actor_user_id" UUID NOT NULL,
    "request_key" UUID NOT NULL,
    "payload_hash" BYTEA NOT NULL,
    "occurred_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "shipment_warehouse_moves_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "shipment_warehouse_moves_sequence_check" CHECK ("sequence" >= 1),
    CONSTRAINT "shipment_warehouse_moves_warehouse_check" CHECK (
      "from_warehouse_value" ~ '^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$'
      AND "to_warehouse_value" ~ '^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$'
      AND "from_warehouse_value" <> "to_warehouse_value"
    ),
    CONSTRAINT "shipment_warehouse_moves_reason_check" CHECK ("reason" ~ '[^[:space:]]')
);

-- CreateIndex
CREATE UNIQUE INDEX "shipment_warehouse_moves_shipment_sequence_key" ON "shipment_warehouse_moves"("shipment_id", "sequence");

-- CreateIndex
CREATE UNIQUE INDEX "shipment_warehouse_moves_actor_request_key" ON "shipment_warehouse_moves"("actor_user_id", "request_key");

-- CreateIndex
CREATE INDEX "shipment_warehouse_moves_shipment_occurred_idx" ON "shipment_warehouse_moves"("shipment_id", "occurred_at" DESC, "id" DESC);

-- AddForeignKey
ALTER TABLE "shipment_warehouse_moves" ADD CONSTRAINT "shipment_warehouse_moves_shipment_id_fkey" FOREIGN KEY ("shipment_id") REFERENCES "purchase_order_parts"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "shipment_warehouse_moves" ADD CONSTRAINT "shipment_warehouse_moves_actor_user_id_fkey" FOREIGN KEY ("actor_user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- 移仓事实只追加；与归属事件、寄仓位置事件同一保护模式。
CREATE FUNCTION reject_shipment_warehouse_move_mutation() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'Shipment warehouse moves are append-only'
    USING ERRCODE = '23514', CONSTRAINT = 'shipment_warehouse_moves_immutable_check';
END $$;
CREATE TRIGGER shipment_warehouse_moves_immutable_trigger
  BEFORE UPDATE OR DELETE ON shipment_warehouse_moves
  FOR EACH ROW EXECUTE FUNCTION reject_shipment_warehouse_move_mutation();

-- 同一货件的 sequence 必须连续；锁货件行串行化并发追加。
CREATE FUNCTION enforce_shipment_warehouse_move_sequence() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE expected integer;
BEGIN
  PERFORM 1 FROM purchase_order_parts WHERE id = NEW.shipment_id FOR UPDATE;
  SELECT COALESCE(MAX(sequence), 0) + 1 INTO expected
  FROM shipment_warehouse_moves WHERE shipment_id = NEW.shipment_id;
  IF NEW.sequence <> expected THEN
    RAISE EXCEPTION 'Shipment warehouse move sequence must be contiguous'
      USING ERRCODE = '23514', CONSTRAINT = 'shipment_warehouse_moves_sequence_check';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER shipment_warehouse_moves_sequence_trigger
  BEFORE INSERT ON shipment_warehouse_moves
  FOR EACH ROW EXECUTE FUNCTION enforce_shipment_warehouse_move_sequence();

-- 移仓权限：只授采运；运营与财务不扩大授权。
INSERT INTO "permissions" ("id", "code", "name", "description", "system_only")
VALUES
  ('00000000-0000-4000-8000-000000002466', 'purchase-orders:warehouse-move', '货件移仓', '将已发货或已到仓的内地货件移动到其他内地仓库', false);

INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
JOIN "permissions" AS permission
  ON permission."code" = 'purchase-orders:warehouse-move'
WHERE role."code" = 'purchasing_staff'
ON CONFLICT DO NOTHING;

INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE role."code" = 'system_admin'
  AND permission."id" = '00000000-0000-4000-8000-000000002466'
ON CONFLICT DO NOTHING;

-- 在既有不可变触发器上追加移仓分支。其余分支逐字保留。
CREATE OR REPLACE FUNCTION "reject_purchase_order_part_mutation"()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE base_mark TEXT; has_multiple_parts BOOLEAN; parent_status TEXT;
BEGIN
  -- 保留一次补码及不可变配置保护，只开放与父采购单一致的货件生命周期。
  IF TG_TABLE_NAME = 'purchase_order_parts' AND TG_OP = 'UPDATE' THEN
    -- 入仓事实只允许已发有效货件一次写入；不能借此变更发货、编号、唛头或分配。
    IF OLD.status = 'ACTIVE' AND NEW.status = 'ACTIVE' AND OLD.shipped_at IS NOT NULL
      AND OLD.warehouse_received_at IS NULL AND OLD.warehouse_received_by_id IS NULL
      AND OLD.warehouse_recorded_at IS NULL AND OLD.warehouse_remark IS NULL
      AND NEW.warehouse_received_at IS NOT NULL AND NEW.warehouse_received_by_id IS NOT NULL
      AND NEW.warehouse_recorded_at IS NOT NULL
      AND (to_jsonb(NEW) - ARRAY['warehouse_received_at', 'warehouse_received_by_id', 'warehouse_recorded_at', 'warehouse_remark'])
        = (to_jsonb(OLD) - ARRAY['warehouse_received_at', 'warehouse_received_by_id', 'warehouse_recorded_at', 'warehouse_remark'])
      AND EXISTS (SELECT 1 FROM purchase_orders WHERE id = NEW.purchase_order_id
        AND order_status = 'CONFIRMED' AND fulfillment_status IN ('PARTIALLY_SHIPPED', 'SHIPPED'))
    THEN RETURN NEW; END IF;
    -- 海快出货事实只允许一次写入：由发海快或账单关联的事务写入，之后不可改写；
    -- 除这四列外其余列必须完全不变，避免借出货事实改写发货、入仓、装柜或分配信息。
    IF OLD.status = 'ACTIVE' AND NEW.status = 'ACTIVE'
      AND OLD.sea_express_dispatched_at IS NULL AND OLD.sea_express_dispatched_by_id IS NULL
      AND OLD.sea_express_dispatched_recorded_at IS NULL AND OLD.sea_express_vendor IS NULL
      AND NEW.sea_express_dispatched_at IS NOT NULL AND NEW.sea_express_dispatched_by_id IS NOT NULL
      AND NEW.sea_express_dispatched_recorded_at IS NOT NULL AND NEW.sea_express_vendor IS NOT NULL
      AND (to_jsonb(NEW) - ARRAY['sea_express_dispatched_at', 'sea_express_dispatched_by_id', 'sea_express_dispatched_recorded_at', 'sea_express_vendor'])
        = (to_jsonb(OLD) - ARRAY['sea_express_dispatched_at', 'sea_express_dispatched_by_id', 'sea_express_dispatched_recorded_at', 'sea_express_vendor'])
    THEN RETURN NEW; END IF;
    -- 撤销海快出货事实只允许一次受控清空：仅未签收货件可退回已到仓；
    -- 其余列保持不变，避免借作废改写发货、入仓、装柜或分配信息。
    IF OLD.status = 'ACTIVE' AND NEW.status = 'ACTIVE'
      AND OLD.delivered_at IS NULL AND OLD.delivered_by_id IS NULL
      AND OLD.delivered_recorded_at IS NULL AND OLD.delivery_remark IS NULL
      AND OLD.sea_express_dispatched_at IS NOT NULL AND OLD.sea_express_dispatched_by_id IS NOT NULL
      AND OLD.sea_express_dispatched_recorded_at IS NOT NULL AND OLD.sea_express_vendor IS NOT NULL
      AND NEW.sea_express_dispatched_at IS NULL AND NEW.sea_express_dispatched_by_id IS NULL
      AND NEW.sea_express_dispatched_recorded_at IS NULL AND NEW.sea_express_vendor IS NULL
      AND (to_jsonb(NEW) - ARRAY['sea_express_dispatched_at', 'sea_express_dispatched_by_id', 'sea_express_dispatched_recorded_at', 'sea_express_vendor'])
        = (to_jsonb(OLD) - ARRAY['sea_express_dispatched_at', 'sea_express_dispatched_by_id', 'sea_express_dispatched_recorded_at', 'sea_express_vendor'])
    THEN RETURN NEW; END IF;
    -- 装柜事实只允许一次写入：由装柜明细的服务端事务在关联前写入，之后不可改写。
    IF OLD.loaded_at IS NULL AND OLD.loaded_by_id IS NULL AND OLD.loaded_recorded_at IS NULL
      AND NEW.loaded_at IS NOT NULL AND NEW.loaded_by_id IS NOT NULL AND NEW.loaded_recorded_at IS NOT NULL
      AND (to_jsonb(NEW) - ARRAY['loaded_at', 'loaded_by_id', 'loaded_recorded_at'])
        = (to_jsonb(OLD) - ARRAY['loaded_at', 'loaded_by_id', 'loaded_recorded_at'])
    THEN RETURN NEW; END IF;
    -- 撤销装柜事实只允许一次受控清空：解绑最后一条明细后货件退回已到仓。
    -- 未签收是硬条件（签收 CHECK 要求 loaded_at 非空），且必须已无任何装柜明细；
    -- 其余列保持不变，避免借撤销事实改写发货、入仓或分配信息。
    IF OLD.loaded_at IS NOT NULL AND OLD.loaded_by_id IS NOT NULL AND OLD.loaded_recorded_at IS NOT NULL
      AND OLD.delivered_at IS NULL AND OLD.delivered_by_id IS NULL
      AND OLD.delivered_recorded_at IS NULL AND OLD.delivery_remark IS NULL
      AND NEW.loaded_at IS NULL AND NEW.loaded_by_id IS NULL AND NEW.loaded_recorded_at IS NULL
      AND (to_jsonb(NEW) - ARRAY['loaded_at', 'loaded_by_id', 'loaded_recorded_at'])
        = (to_jsonb(OLD) - ARRAY['loaded_at', 'loaded_by_id', 'loaded_recorded_at'])
      AND NOT EXISTS (SELECT 1 FROM container_loading_items WHERE shipment_id = OLD.id)
    THEN RETURN NEW; END IF;
    -- 签收纠正：只在纠正记录存在、销售单已不再是 SIGNED 时，允许一次清空签收事实。
    -- 装柜事实可以仍存在；随后由服务端解绑装柜行并走既有撤销装柜路径。
    IF OLD.status = 'ACTIVE' AND NEW.status = 'ACTIVE'
      AND (OLD.delivered_at IS NOT NULL OR OLD.delivered_by_id IS NOT NULL
        OR OLD.delivered_recorded_at IS NOT NULL OR OLD.delivery_remark IS NOT NULL)
      AND NEW.delivered_at IS NULL AND NEW.delivered_by_id IS NULL
      AND NEW.delivered_recorded_at IS NULL AND NEW.delivery_remark IS NULL
      AND (to_jsonb(NEW) - ARRAY['delivered_at', 'delivered_by_id', 'delivered_recorded_at', 'delivery_remark'])
        = (to_jsonb(OLD) - ARRAY['delivered_at', 'delivered_by_id', 'delivered_recorded_at', 'delivery_remark'])
      AND EXISTS (
        SELECT 1
        FROM "purchase_chain_correction_orders" link
        JOIN "purchase_chain_corrections" correction ON correction.id = link.correction_id
        JOIN "purchase_orders" purchase ON purchase.id = link.purchase_order_id
        JOIN "sales_orders" sales ON sales.id = purchase.sales_order_id
        WHERE link.purchase_order_id = NEW.purchase_order_id
          AND correction.applied_at IS NULL
          AND sales.fulfillment_status <> 'SIGNED'
      )
    THEN RETURN NEW; END IF;
    -- 误建采购链纠正：只允许在纠正记录存在时一次性清空发货与到仓事实。
    -- 装柜事实必须已经通过解绑清空，签收事实必须不存在；其余列保持不变。
    IF OLD.status = 'ACTIVE' AND NEW.status = 'ACTIVE'
      AND OLD.loaded_at IS NULL AND OLD.loaded_by_id IS NULL AND OLD.loaded_recorded_at IS NULL
      AND OLD.delivered_at IS NULL AND OLD.delivered_by_id IS NULL
      AND OLD.delivered_recorded_at IS NULL AND OLD.delivery_remark IS NULL
      AND NEW.loaded_at IS NULL AND NEW.loaded_by_id IS NULL AND NEW.loaded_recorded_at IS NULL
      AND NEW.delivered_at IS NULL AND NEW.delivered_by_id IS NULL
      AND NEW.delivered_recorded_at IS NULL AND NEW.delivery_remark IS NULL
      AND (OLD.shipped_at IS NOT NULL OR OLD.shipped_by_id IS NOT NULL
        OR OLD.shipment_recorded_at IS NOT NULL OR OLD.shipment_remark IS NOT NULL
        OR OLD.tracking_no IS NOT NULL OR OLD.destination_warehouse_value IS NOT NULL
        OR OLD.warehouse_received_at IS NOT NULL OR OLD.warehouse_received_by_id IS NOT NULL
        OR OLD.warehouse_recorded_at IS NOT NULL OR OLD.warehouse_remark IS NOT NULL)
      AND NEW.shipped_at IS NULL AND NEW.shipped_by_id IS NULL
      AND NEW.shipment_recorded_at IS NULL AND NEW.shipment_remark IS NULL
      AND NEW.tracking_no IS NULL AND NEW.destination_warehouse_value IS NULL
      AND NEW.warehouse_received_at IS NULL AND NEW.warehouse_received_by_id IS NULL
      AND NEW.warehouse_recorded_at IS NULL AND NEW.warehouse_remark IS NULL
      AND (to_jsonb(NEW) - ARRAY['shipped_at', 'shipped_by_id', 'shipment_recorded_at', 'shipment_remark', 'tracking_no', 'destination_warehouse_value', 'warehouse_received_at', 'warehouse_received_by_id', 'warehouse_recorded_at', 'warehouse_remark'])
        = (to_jsonb(OLD) - ARRAY['shipped_at', 'shipped_by_id', 'shipment_recorded_at', 'shipment_remark', 'tracking_no', 'destination_warehouse_value', 'warehouse_received_at', 'warehouse_received_by_id', 'warehouse_recorded_at', 'warehouse_remark'])
      AND EXISTS (
        SELECT 1
        FROM "purchase_chain_correction_orders" link
        JOIN "purchase_chain_corrections" correction ON correction.id = link.correction_id
        WHERE link.purchase_order_id = NEW.purchase_order_id
          AND correction.applied_at IS NULL
      )
    THEN RETURN NEW; END IF;
    -- 客户签收事实只允许一次写入；签收后不可改写、不可清空。
    IF OLD.status = 'ACTIVE' AND NEW.status = 'ACTIVE'
      AND OLD.delivered_at IS NULL AND OLD.delivered_by_id IS NULL
      AND OLD.delivered_recorded_at IS NULL AND OLD.delivery_remark IS NULL
      AND NEW.delivered_at IS NOT NULL AND NEW.delivered_by_id IS NOT NULL
      AND NEW.delivered_recorded_at IS NOT NULL
      AND (to_jsonb(NEW) - ARRAY['delivered_at', 'delivered_by_id', 'delivered_recorded_at', 'delivery_remark'])
        = (to_jsonb(OLD) - ARRAY['delivered_at', 'delivered_by_id', 'delivered_recorded_at', 'delivery_remark'])
    THEN RETURN NEW; END IF;
    -- 补号只允许双空字段一次合法赋值；状态、唛头、分配身份、创建和发货事实必须完全不变。
    IF OLD.shipment_no IS NULL AND OLD.numbering_issuance_id IS NULL
      AND NEW.shipment_no IS NOT NULL AND NEW.numbering_issuance_id IS NOT NULL
      AND (to_jsonb(NEW) - ARRAY['shipment_no', 'numbering_issuance_id'])
        = (to_jsonb(OLD) - ARRAY['shipment_no', 'numbering_issuance_id'])
      AND purchase_shipment_number_matches(NEW.id, NEW.purchase_order_id, NEW.key, NEW.shipment_no, NEW.numbering_issuance_id)
    THEN RETURN NEW; END IF;
    -- 目的地仓库与物流单号随发货事实一次冻结；新发货必须记录仓库，重放、入仓与补号均不能改写。
    IF OLD.status = 'ACTIVE' AND NEW.status = 'ACTIVE'
      AND OLD.shipped_at IS NULL AND NEW.shipped_at IS NOT NULL
      AND NEW.destination_warehouse_value IS NOT NULL
      AND NEW.shipped_by_id IS NOT NULL AND NEW.shipment_recorded_at IS NOT NULL
      AND (to_jsonb(NEW) - ARRAY['shipped_at', 'shipped_by_id', 'shipment_recorded_at', 'shipment_remark', 'tracking_no', 'destination_warehouse_value'])
        = (to_jsonb(OLD) - ARRAY['shipped_at', 'shipped_by_id', 'shipment_recorded_at', 'shipment_remark', 'tracking_no', 'destination_warehouse_value'])
      AND EXISTS (SELECT 1 FROM purchase_orders WHERE id = NEW.purchase_order_id
        AND order_status::text IN ('CONFIRMED', 'COMPLETED')
        AND fulfillment_status::text IN ('PREPARING', 'PARTIALLY_SHIPPED', 'SHIPPED', 'SIGNED'))
    THEN RETURN NEW; END IF;
    IF OLD.shipped_at IS NULL AND (to_jsonb(NEW) - 'status') = (to_jsonb(OLD) - 'status') THEN
      SELECT order_status::text INTO parent_status FROM "purchase_orders" WHERE id = NEW.purchase_order_id;
      IF FOUND AND (
        -- NULL 仅存在于本事务内的历史回填阶段；迁移完成后列的非空约束封闭此入口。
        (OLD.status IS NULL AND NEW.status::text = CASE parent_status
          WHEN 'PENDING_REVIEW' THEN 'PENDING_REVIEW'
          WHEN 'CANCELLED' THEN 'CANCELLED'
          ELSE 'ACTIVE' END)
        OR (OLD.status = 'PENDING_REVIEW' AND NEW.status = 'ACTIVE' AND parent_status = 'CONFIRMED')
        OR (OLD.status IN ('PENDING_REVIEW', 'ACTIVE') AND NEW.status = 'CANCELLED' AND parent_status = 'CANCELLED')
      ) THEN RETURN NEW; END IF;
    END IF;
    IF OLD.shipping_mark_text IS NULL AND NEW.shipping_mark_text IS NOT NULL
      AND (to_jsonb(NEW) - 'shipping_mark_text') = (to_jsonb(OLD) - 'shipping_mark_text') THEN
      SELECT orders.shipping_mark_text,
        EXISTS (SELECT 1 FROM "purchase_order_parts" part
          WHERE part.purchase_order_id = orders.id AND part.part_number = 2)
        INTO base_mark, has_multiple_parts
        FROM "purchase_orders" orders
        WHERE orders.id = NEW.purchase_order_id AND orders.part_configuration_sealed
          AND orders.create_request_fingerprint_version IN ('purchase-order.create.v5', 'purchase-order.create.v6', 'purchase-order.create.v7')
          AND orders.order_status = 'PENDING_REVIEW' AND orders.fulfillment_status = 'ORDERED';
      IF FOUND AND base_mark IS NOT NULL AND NEW.shipping_mark_text = (CASE WHEN has_multiple_parts
        THEN base_mark || '/货件-' || lpad(NEW.part_number::text, greatest(2, length(NEW.part_number::text)), '0')
        ELSE base_mark END) THEN
        RETURN NEW;
      END IF;
    END IF;
    -- 移仓事实：只允许把已发货或已到仓的货件改到另一内地仓库。
    -- 必须已有同事务最新移仓事件，且装柜、海快、签收、寄仓、合并组均不存在。
    IF OLD.status = 'ACTIVE' AND NEW.status = 'ACTIVE'
      AND OLD.shipped_at IS NOT NULL
      AND OLD.destination_warehouse_value IS NOT NULL
      AND NEW.destination_warehouse_value IS NOT NULL
      AND NEW.destination_warehouse_value <> OLD.destination_warehouse_value
      AND (to_jsonb(NEW) - 'destination_warehouse_value')
        = (to_jsonb(OLD) - 'destination_warehouse_value')
      AND OLD.loaded_at IS NULL AND OLD.loaded_by_id IS NULL AND OLD.loaded_recorded_at IS NULL
      AND OLD.sea_express_dispatched_at IS NULL AND OLD.sea_express_dispatched_by_id IS NULL
      AND OLD.sea_express_dispatched_recorded_at IS NULL AND OLD.sea_express_vendor IS NULL
      AND OLD.delivered_at IS NULL AND OLD.delivered_by_id IS NULL
      AND OLD.delivered_recorded_at IS NULL AND OLD.delivery_remark IS NULL
      AND EXISTS (SELECT 1 FROM purchase_orders WHERE id = NEW.purchase_order_id
        AND order_status::text IN ('CONFIRMED', 'COMPLETED'))
      AND NOT EXISTS (SELECT 1 FROM container_loading_items WHERE shipment_id = OLD.id)
      AND NOT EXISTS (
        SELECT 1
        FROM shipment_load_group_members member
        JOIN shipment_load_groups grp ON grp.id = member.group_id
        WHERE member.shipment_id = OLD.id AND member.active AND grp.status = 'ACTIVE'
      )
      AND NOT EXISTS (
        SELECT 1
        FROM shipment_storage_records record
        WHERE record.shipment_id = OLD.id
          AND record.status IN ('IN_STORAGE', 'RESERVED', 'CLAIMED')
      )
      AND EXISTS (
        SELECT 1
        FROM shipment_warehouse_moves move
        WHERE move.shipment_id = OLD.id
          AND move.sequence = (SELECT max(sequence) FROM shipment_warehouse_moves WHERE shipment_id = OLD.id)
          AND move.from_warehouse_value = OLD.destination_warehouse_value
          AND move.to_warehouse_value = NEW.destination_warehouse_value
      )
    THEN RETURN NEW; END IF;
  END IF;
  RAISE EXCEPTION 'Purchase part configuration is immutable'
    USING ERRCODE = '23514', CONSTRAINT = 'purchase_order_parts_immutable_check';
END;
$$;

-- 结构自校验：移仓表、触发器、函数分支、权限、角色授权与审计枚举必须同时存在。
DO $$
DECLARE actual_count INTEGER; granted_count INTEGER;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = current_schema() AND table_name = 'shipment_warehouse_moves'
  ) THEN
    RAISE EXCEPTION 'Shipment warehouse move table is missing'
      USING ERRCODE = '23514', CONSTRAINT = 'shipment_warehouse_moves_schema_check';
  END IF;

  IF (SELECT count(*)
      FROM pg_trigger trigger_row
      JOIN pg_class table_row ON table_row.oid = trigger_row.tgrelid
      JOIN pg_namespace namespace_row ON namespace_row.oid = table_row.relnamespace
      WHERE namespace_row.nspname = current_schema()
        AND trigger_row.tgname IN ('shipment_warehouse_moves_immutable_trigger', 'shipment_warehouse_moves_sequence_trigger')
        AND NOT trigger_row.tgisinternal) <> 2 THEN
    RAISE EXCEPTION 'Shipment warehouse move triggers are missing'
      USING ERRCODE = '23514', CONSTRAINT = 'shipment_warehouse_moves_trigger_check';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = current_schema() AND p.proname = 'reject_purchase_order_part_mutation'
      AND pg_get_functiondef(p.oid) LIKE '%shipment_warehouse_moves%'
      AND pg_get_functiondef(p.oid) LIKE '%sea_express_dispatched_at%'
      AND pg_get_functiondef(p.oid) LIKE '%delivered_recorded_at%'
      AND pg_get_functiondef(p.oid) LIKE '%fulfillment_status <> ''SIGNED''%'
  ) THEN
    RAISE EXCEPTION 'Purchase part warehouse move guard is missing'
      USING ERRCODE = '23514', CONSTRAINT = 'purchase_order_parts_immutable_check';
  END IF;

  SELECT count(*)::integer INTO actual_count
  FROM "permissions"
  WHERE "code" = 'purchase-orders:warehouse-move';
  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'Shipment warehouse move permission is missing'
      USING ERRCODE = '23514', CONSTRAINT = 'purchase_orders_warehouse_move_permission_check';
  END IF;

  -- 业务角色由 seed 创建；空库迁移只校验已存在角色的授权，缺角色时跳过。
  IF EXISTS (SELECT 1 FROM "roles" WHERE "code" = 'purchasing_staff') THEN
    SELECT count(*)::integer INTO granted_count
    FROM "role_permissions" AS grant_row
    JOIN "roles" AS role ON role."id" = grant_row."role_id"
    JOIN "permissions" AS permission ON permission."id" = grant_row."permission_id"
    WHERE role."code" = 'purchasing_staff'
      AND permission."code" = 'purchase-orders:warehouse-move';
    IF granted_count <> 1 THEN
      RAISE EXCEPTION 'Shipment warehouse move purchasing grant is missing'
        USING ERRCODE = '23514', CONSTRAINT = 'purchase_orders_warehouse_move_role_check';
    END IF;
  END IF;

  IF EXISTS (SELECT 1 FROM "roles" WHERE "code" = 'operations_staff') THEN
    SELECT count(*)::integer INTO granted_count
    FROM "role_permissions" AS grant_row
    JOIN "roles" AS role ON role."id" = grant_row."role_id"
    JOIN "permissions" AS permission ON permission."id" = grant_row."permission_id"
    WHERE role."code" = 'operations_staff'
      AND permission."code" = 'purchase-orders:warehouse-move';
    IF granted_count <> 0 THEN
      RAISE EXCEPTION 'Shipment warehouse move must not grant operations'
        USING ERRCODE = '23514', CONSTRAINT = 'purchase_orders_warehouse_move_role_check';
    END IF;
  END IF;

  IF EXISTS (SELECT 1 FROM "roles" WHERE "code" = 'system_admin') THEN
    SELECT count(*)::integer INTO granted_count
    FROM "role_permissions" AS grant_row
    JOIN "roles" AS role ON role."id" = grant_row."role_id"
    JOIN "permissions" AS permission ON permission."id" = grant_row."permission_id"
    WHERE role."code" = 'system_admin'
      AND permission."code" = 'purchase-orders:warehouse-move';
    IF granted_count <> 1 THEN
      RAISE EXCEPTION 'Shipment warehouse move system admin grant is missing'
        USING ERRCODE = '23514', CONSTRAINT = 'purchase_orders_warehouse_move_role_check';
    END IF;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_enum e JOIN pg_type t ON t.oid = e.enumtypid
    WHERE t.typnamespace = current_schema()::regnamespace
      AND t.typname = 'audit_event_type'
      AND e.enumlabel = 'PURCHASE_SHIPMENT_WAREHOUSE_MOVED'
  ) THEN
    RAISE EXCEPTION 'Shipment warehouse move audit event is missing'
      USING ERRCODE = '23514', CONSTRAINT = 'shipment_warehouse_moves_audit_check';
  END IF;
END $$;

COMMIT;
