BEGIN;

-- 海快出货事实与柜次装柜事实同属货件生命周期，但走独立的四个列。
-- 原白名单未包含 sea_express_*，发海快/作废清空会被不可变触发器拒绝（23514）。
-- 本迁移只在既有函数上追加两个分支，其余保护逻辑保持原样：
-- 1. 出货事实只允许一次写入（四列旧空→新非空，其余列不变）；
-- 2. 撤销事实只允许未签收时一次清空（四列旧非空→新空，其余列不变）。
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
  END IF;
  RAISE EXCEPTION 'Purchase part configuration is immutable'
    USING ERRCODE = '23514', CONSTRAINT = 'purchase_order_parts_immutable_check';
END;
$$;

-- 结构自校验：海快写入/撤销分支与既有签收纠正保护必须同时存在。
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = current_schema() AND p.proname = 'reject_purchase_order_part_mutation'
      AND pg_get_functiondef(p.oid) LIKE '%sea_express_dispatched_at%'
      AND pg_get_functiondef(p.oid) LIKE '%sea_express_dispatched_by_id%'
      AND pg_get_functiondef(p.oid) LIKE '%sea_express_dispatched_recorded_at%'
      AND pg_get_functiondef(p.oid) LIKE '%sea_express_vendor%'
      AND pg_get_functiondef(p.oid) LIKE '%delivered_recorded_at%'
      AND pg_get_functiondef(p.oid) LIKE '%fulfillment_status <> ''SIGNED''%'
  ) THEN
    RAISE EXCEPTION 'Purchase part sea express guard is missing'
      USING ERRCODE = '23514';
  END IF;
END $$;

COMMIT;
