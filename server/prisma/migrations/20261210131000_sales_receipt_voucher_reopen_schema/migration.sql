BEGIN;

-- 待确认退回待发群：清除发群/过流程证据，重新进入待发群。
--
-- version 只递增、不回退，因此状态约束不能再把待发群固定为 version = 1、待确认固定为 2；
-- 合法状态迁移仍由 enforce_sales_receipt_request_invariants 逐次校验。新约束比旧约束更宽，
-- 历史行全部自动通过，不回填、不修改任何业务行。
ALTER TABLE "sales_receipt_requests" DROP CONSTRAINT "sales_receipt_requests_state_check";
ALTER TABLE "sales_receipt_requests"
  ADD CONSTRAINT "sales_receipt_requests_state_check" CHECK (
    (status = 'PENDING_REVIEW' AND voucher_sent_by_user_id IS NULL AND voucher_sent_at IS NULL AND confirmed_by_user_id IS NULL AND confirmed_at IS NULL AND reviewed_by_user_id IS NULL AND reviewed_at IS NULL AND review_remark IS NULL AND approved_payment_id IS NULL AND voucher_send_skipped = false AND (version = 1 OR version >= 3))
    OR (status = 'PENDING_CONFIRM' AND voucher_sent_by_user_id IS NOT NULL AND voucher_sent_at IS NOT NULL AND confirmed_by_user_id IS NULL AND confirmed_at IS NULL AND reviewed_by_user_id IS NULL AND reviewed_at IS NULL AND review_remark IS NULL AND approved_payment_id IS NULL AND version >= 2)
    OR (status = 'PENDING_POSTING' AND voucher_sent_by_user_id IS NOT NULL AND voucher_sent_at IS NOT NULL AND confirmed_by_user_id IS NOT NULL AND confirmed_at IS NOT NULL AND reviewed_by_user_id IS NULL AND reviewed_at IS NULL AND review_remark IS NULL AND approved_payment_id IS NULL AND version >= 3)
    OR (status = 'REJECTED' AND reviewed_by_user_id IS NOT NULL AND reviewed_at IS NOT NULL AND review_remark IS NOT NULL AND length(btrim(review_remark)) > 0 AND approved_payment_id IS NULL AND version >= 2)
    OR (status = 'APPROVED' AND reviewed_by_user_id IS NOT NULL AND reviewed_at IS NOT NULL AND approved_payment_id IS NOT NULL AND version >= 2)
  );

-- 只新增一条受控回退：待确认 → 待发群。其余前向流转与驳回规则保持不变。
CREATE OR REPLACE FUNCTION "enforce_sales_receipt_request_invariants"() RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE order_row sales_orders%ROWTYPE; parent_row sales_receipt_requests%ROWTYPE;
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'Receipt request evidence is immutable' USING ERRCODE = '23514', CONSTRAINT = 'sales_receipt_requests_immutable_check';
  END IF;
  IF TG_OP = 'UPDATE' THEN
    -- 先判证据是否被越权改写，再判版本与状态推进，保证错误码指向真正的违规动作。
    IF (to_jsonb(OLD) - ARRAY['status','voucher_sent_by_user_id','voucher_sent_at','voucher_send_skipped','confirmed_by_user_id','confirmed_at','reviewed_by_user_id','reviewed_at','review_remark','approved_payment_id','version','updated_at']) IS DISTINCT FROM
       (to_jsonb(NEW) - ARRAY['status','voucher_sent_by_user_id','voucher_sent_at','voucher_send_skipped','confirmed_by_user_id','confirmed_at','reviewed_by_user_id','reviewed_at','review_remark','approved_payment_id','version','updated_at']) THEN
      RAISE EXCEPTION 'Receipt request evidence is immutable' USING ERRCODE = '23514', CONSTRAINT = 'sales_receipt_requests_immutable_check';
    END IF;
    IF NEW.version <> OLD.version + 1 THEN
      RAISE EXCEPTION 'Receipt request version must advance by one' USING ERRCODE = '23514', CONSTRAINT = 'sales_receipt_requests_version_check';
    END IF;
    IF NOT (
      (OLD.status = 'PENDING_REVIEW' AND NEW.status IN ('PENDING_CONFIRM', 'REJECTED'))
      OR (OLD.status = 'PENDING_CONFIRM' AND NEW.status IN ('PENDING_POSTING', 'REJECTED', 'PENDING_REVIEW'))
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
      IF NOT FOUND OR parent_row.status <> 'REJECTED' OR parent_row.sales_order_id <> NEW.sales_order_id THEN
        RAISE EXCEPTION 'Receipt resubmission requires a rejected request in the same order' USING ERRCODE = '23514', CONSTRAINT = 'sales_receipt_requests_resubmission_check';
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

-- 失败关闭：状态约束必须放宽版本条件，触发器函数必须允许待确认回到待发群。
DO $$
DECLARE
  constraint_count integer;
BEGIN
  SELECT count(*) INTO constraint_count
  FROM pg_constraint
  WHERE conrelid = 'sales_receipt_requests'::regclass
    AND conname = 'sales_receipt_requests_state_check'
    -- pg_get_constraintdef 会给每个比较加括号，不能匹配原始写法；
    -- 待发群分支是唯一同时出现 voucher_send_skipped 与 version >= 3 的片段。
    AND pg_get_constraintdef(oid) LIKE '%voucher_send_skipped = false%'
    AND pg_get_constraintdef(oid) LIKE '%version >= 3%';
  IF constraint_count <> 1 THEN
    RAISE EXCEPTION 'sales receipt state check must allow reopened pending review versions';
  END IF;

  IF to_regprocedure('enforce_sales_receipt_request_invariants()') IS NULL THEN
    RAISE EXCEPTION 'sales receipt invariants trigger function is missing';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid = to_regprocedure('enforce_sales_receipt_request_invariants()')
      AND prosrc LIKE '%NEW.status IN (''PENDING_POSTING'', ''REJECTED'', ''PENDING_REVIEW'')%'
  ) THEN
    RAISE EXCEPTION 'sales receipt invariants trigger must allow pending confirmation rollback';
  END IF;
END
$$;

COMMIT;
