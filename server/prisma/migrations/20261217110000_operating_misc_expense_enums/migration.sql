BEGIN;

-- 运营杂费：新增审计事件与资金来源分类。
-- 本文件只追加既有枚举值；新表与约束在下一个迁移创建，避免同事务比较新增枚举值。
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'OPERATING_MISC_EXPENSE_POSTED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'OPERATING_MISC_EXPENSE_VOIDED';
ALTER TYPE "fund_posting_source_kind" ADD VALUE IF NOT EXISTS 'OPERATING_MISC_EXPENSE';

COMMIT;
