BEGIN;

-- 开票申请关联销售单：一个申请单最多关联一个订单，一个订单可被多张发票关联。
-- 关联字段可在原状态单独更新（取消态除外），且销售单出单人必须等于申请单提交人；
-- 不改变金额口径，也不建立任何金额比较约束。
ALTER TABLE "invoice_requests"
  ADD COLUMN "sales_order_id" UUID;

ALTER TABLE "invoice_requests"
  ADD CONSTRAINT "invoice_requests_sales_order_id_fkey"
  FOREIGN KEY ("sales_order_id") REFERENCES "sales_orders"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

CREATE INDEX "invoice_requests_sales_order_status_idx"
  ON "invoice_requests"("sales_order_id", "status");

-- 新增关联变更审计事件；本迁移只扩枚举，不写入审计数据。
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'INVOICE_REQUEST_SALES_ORDER_UPDATED';

-- 生命周期触发器：新增「仅关联字段变化」的同状态更新豁免（CANCELLED 除外），
-- 并在写入或变更关联时校验销售单出单人 = 申请单提交人。
CREATE OR REPLACE FUNCTION enforce_invoice_request_lifecycle() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  allowed_columns TEXT[];
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Invoice request is immutable evidence' USING ERRCODE = '23514', CONSTRAINT = 'invoice_requests_no_delete_check';
  END IF;
  IF TG_OP = 'INSERT' THEN
    IF NEW.status <> 'PENDING_REVIEW' THEN
      RAISE EXCEPTION 'Invoice request must begin PENDING_REVIEW' USING ERRCODE = '23514', CONSTRAINT = 'invoice_requests_initial_status_check';
    END IF;
    IF NEW.sales_order_id IS NOT NULL AND NOT EXISTS (
      SELECT 1 FROM sales_orders sales_order
      WHERE sales_order.id = NEW.sales_order_id
        AND sales_order.issuer_user_id = NEW.created_by_id
    ) THEN
      RAISE EXCEPTION 'Invoice request can only link a sales order issued by its creator' USING ERRCODE = '23514', CONSTRAINT = 'invoice_requests_sales_order_owner_check';
    END IF;
    RETURN NEW;
  END IF;

  -- 同状态更新只允许改关联销售单及其版本/更新时间；终态单中的 SETTLED 允许补关联，CANCELLED 一律拒绝。
  IF OLD.status = NEW.status THEN
    IF (to_jsonb(NEW) - ARRAY['sales_order_id', 'version', 'updated_at'])
       IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['sales_order_id', 'version', 'updated_at']) THEN
      IF OLD.status IN ('SETTLED', 'CANCELLED') THEN
        RAISE EXCEPTION 'Invoice request is immutable after terminal status' USING ERRCODE = '23514', CONSTRAINT = 'invoice_requests_terminal_immutable_check';
      END IF;
      RAISE EXCEPTION 'Invoice request status transition is not allowed' USING ERRCODE = '23514', CONSTRAINT = 'invoice_requests_transition_check';
    END IF;
    IF OLD.status = 'CANCELLED' THEN
      RAISE EXCEPTION 'Invoice request is immutable after terminal status' USING ERRCODE = '23514', CONSTRAINT = 'invoice_requests_terminal_immutable_check';
    END IF;
    IF NEW.sales_order_id IS DISTINCT FROM OLD.sales_order_id AND NEW.sales_order_id IS NOT NULL AND NOT EXISTS (
      SELECT 1 FROM sales_orders sales_order
      WHERE sales_order.id = NEW.sales_order_id
        AND sales_order.issuer_user_id = NEW.created_by_id
    ) THEN
      RAISE EXCEPTION 'Invoice request can only link a sales order issued by its creator' USING ERRCODE = '23514', CONSTRAINT = 'invoice_requests_sales_order_owner_check';
    END IF;
    RETURN NEW;
  END IF;

  IF OLD.status IN ('SETTLED', 'CANCELLED') THEN
    RAISE EXCEPTION 'Invoice request is immutable after terminal status' USING ERRCODE = '23514', CONSTRAINT = 'invoice_requests_terminal_immutable_check';
  END IF;

  IF NEW.sales_order_id IS DISTINCT FROM OLD.sales_order_id AND NEW.sales_order_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM sales_orders sales_order
    WHERE sales_order.id = NEW.sales_order_id
      AND sales_order.issuer_user_id = NEW.created_by_id
  ) THEN
    RAISE EXCEPTION 'Invoice request can only link a sales order issued by its creator' USING ERRCODE = '23514', CONSTRAINT = 'invoice_requests_sales_order_owner_check';
  END IF;

  allowed_columns := CASE
    WHEN OLD.status = 'PENDING_REVIEW' AND NEW.status = 'RETURNED'
      THEN ARRAY['status', 'version', 'updated_at', 'returned_at', 'returned_by_user_id']
    WHEN OLD.status = 'PENDING_REVIEW' AND NEW.status = 'NOTIFIED'
      THEN ARRAY['status', 'version', 'updated_at', 'notified_at', 'notified_by_user_id']
    WHEN OLD.status = 'PENDING_REVIEW' AND NEW.status = 'CANCELLED'
      THEN ARRAY['status', 'version', 'updated_at', 'cancelled_at', 'cancelled_by_user_id', 'cancel_reason']
    -- 退回重填：唯一允许修改业务字段的流转
    WHEN OLD.status = 'RETURNED' AND NEW.status = 'PENDING_REVIEW'
      THEN ARRAY[
        'status', 'version', 'updated_at', 'last_submitted_at',
        'buyer_name', 'buyer_tax_id', 'sales_amount', 'tax_amount', 'total_amount',
        'invoice_remark', 'internal_remark', 'recipient_name', 'recipient_phone', 'recipient_address',
        'sales_order_id'
      ]
    WHEN OLD.status = 'RETURNED' AND NEW.status = 'CANCELLED'
      THEN ARRAY['status', 'version', 'updated_at', 'cancelled_at', 'cancelled_by_user_id', 'cancel_reason']
    WHEN OLD.status = 'NOTIFIED' AND NEW.status = 'ISSUED'
      THEN ARRAY['status', 'version', 'updated_at', 'document_media_asset_id', 'document_uploaded_at', 'document_uploaded_by_user_id']
    WHEN OLD.status = 'NOTIFIED' AND NEW.status = 'CANCELLED'
      THEN ARRAY['status', 'version', 'updated_at', 'cancelled_at', 'cancelled_by_user_id', 'cancel_reason']
    WHEN OLD.status = 'ISSUED' AND NEW.status = 'SETTLED'
      THEN ARRAY[
        'status', 'version', 'updated_at', 'settled_at', 'settled_by_user_id', 'settle_amount_cny',
        'exchange_rate_id', 'exchange_rate_version_snapshot', 'foreign_units_per_cny_snapshot',
        'rate_captured_at', 'fund_posting_batch_id'
      ]
    WHEN OLD.status = 'ISSUED' AND NEW.status = 'CANCELLED'
      THEN ARRAY['status', 'version', 'updated_at', 'cancelled_at', 'cancelled_by_user_id', 'cancel_reason']
    ELSE NULL
  END;

  IF allowed_columns IS NULL THEN
    RAISE EXCEPTION 'Invoice request status transition is not allowed' USING ERRCODE = '23514', CONSTRAINT = 'invoice_requests_transition_check';
  END IF;

  IF (to_jsonb(NEW) - allowed_columns) IS DISTINCT FROM (to_jsonb(OLD) - allowed_columns) THEN
    RAISE EXCEPTION 'Invoice request columns are not editable in this transition' USING ERRCODE = '23514', CONSTRAINT = 'invoice_requests_immutable_columns_check';
  END IF;

  RETURN NEW;
