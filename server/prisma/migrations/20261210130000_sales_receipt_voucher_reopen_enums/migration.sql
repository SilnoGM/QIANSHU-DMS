-- 表外收款待确认退回待发群：记录退回动作，便于追溯谁把已发群/过流程的申请退回。
-- PostgreSQL 不允许在同一事务内引用刚追加的枚举值，因此枚举与使用它的结构分两条迁移提交。
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'SALES_RECEIPT_VOUCHER_REOPENED';
