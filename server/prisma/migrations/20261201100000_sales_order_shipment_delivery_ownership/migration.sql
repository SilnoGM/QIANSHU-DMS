BEGIN;

-- 销售订单签收一致性的货件口径与业务层统一：有效货件以当前归属投影
-- （shipment_ownership_current）为准，而不是采购单创建时的销售订单归属。
-- 货件在订单间转移或释放后，采购单归属不变；旧实现按采购单归属校验，
-- 会让转移后的两张订单互相要求「对方名下的货件已签收」，签收必然回滚。
CREATE OR REPLACE FUNCTION "enforce_sales_order_shipment_delivery"() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  target_sales_order_id UUID;
  target_fulfillment TEXT;
  blocking_shipment TEXT;
BEGIN
  IF TG_TABLE_NAME = 'sales_orders' THEN
    target_sales_order_id := NEW.id;
  ELSE
    -- 货件行变化时按该货件当前归属定位销售订单；释放到池中的货件不再参与原订单签收。
    SELECT ownership.owner_sales_order_id INTO target_sales_order_id
    FROM shipment_ownership_current AS ownership
    WHERE ownership.shipment_id = NEW.id
      AND ownership.owner_type = 'SALES_ORDER'
      AND ownership.state = 'ACTIVE';
    -- 归属投影缺失属于历史/损坏数据；回退到采购单归属，避免约束被静默放松。
    IF target_sales_order_id IS NULL
      AND NOT EXISTS (
        SELECT 1 FROM shipment_ownership_current AS ownership
        WHERE ownership.shipment_id = NEW.id
      )
    THEN
      SELECT orders.sales_order_id INTO target_sales_order_id
      FROM purchase_orders AS orders
      WHERE orders.id = NEW.purchase_order_id;
    END IF;
  END IF;
  IF target_sales_order_id IS NULL THEN RETURN NULL; END IF;

  SELECT orders.fulfillment_status::text INTO target_fulfillment
  FROM sales_orders AS orders WHERE orders.id = target_sales_order_id;
  IF NOT FOUND OR target_fulfillment <> 'SIGNED' THEN RETURN NULL; END IF;

  SELECT COALESCE(part.shipment_no, '货件-' || part.part_number::text) INTO blocking_shipment
  FROM purchase_order_parts AS part
  LEFT JOIN shipment_ownership_current AS ownership ON ownership.shipment_id = part.id
  WHERE part.status <> 'CANCELLED'
    AND part.delivered_at IS NULL
    AND (
      (
        ownership.shipment_id IS NOT NULL
        AND ownership.owner_type = 'SALES_ORDER'
        AND ownership.owner_sales_order_id = target_sales_order_id
        AND ownership.state = 'ACTIVE'
      )
      OR (
        ownership.shipment_id IS NULL
        AND EXISTS (
          SELECT 1 FROM purchase_orders AS orders
          WHERE orders.id = part.purchase_order_id
            AND orders.sales_order_id = target_sales_order_id
            AND orders.purchase_type = 'SALES_LINKED'
            AND orders.order_status <> 'CANCELLED'
        )
      )
    )
  LIMIT 1;
  IF FOUND THEN
    RAISE EXCEPTION 'Sales order signed but shipment % is not delivered', blocking_shipment
      USING ERRCODE = '23514', CONSTRAINT = 'sales_orders_shipment_delivery_check';
  END IF;
  RETURN NULL;
END $$;

-- 结构自校验：函数必须读取归属投影；完全缺失归属行时才允许回退到采购单归属。
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE proname = 'enforce_sales_order_shipment_delivery'
      AND pg_get_functiondef(oid) LIKE '%shipment_ownership_current%'
  ) THEN
    RAISE EXCEPTION 'Shipment delivery trigger must use ownership projection'
      USING ERRCODE = '23514';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_proc
    WHERE proname = 'enforce_sales_order_shipment_delivery'
      AND pg_get_functiondef(oid) LIKE '%WHERE orders.sales_order_id = target_sales_order_id%'
  ) THEN
    RAISE EXCEPTION 'Shipment delivery trigger still matches purchase order ownership directly'
      USING ERRCODE = '23514';
  END IF;
END $$;

COMMIT;
