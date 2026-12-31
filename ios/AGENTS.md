# 千树 DMS iOS 协作规则

本文件是根 `AGENTS.md` 在 `ios/` 下的补充；未冲突部分继续沿用根规则。

## 边界

- `ios/` 是独立工具链域：XcodeGen + SPM，不引用 `server/`、`web/` 源码，不创建根 Swift 依赖。
- 不提交 `.xcodeproj`、`.xcworkspace`、`DerivedData/`、`.build/`、`.swiftpm/`、证书、`.p8`、`.mobileprovision`、`.p12` 或生成客户端。
- 只通过 HTTP 与 `ios/Contract/openapi.json` 契约协作；当前已固定 `v2.2.13`，更新只走显式同步流程。
- 移动 Bearer 鉴权评审已通过（2026-12-22），真实登录按 `ios-v0.0.1` 范围接入；不访问生产数据。
- iOS 发布文案独立维护在 `ios/release-notes/ios-vX.Y.Z.md`（内测 `-Beta` 同名文件），与 Web `release/notes/` 分开；不读取或复用 Web 的 `release.json` / `release-notes.json`。

## 工程与代码

- 最低 iOS 26，仅 iPhone、竖屏；只做 zh-Hans，不创建 zh-Hant 本地化。
- 三套环境：Debug → `.dev`/千树DMS开发版；Staging → `.test`/千树DMS内测版（环境标签「内测环境」）；Release → `.qsdms`/千树DMS。
- 架构为 MVVM + `@Observable` + `ViewState`；不引入 TCA；Service 通过协议注入。
- Swift 6；Model `@MainActor`；Service `Sendable`；禁止 `Task.detached`。
- 金额用 `Decimal`，禁止 `Double`；时间按 ISO 8601 解析。
- UI 实现遵循 [iOS 界面设计规范](../docs/iOS文档/iOS界面设计规范.md) 与 `DesignSystem` 语义令牌；不写死颜色、间距或字体。
- 新增或修改的导出类型、函数、脚本入口必须有中文说明；非直观边界解释“为什么/约束”。

## 验证

- `cd ios && node Scripts/prepare-project.mjs`
- `xcodebuild -project QianshuDMS.xcodeproj -scheme QianshuDMS -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO -skipPackagePluginValidation test`
- 契约快照存在时运行 `node ios/Scripts/check-contract.mjs`
- 当前契约与 iOS 固定快照兼容性：`node ios/Scripts/check-contract-compat.mjs`
- 不在提交中放入生成工程、构建产物或密钥。

## 并行协作

- 一个任务一个 worktree 与一个路径范围；共享文件（`ios/Contract/`、`ios/project.yml`、`ios/Config/`、根 workflow、文档索引）串行修改。
- 不运行 `git add -A`；只暂存本任务文件。
