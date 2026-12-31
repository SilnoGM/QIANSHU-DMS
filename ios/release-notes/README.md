# iOS 发布文案

每个 `ios-vX.Y.Z` 或 `ios-vX.Y.Z-Beta` Tag 对应同名 `.md` 文件，例如 `ios-v0.0.1.md`、`ios-v1.0.0-Beta.md`。

- `-Beta` 与 `0.x` 必须包含 `## 测试说明（TestFlight）`；
- 无后缀的 `1.0.0` 起正式版还必须包含 `## App Store 更新说明`；
- `MARKETING_VERSION` 跟随 Tag 去掉 `-Beta` 后的基础版本（如 `ios-v1.0.1-Beta` 对应 `1.0.1`）；
- 文案结构、渠道边界与写作约束见 [iOS 发版与部署](../../docs/iOS文档/iOS发版与部署.md) 第 9 节；
- 发布流水线的 `verify` Job 会在上传 TestFlight 前校验文件存在、非空及必需小节；校验失败会停止上传。
- 不要在这里写入真实账号密码、令牌、内部地址或敏感业务数据。
