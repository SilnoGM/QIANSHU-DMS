BEGIN;

-- 运营杂费新增「千树DMS开发维护」类别，固定由公司全担；本文件只追加枚举值。
-- 新增枚举值在同一事务内不可比较，CHECK 约束改写见下一个迁移。
ALTER TYPE "operating_misc_expense_category" ADD VALUE IF NOT EXISTS 'DMS_DEVELOPMENT_MAINTENANCE';

COMMIT;
