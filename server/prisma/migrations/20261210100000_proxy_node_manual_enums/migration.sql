-- 静态节点支持手动维护来源：新增来源枚举，扩展协议与 IP 类型，并追加手动维护审计事件。
-- PostgreSQL 不允许在同一事务内引用刚追加的枚举值，因此枚举与使用它的结构分两条迁移提交。
CREATE TYPE "proxy_node_source" AS ENUM ('IPFOXY', 'MANUAL');

ALTER TYPE "proxy_protocol" ADD VALUE IF NOT EXISTS 'VLESS';
ALTER TYPE "proxy_ip_type" ADD VALUE IF NOT EXISTS 'MANUAL';

ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'PROXY_NODE_CREATED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'PROXY_NODE_UPDATED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'PROXY_NODE_DELETED';
