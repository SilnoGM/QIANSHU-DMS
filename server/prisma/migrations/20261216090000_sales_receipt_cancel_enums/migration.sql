BEGIN;

-- 表外收款取消：订单侧在待发群或待确认阶段撤回申请并释放额度。
-- 本文件只追加枚举值；新增值在同一事务内不可比较，因此不做依赖新值的数据自检。
-- 状态机约束与触发器改写见下一个迁移。
ALTER TYPE "sales_receipt_request_status" ADD VALUE IF NOT EXISTS 'CANCELLED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'SALES_RECEIPT_CANCELLED';

COMMIT;
