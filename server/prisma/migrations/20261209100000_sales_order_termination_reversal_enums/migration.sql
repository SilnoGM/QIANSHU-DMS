-- 撤销销售单终止：新增业务审计事件与寄仓成本反向方向。
-- 枚举值必须独立于使用它的结构迁移提交，PostgreSQL 不允许同事务引用刚追加的枚举值。
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'SALES_ORDER_TERMINATION_REVERSED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'SHIPMENT_STORAGE_VOIDED';
ALTER TYPE "shipment_cost_direction" ADD VALUE IF NOT EXISTS 'RELEASE_REVERSAL';