END $$;

-- MigrationSelfCheck
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'invoice_requests'
      AND column_name = 'sales_order_id'
  ) THEN
    RAISE EXCEPTION 'invoice request sales order link migration invariant mismatch: column missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'invoice_requests_sales_order_id_fkey'
      AND conrelid = 'invoice_requests'::regclass
  ) THEN
    RAISE EXCEPTION 'invoice request sales order link migration invariant mismatch: foreign key missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = current_schema()
      AND tablename = 'invoice_requests'
      AND indexname = 'invoice_requests_sales_order_status_idx'
  ) THEN
    RAISE EXCEPTION 'invoice request sales order link migration invariant mismatch: index missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE proname = 'enforce_invoice_request_lifecycle'
      AND pronamespace = current_schema()::regnamespace
      AND prosrc LIKE '%invoice_requests_sales_order_owner_check%'
  ) THEN
    RAISE EXCEPTION 'invoice request sales order link migration invariant mismatch: lifecycle trigger not updated';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_enum
    JOIN pg_type ON pg_type.oid = pg_enum.enumtypid
    WHERE pg_type.typname = 'audit_event_type'
      AND pg_type.typnamespace = current_schema()::regnamespace
      AND pg_enum.enumlabel = 'INVOICE_REQUEST_SALES_ORDER_UPDATED'
  ) THEN
    RAISE EXCEPTION 'invoice request sales order link migration invariant mismatch: audit event missing';
  END IF;
END $$;

COMMIT;
