BEGIN;

-- 打木架提报的归属口径与业务层 submit() 统一：货件调货、对换或释放后按当前
-- 归属投影（shipment_ownership_current）校验，而不是采购单创建时的销售订单。
-- 旧实现会拒绝调货货件的提报（23514），运营侧只能看到 500。
-- 只有完全缺失归属投影的历史/损坏数据才回退采购单归属，避免约束被静默放松。
CREATE OR REPLACE FUNCTION public."enforce_packaging_cost_identity"() RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Packaging cost evidence is immutable' USING ERRCODE = '23514', CONSTRAINT = 'packaging_cost_requests_immutable_check';
  END IF;
  IF TG_OP = 'INSERT' THEN
    IF NEW.status <> 'PENDING_PAYMENT' OR NEW.version <> 1 OR NEW.paid_at IS NOT NULL OR NEW.paid_by_user_id IS NOT NULL THEN
      RAISE EXCEPTION 'Packaging cost must begin pending payment' USING ERRCODE = '23514', CONSTRAINT = 'packaging_cost_requests_state_check';
    END IF;
    IF EXISTS (
      SELECT 1 FROM shipment_ownership_current AS ownership
      WHERE ownership.shipment_id = NEW.shipment_id
    ) THEN
      IF NOT EXISTS (
        SELECT 1
        FROM purchase_order_parts AS part
        JOIN purchase_orders AS purchase ON purchase.id = part.purchase_order_id
        JOIN shipment_ownership_current AS ownership
          ON ownership.shipment_id = part.id
         AND ownership.owner_type = 'SALES_ORDER'
         AND ownership.state = 'ACTIVE'
        JOIN sales_orders AS sale ON sale.id = ownership.owner_sales_order_id
        WHERE part.id = NEW.shipment_id
          AND part.status = 'ACTIVE'
          AND part.shipped_at IS NOT NULL
          AND part.warehouse_received_at IS NOT NULL
          AND purchase.order_status IN ('CONFIRMED', 'COMPLETED')
          AND part.shipment_no = NEW.shipment_no
          AND part.shipping_mark_text = NEW.shipping_mark_text
          AND purchase.id = NEW.purchase_order_id
          AND purchase.order_no = NEW.purchase_order_no
          AND sale.id = NEW.sales_order_id
          AND sale.order_no = NEW.sales_order_no
          AND sale.issuer_user_id = NEW.owner_user_id
      ) THEN
        RAISE EXCEPTION 'Packaging cost requires an arrived shipment and its current sales identity' USING ERRCODE = '23514', CONSTRAINT = 'packaging_cost_requests_source_check';
      END IF;
    ELSE
      IF NOT EXISTS (
        SELECT 1
        FROM purchase_order_parts AS part
        JOIN purchase_orders AS purchase ON purchase.id = part.purchase_order_id
        JOIN sales_orders AS sale ON sale.id = purchase.sales_order_id
        WHERE part.id = NEW.shipment_id
          AND part.status = 'ACTIVE'
          AND part.shipped_at IS NOT NULL
          AND part.warehouse_received_at IS NOT NULL
          AND purchase.order_status IN ('CONFIRMED', 'COMPLETED')
          AND part.shipment_no = NEW.shipment_no
          AND part.shipping_mark_text = NEW.shipping_mark_text
          AND purchase.id = NEW.purchase_order_id
          AND purchase.order_no = NEW.purchase_order_no
          AND sale.id = NEW.sales_order_id
          AND sale.order_no = NEW.sales_order_no
          AND sale.issuer_user_id = NEW.owner_user_id
      ) THEN
        RAISE EXCEPTION 'Packaging cost requires an arrived shipment and its sales identity' USING ERRCODE = '23514', CONSTRAINT = 'packaging_cost_requests_source_check';
      END IF;
    END IF;
  ELSIF OLD.status = 'PENDING_PAYMENT' AND NEW.status = 'PENDING_PAYMENT' THEN
    -- 待付款只允许改金额并递增一次版本；来源、凭证、归属人及提交幂等指纹仍全部锁定。
    IF NEW.version <> OLD.version + 1 OR NEW.amount IS NOT DISTINCT FROM OLD.amount
      OR (to_jsonb(NEW) - ARRAY['amount','version','updated_at']) IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['amount','version','updated_at']) THEN
      RAISE EXCEPTION 'Only pending packaging amount may be corrected' USING ERRCODE = '23514', CONSTRAINT = 'packaging_cost_requests_immutable_check';
    END IF;
    RETURN NEW;
  ELSIF OLD.status <> 'PENDING_PAYMENT' OR NEW.status <> 'PAID' OR NEW.version <> OLD.version + 1
    OR (to_jsonb(NEW) - ARRAY['status','paid_by_user_id','paid_at','version','updated_at','recipient_snapshot','recipient_qr_media_asset_id','payment_voucher_media_asset_id','payment_remark','payment_fingerprint_hash']) IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['status','paid_by_user_id','paid_at','version','updated_at','recipient_snapshot','recipient_qr_media_asset_id','payment_voucher_media_asset_id','payment_remark','payment_fingerprint_hash']) THEN
    RAISE EXCEPTION 'Packaging cost evidence is immutable' USING ERRCODE = '23514', CONSTRAINT = 'packaging_cost_requests_immutable_check';
  END IF;
  IF TG_OP = 'UPDATE' AND (NEW.recipient_snapshot IS NULL OR NEW.recipient_qr_media_asset_id IS NULL OR NEW.payment_voucher_media_asset_id IS NULL OR NEW.payment_fingerprint_hash IS NULL) THEN
    RAISE EXCEPTION 'Packaging payment requires recipient and voucher evidence' USING ERRCODE = '23514', CONSTRAINT = 'packaging_cost_payment_required_check';
  END IF;
  RETURN NEW;
END $$;

-- 结构自校验：函数必须读取当前归属投影，防止以后又改回采购单归属。
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE proname = 'enforce_packaging_cost_identity'
      AND pg_get_functiondef(oid) LIKE '%shipment_ownership_current%'
      AND pg_get_functiondef(oid) LIKE '%owner_type = ''SALES_ORDER''%'
  ) THEN
    RAISE EXCEPTION 'Packaging cost trigger must use the current ownership projection' USING ERRCODE = '23514';
  END IF;
END $$;

COMMIT;
