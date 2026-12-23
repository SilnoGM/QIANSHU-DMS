# iOS 契约目录

本目录用于固定 iOS 客户端消费的 OpenAPI 契约版本。

- `openapi.json`：从已发布 server Tag 复制的契约快照；
- `version.txt`：记录 `serverTag=vX.Y.Z` 与 `sha256`。

当前状态：已从 `v2.2.13` 固定契约快照。更新固定版本时执行（同时派生 Networking 生成契约）：

```bash
node ios/Scripts/sync-contract.mjs --from-tag vX.Y.Z
node ios/Scripts/check-contract.mjs
node ios/Scripts/check-contract-compat.mjs
```

规则见 [iOS 契约接入](../../docs/iOS文档/iOS契约接入.md)。
