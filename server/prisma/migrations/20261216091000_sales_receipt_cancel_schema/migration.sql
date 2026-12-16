BEGIN;

-- 表外收款取消：新增取消证据列，允许待发群/待确认进入终态 CANCELLED，
-- 并允许从已取消申请修改后重新提交（复用原凭证）。
ALTER TABLE "sales_receipt_requests"
  ADD COLUMN "cancelled_by_user_id" UUID,
  ADD COLUMN "cancelled_at" TIMESTAMPTZ(6),
  ADD COLUMN "cancel_reason" VARCHAR(500);

ALTER TABLE "sales_receipt_requests"
  ADD CONSTRAINT "sales_receipt_requests_cancelled_by_user_id_fkey"
    FOREIGN KEY ("cancelled_by_user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- 每个状态只允许自己的证据形状：取消列只在 CANCELLED 出现；取消必须带取消人、时间与非空原因；
-- 从待确认取消时保留水单处理证据，从待发群取消时水单证据保持为空。
ALTER TABLE "sales_receipt_requests" DROP CONSTRAINT "sales_receipt_requests_state_check";
ALTER TABLE "sales_receipt_requests"
  ADD CONSTRAINT "sales_receipt_requests_state_check" CHECK (
    (status = 'PENDING_REVIEW' AND voucher_sent_by_user_id IS NULL AND voucher_sent_at IS NULL AND confirmed_by_user_id IS NULL AND confirmed_at IS NULL AND reviewed_by_user_id IS NULL AND reviewed_at IS NULL AND review_remark IS NULL AND cancelled_by_user_id IS NULL AND cancelled_at IS NULL AND cancel_reason IS NULL AND approved_payment_id IS NULL AND voucher_send_skipped = false AND (version = 1 OR version >= 3))
    OR (status = 'PENDING_CONFIRM' AND voucher_sent_by_user_id IS NOT NULL AND voucher_sent_at IS NOT NULL AND confirmed_by_user_id IS NULL AND confirmed_at IS NULL AND reviewed_by_user_id IS NULL AND reviewed_at IS NULL AND review_remark IS NULL AND cancelled_by_user_id IS NULL AND cancelled_at IS NULL AND cancel_reason IS NULL AND approved_payment_id IS NULL AND version >= 2)
    OR (status = 'PENDING_POSTING' AND voucher_sent_by_user_id IS NOT NULL AND voucher_sent_at IS NOT NULL AND confirmed_by_user_id IS NOT NULL AND confirmed_at IS NOT NULL AND reviewed_by_user_id IS NULL AND reviewed_at IS NULL AND review_remark IS NULL AND cancelled_by_user_id IS NULL AND cancelled_at IS NULL AND cancel_reason IS NULL AND approved_payment_id IS NULL AND version >= 3)
    OR (status = 'REJECTED' AND reviewed_by_user_id IS NOT NULL AND reviewed_at IS NOT NULL AND review_remark IS NOT NULL AND length(btrim(review_remark)) > 0 AND cancelled_by_user_id IS NULL AND cancelled_at IS NULL AND cancel_reason IS NULL AND approved_payment_id IS NULL AND version >= 2)
    OR (status = 'APPROVED' AND reviewed_by_user_id IS NOT NULL AND reviewed_at IS NOT NULL AND cancelled_by_user_id IS NULL AND cancelled_at IS NULL AND cancel_reason IS NULL AND approved_payment_id IS NOT NULL AND version >= 2)
    OR (status = 'CANCELLED' AND cancelled_by_user_id IS NOT NULL AND cancelled_at IS NOT NULL AND cancel_reason IS NOT NULL AND length(btrim(cancel_reason)) > 0 AND confirmed_by_user_id IS NULL AND confirmed_at IS NULL AND reviewed_by_user_id IS NULL AND reviewed_at IS NULL AND review_remark IS NULL AND approved_payment_id IS NULL AND ((voucher_sent_by_user_id IS NULL AND voucher_sent_at IS NULL AND voucher_send_skipped = false) OR (voucher_sent_by_user_id IS NOT NULL AND voucher_sent_at IS NOT NULL)) AND version >= 2)
  );

-- 取消时间必须晚于提交时间；待确认取消还要求晚于水单处理时间。
ALTER TABLE "sales_receipt_requests" DROP CONSTRAINT "sales_receipt_requests_time_check";
ALTER TABLE "sales_receipt_requests"
  ADD CONSTRAINT "sales_receipt_requests_time_check" CHECK (
    received_at <= submitted_at
    AND (voucher_sent_at IS NULL OR voucher_sent_at >= submitted_at)
    AND (confirmed_at IS NULL OR (voucher_sent_at IS NOT NULL AND confirmed_at >= voucher_sent_at))
    AND (cancelled_at IS NULL OR cancelled_at >= submitted_at)
    AND (cancelled_at IS NULL OR voucher_sent_at IS NULL OR cancelled_at >= voucher_sent_at)
    AND (reviewed_at IS NULL OR reviewed_at >= submitted_at)
    AND (reviewed_at IS NULL OR confirmed_at IS NULL OR reviewed_at >= confirmed_at)
  );

-- 状态机新增受控取消分支，并把取消列纳入证据不可变白名单；
-- 插入校验允许从已驳回或已取消申请重新提交。
CREATE OR REPLACE FUNCTION "enforce_sales_receipt_request_invariants"() RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE order_row sales_orders%ROWTYPE; parent_row sales_receipt_requests%ROWTYPE;
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Receipt request evidence is immutable' USING ERRCODE = '23514', CONSTRAINT = 'sales_receipt_requests_immutable_check';
  END IF;
  IF TG_OP = 'UPDATE' THEN
    -- 先判证据是否被越权改写，再判版本与状态推进，保证错误码指向真正的违规动作。
    IF (to_jsonb(OLD) - ARRAY['status','voucher_sent_by_user_id','voucher_sent_at','voucher_send_skipped','confirmed_by_user_id','confirmed_at','reviewed_by_user_id','reviewed_at','review_remark','cancelled_by_user_id','cancelled_at','cancel_reason','approved_payment_id','version','updated_at']) IS DISTINCT FROM
       (to_jsonb(NEW) - ARRAY['status','voucher_sent_by_user_id','voucher_sent_at','voucher_send_skipped','confirmed_by_user_id','confirmed_at','reviewed_by_user_id','reviewed_at','review_remark','cancelled_by_user_id','cancelled_at','cancel_reason','approved_payment_id','version','updated_at']) THEN
      RAISE EXCEPTION 'Receipt request evidence is immutable' USING ERRCODE = '23514', CONSTRAINT = 'sales_receipt_requests_immutable_check';
    END IF;
    IF NEW.version <> OLD.version + 1 THEN
      RAISE EXCEPTION 'Receipt request version must advance by one' USING ERRCODE = '23514', CONSTRAINT = 'sales_receipt_requests_version_check';
    END IF;
    IF NOT (
      (OLD.status = 'PENDING_REVIEW' AND NEW.status IN ('PENDING_CONFIRM', 'REJECTED', 'CANCELLED'))
      OR (OLD.status = 'PENDING_CONFIRM' AND NEW.status IN ('PENDING_POSTING', 'REJECTED', 'PENDING_REVIEW', 'CANCELLED'))
      OR (OLD.status = 'PENDING_POSTING' AND NEW.status IN ('APPROVED', 'REJECTED'))
    ) THEN
      RAISE EXCEPTION 'Receipt request status transition is not allowed' USING ERRCODE = '23514', CONSTRAINT = 'sales_receipt_requests_transition_check';
    END IF;
  ELSE
    SELECT * INTO order_row FROM sales_orders WHERE id = NEW.sales_order_id FOR UPDATE;
    IF NEW.status <> 'PENDING_REVIEW' OR NEW.account_owner_user_id IS DISTINCT FROM order_row.issuer_user_id OR NEW.currency_code IS DISTINCT FROM order_row.currency_code THEN
      RAISE EXCEPTION 'Receipt request must freeze its order identity' USING ERRCODE = '23514', CONSTRAINT = 'sales_receipt_requests_order_identity_check';
    END IF;
    IF NEW.resubmitted_from_id IS NOT NULL THEN
      SELECT * INTO parent_row FROM sales_receipt_requests WHERE id = NEW.resubmitted_from_id;
      IF NOT FOUND OR parent_row.status NOT IN ('REJECTED', 'CANCELLED') OR parent_row.sales_order_id <> NEW.sales_order_id THEN
        RAISE EXCEPTION 'Receipt resubmission requires a rejected or cancelled request in the same order' USING ERRCODE = '23514', CONSTRAINT = 'sales_receipt_requests_resubmission_check';
      END IF;
      IF EXISTS (SELECT 1 FROM sales_receipt_requests r WHERE r.voucher_media_asset_id = NEW.voucher_media_asset_id)
        AND parent_row.voucher_media_asset_id <> NEW.voucher_media_asset_id THEN
        RAISE EXCEPTION 'Receipt voucher belongs to an unrelated request' USING ERRCODE = '23514', CONSTRAINT = 'sales_receipt_requests_voucher_reuse_check';
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

-- 失败关闭：列、外键、状态/时间约束与触发器函数任一缺失都整体回滚。
DO $$
DECLARE
  column_count integer;
  constraint_count integer;
BEGIN
  SELECT count(*) INTO column_count
  FROM information_schema.columns
  WHERE table_schema = current_schema()
    AND table_name = 'sales_receipt_requests'
    AND column_name IN ('cancelled_by_user_id', 'cancelled_at', 'cancel_reason');
  IF column_count <> 3 THEN
    RAISE EXCEPTION 'sales receipt cancel columns expected 3, found %', column_count;
  END IF;

  SELECT count(*) INTO constraint_count
  FROM pg_constraint
  WHERE conrelid = 'sales_receipt_requests'::regclass
    AND conname IN (
      'sales_receipt_requests_state_check',
      'sales_receipt_requests_time_check',
      'sales_receipt_requests_cancelled_by_user_id_fkey'
    );
  IF constraint_count <> 3 THEN
    RAISE EXCEPTION 'sales receipt cancel constraints expected 3, found %', constraint_count;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'sales_receipt_requests'::regclass
      AND conname = 'sales_receipt_requests_state_check'
      AND pg_get_constraintdef(oid) LIKE '%CANCELLED%'
      AND pg_get_constraintdef(oid) LIKE '%cancel_reason%'
  ) THEN
    RAISE EXCEPTION 'sales receipt state check must include cancelled branch';
  END IF;

  IF to_regprocedure('enforce_sales_receipt_request_invariants()') IS NULL THEN
    RAISE EXCEPTION 'sales receipt invariants trigger function is missing';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid = to_regprocedure('enforce_sales_receipt_request_invariants()')
      AND prosrc LIKE '%cancel_reason%'
      AND prosrc LIKE '%NEW.status IN (''PENDING_POSTING'', ''REJECTED'', ''PENDING_REVIEW'', ''CANCELLED'')%'
      AND prosrc LIKE '%parent_row.status NOT IN (''REJECTED'', ''CANCELLED'')%'
  ) THEN
    RAISE EXCEPTION 'sales receipt invariants trigger must allow cancellation and cancelled resubmission';
  END IF;
END
$$;

COMMIT;
