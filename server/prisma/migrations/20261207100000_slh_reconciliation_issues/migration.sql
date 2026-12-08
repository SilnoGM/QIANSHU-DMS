-- 顺联航对账「本行核对有误」的挂起问题单：账单凭证不可改，差异只能通过装柜/销售修正或
-- 挂起后完成批次来解决。问题单跨批次保留：同一账单行在后续对账重新核对成功时由结算服务关闭。
-- 另给销售订单金额修订补行级快照，直接改已有产品行单价时保留每行前后值。
BEGIN;

-- CreateEnum
CREATE TYPE "slh_reconciliation_issue_kind" AS ENUM ('LOADING_ITEM', 'SALES_AMOUNT', 'MATCHING', 'EXPLAINED', 'OTHER');

-- CreateEnum
CREATE TYPE "slh_reconciliation_issue_status" AS ENUM ('OPEN', 'RESOLVED', 'CANCELLED');

-- CreateTable
CREATE TABLE "slh_reconciliation_issues" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "batch_id" UUID NOT NULL,
    "batch_line_id" UUID NOT NULL,
    "bill_line_id" UUID NOT NULL,
    "sales_order_id" UUID,
    "loading_item_id" UUID,
    "kind" "slh_reconciliation_issue_kind" NOT NULL,
    "status" "slh_reconciliation_issue_status" NOT NULL DEFAULT 'OPEN',
    "description" VARCHAR(1000) NOT NULL,
    "resolution" VARCHAR(1000),
    "resolved_settlement_id" UUID,
    "created_by_id" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "resolved_by_id" UUID,
    "resolved_at" TIMESTAMPTZ(6),
    "request_key_hash" BYTEA NOT NULL,
    "payload_hash" BYTEA NOT NULL,

    CONSTRAINT "slh_reconciliation_issues_pkey" PRIMARY KEY ("id"),
    -- 终态必须成对留痕：OPEN 时没有解决人与解决时间，RESOLVED/CANCELLED 时两者必须存在。
    -- RESOLVED 还要求有解决说明；CANCELLED 的说明存取消原因，允许为空。
    CONSTRAINT "slh_reconciliation_issues_resolution_check" CHECK (
        (
            "status" = 'OPEN'
            AND "resolved_by_id" IS NULL
            AND "resolved_at" IS NULL
            AND "resolved_settlement_id" IS NULL
            AND "resolution" IS NULL
        )
        OR (
            "status" = 'RESOLVED'
            AND "resolved_by_id" IS NOT NULL
            AND "resolved_at" IS NOT NULL
            AND "resolution" IS NOT NULL
        )
        OR (
            "status" = 'CANCELLED'
            AND "resolved_by_id" IS NOT NULL
            AND "resolved_at" IS NOT NULL
            AND "resolved_settlement_id" IS NULL
        )
    )
);

-- CreateIndex
CREATE UNIQUE INDEX "slh_reconciliation_issues_actor_request_key" ON "slh_reconciliation_issues"("created_by_id", "request_key_hash");

-- CreateIndex
-- 同一成员行最多一条 OPEN 问题单：挂起是「这一行暂时无法核对」的唯一凭证。
CREATE UNIQUE INDEX "slh_reconciliation_issues_member_open_key" ON "slh_reconciliation_issues"("batch_line_id") WHERE "status" = 'OPEN';

-- CreateIndex
CREATE INDEX "slh_reconciliation_issues_batch_status_created_idx" ON "slh_reconciliation_issues"("batch_id", "status", "created_at" DESC, "id" DESC);

-- CreateIndex
-- 跨批次自动关闭按账单行查找：同一账单行可能在多个批次的成员行上各有 OPEN 问题单。
CREATE INDEX "slh_reconciliation_issues_bill_open_idx" ON "slh_reconciliation_issues"("bill_line_id") WHERE "status" = 'OPEN';

-- CreateIndex
CREATE INDEX "slh_reconciliation_issues_sales_order_status_idx" ON "slh_reconciliation_issues"("sales_order_id", "status");

-- AddForeignKey
ALTER TABLE "slh_reconciliation_issues" ADD CONSTRAINT "slh_reconciliation_issues_batch_id_fkey" FOREIGN KEY ("batch_id") REFERENCES "slh_reconciliation_batches"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "slh_reconciliation_issues" ADD CONSTRAINT "slh_reconciliation_issues_batch_line_id_fkey" FOREIGN KEY ("batch_line_id") REFERENCES "slh_reconciliation_batch_lines"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "slh_reconciliation_issues" ADD CONSTRAINT "slh_reconciliation_issues_bill_line_id_fkey" FOREIGN KEY ("bill_line_id") REFERENCES "slh_bill_lines"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "slh_reconciliation_issues" ADD CONSTRAINT "slh_reconciliation_issues_sales_order_id_fkey" FOREIGN KEY ("sales_order_id") REFERENCES "sales_orders"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "slh_reconciliation_issues" ADD CONSTRAINT "slh_reconciliation_issues_loading_item_id_fkey" FOREIGN KEY ("loading_item_id") REFERENCES "container_loading_items"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "slh_reconciliation_issues" ADD CONSTRAINT "slh_reconciliation_issues_resolved_settlement_id_fkey" FOREIGN KEY ("resolved_settlement_id") REFERENCES "slh_reconciliation_settlements"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "slh_reconciliation_issues" ADD CONSTRAINT "slh_reconciliation_issues_created_by_id_fkey" FOREIGN KEY ("created_by_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "slh_reconciliation_issues" ADD CONSTRAINT "slh_reconciliation_issues_resolved_by_id_fkey" FOREIGN KEY ("resolved_by_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AlterTable
-- 行级金额快照：直接改已有产品行单价时，订单级修订记录要能回答「改的是哪一行、原来多少」。
ALTER TABLE "sales_order_amount_revisions" ADD COLUMN "line_changes" JSONB;

-- MigrationSelfCheck
DO $$
BEGIN
  IF to_regclass('public.slh_reconciliation_issues') IS NULL THEN
    RAISE EXCEPTION 'slh reconciliation issues migration invariant mismatch: table missing';
  END IF;
  IF NOT EXISTS (
    SELECT 1
    FROM pg_indexes
    WHERE schemaname = 'public'
      AND indexname = 'slh_reconciliation_issues_member_open_key'
  ) THEN
    RAISE EXCEPTION 'slh reconciliation issues migration invariant mismatch: open issue unique index';
  END IF;
  IF NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'sales_order_amount_revisions'
      AND column_name = 'line_changes'
      AND data_type = 'jsonb'
  ) THEN
    RAISE EXCEPTION 'slh reconciliation issues migration invariant mismatch: line_changes column';
  END IF;
END
$$;

COMMIT;
