-- 表外收款「过流程」：未发送水单直接推进到待确认。
-- PostgreSQL 不允许在同一事务内引用刚追加的枚举值，因此枚举与使用它的结构分两条迁移提交。
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'SALES_RECEIPT_VOUCHER_SKIPPED';
