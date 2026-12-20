# iOS 契约目录

本目录用于固定 iOS 客户端消费的 OpenAPI 契约版本。

- `openapi.json`：从已发布 server Tag 复制的契约快照；
- `version.txt`：记录 `serverTag=vX.Y.Z` 与 `sha256`。

当前状态：**移动 Bearer 鉴权尚未评审/实现，契约快照暂不固定**。评审通过并落 Server 接口后，执行：

```bash
node ios/Scripts/sync-contract.mjs --from-tag vX.Y.Z
node ios/Scripts/check-contract.mjs
```

规则见 [iOS 契约接入](../../docs/iOS文档/iOS契约接入.md)。
