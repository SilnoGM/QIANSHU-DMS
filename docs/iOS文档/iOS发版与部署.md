# 千树 DMS iOS 发版与部署

| 项目 | 说明 |
| --- | --- |
| 状态 | 当前有效；随移动鉴权评审与 CI 落地更新 |
| 适用范围 | `ios/` 版本、TestFlight、App Store 发布与环境配置 |
| 相关文档 | [iOS 架构](./iOS架构.md)、[iOS 开发规范](./iOS开发规范.md)、[iOS 契约接入](./iOS契约接入.md)、[发布与版本管理](../全局文档/发布与版本管理.md) |

## 1. 版本线

| 版本线 | 标签 | 渠道 | 说明 |
| --- | --- | --- | --- |
| 产品版本 | `vX.Y.Z` | Web / Server | 沿用现有六附件发布流程 |
| iOS 开发期 | `ios-v0.0.N` | TestFlight（`.test`） | 仅内部测试，不提交 App Store |
| iOS 正式期 | `ios-v1.0.0` 起 | TestFlight → App Store（`.qsdms`） | 基础功能完成后开始 |

- iOS 版本独立于产品版本，不要求与 `v2.2.9` 等一一对应。
- `ios/Config/Shared.xcconfig` 维护 `MARKETING_VERSION` 与 `CURRENT_PROJECT_VERSION`；每次上传 TestFlight 必须递增 build number，禁止复用。
- `ios-v*` Tag 不触发 `release.yml` 的 `v*.*.*` 发布流程；iOS 使用独立发布轨道。
- `ios-v1.0.0` 的“基础功能”范围由开发进度决定，未定义前不创建 v1 Tag。

## 2. 三套环境与 App 身份

| 环境 | Bundle ID | 桌面显示名 | App Store Connect 名称 | 用途 |
| --- | --- | --- | --- | --- |
| 本地 Debug | `com.liguangda.qsdms.dev` | 千树DMS开发版 | 不建记录 | 本地运行、测试环境 API |
| TestFlight | `com.liguangda.qsdms.test` | 千树DMS测试版 | 千树DMS测试版 | `ios-v0.0.x` 预发布 |
| 生产 | `com.liguangda.qsdms` | 千树DMS | 千树DMS | `ios-v1.0.0` 起公开 App Store |

- Team：GUANGDA LI，Team ID `MPQKFUQU26`。
- `.test` 与生产是两个独立的 App Store Connect App：TestFlight 历史、测试人员、构建记录不自动继承；v1 时测试人员安装生产 App 并重新登录。
- 本地 Keychain、本地数据、推送 topic 均按 Bundle ID 隔离。
- 暂不做繁体中文本地化；仅保留 zh-Hans。
- 生产 App Store 名称只使用 `千树DMS`，不含“测试版/开发版”。

## 3. 签名与密钥

- 使用 Xcode 自动签名 + App Store Connect API Key；不在仓库提交证书、描述文件或 `.p8`。
- 本地开发：Xcode 登录 GUANGDA LI 团队账号，自动签名 `.dev` / `.test` / `.qsdms` 对应 App ID。
- CI 发布：使用 GitHub Environment（建议 `ios-release`，需人工审批）保存：
  - `APP_STORE_CONNECT_API_KEY_P8`（文件内容）
  - `APP_STORE_CONNECT_KEY_ID`
  - `APP_STORE_CONNECT_ISSUER_ID`
- API Key 权限按 Apple 当前权限矩阵取最小可用；不硬编码到 workflow 或脚本。
- `APP_DISPLAY_NAME`、Bundle ID、Team ID 等非敏感值放 xcconfig；真实 API 地址按环境配置，不写死密钥。

## 4. CI 与门禁

- Runner：`macos-26`（arm64），固定选择 Xcode 26.6（`/Applications/Xcode_26.6.app`，`.xcode-version`）；iOS 26.5 SDK。
- 新增独立 `.github/workflows/ios.yml`：
  - `changes`：判定是否触及 `ios/**` 或 iOS workflow；
  - `ios-build`：仅 iOS 变化时在 `macos-26` 生成工程并运行 `xcodebuild test`；
  - `ios-gate`：始终运行的汇总 Job，作为单独的 Required Check `iOS gate`。
- 现有 `ci.yml` 的 `ci-gate` 维持 9 个验证 Job，不因 iOS 改动；`iOS gate` 单独配置为 `main` 必需检查。
- 现有 `contract` Job 在 iOS 契约固定后增加与 `ios/Contract/openapi.json` 的兼容性检查；未固定前不添加空检查。
- 发布 Workflow `ios-release.yml` 在 `ios-v*` Tag 触发，负责 archive、导出、TestFlight 上传与 dSYM 归档；不进入 Web/Server 六附件。
- macOS runner 仅在 iOS 路径变化时运行；私有仓库按平台计费规则消耗更多额度。

## 5. 环境配置

| Scheme | Bundle ID | 显示名 | API 环境 | 分发 |
| --- | --- | --- | --- | --- |
| `Debug` | `com.liguangda.qsdms.dev` | 千树DMS开发版 | 本地 `http://127.0.0.1:3000` 或测试 | Xcode |
| `Staging` | `com.liguangda.qsdms.test` | 千树DMS测试版 | 测试环境 | TestFlight |
| `Release` | `com.liguangda.qsdms` | 千树DMS | 生产环境 | App Store |

- Release 不允许运行时切换环境；ATS 例外只允许 Debug 本地地址。
- 测试环境账号、数据、媒体前缀沿用现有测试环境边界；不得使用生产账号调试。
- 生产 API 地址、测试 API 地址由 xcconfig / 受控配置注入，不在文档与仓库中记录真实敏感地址。

## 6. 发布流程

### 6.1 开发期（0.x）

```text
功能分支 → PR → CI + ios-gate → 合并 main
→ 打 annotated Tag ios-v0.0.N → ios-release.yml
→ archive .test → 上传 TestFlight internal
→ 内部测试（不提交 App Store）
```

- `ios-v0.0.1` 范围：登录与鉴权（用户名密码登录、获取当前用户与权限、令牌刷新/登出、Keychain 存储、401 处理、`mustChangePassword` 处理），不含业务页面。
- 移动 Bearer 鉴权评审通过前不得开始真实登录实现。
- 测试环境地址与测试账号由测试环境提供；不得连接生产数据。

### 6.2 正式期（1.x）

```text
基础功能完成 → 定义 v1 范围 → ios-v1.0.0
→ TestFlight internal/external（外部需 Beta App Review）
→ 人工提交 App Store 审核 → 审核通过 → 分阶段发布 → 观察
```

- App Store Connect 生产记录提前创建（Bundle ID `com.liguangda.qsdms`），确认名称 `千树DMS` 可用与商标无冲突。
- 提交审核前准备：隐私政策 URL、支持 URL、App Privacy 标签、`PrivacyInfo.xcprivacy`、iPhone 竖屏截图、审核演示账号、年龄分级、出口合规声明。
- 当前无 App 内注册；是否需要账号删除入口按 Apple 审核要求确认。
- 审核演示账号、隐私政策、支持 URL 由项目负责人（SilnoGM 本人）负责；演示账号使用最小权限并确保不暴露敏感数据。

## 7. 兼容与回滚

- Server 至少支持当前 iOS 版本与前两个 minor 版本（或 90 天，取更长者）。
- iOS 请求携带 `X-Client-Version`、`X-Client-Platform`、`X-Contract-Version`；Server 记录并用于弃用统计。
- 新增 `/api/mobile/app-config`（在移动鉴权评审后定义）返回最低支持版本、最新版本、功能开关与维护状态；用于强制/软更新与 kill switch。
- 数据库 migration 采用 expand/contract；旧 App 仍在使用的字段不得直接删除。
- **App Store 不支持自动回滚到旧版本**：
  - 首选 Server 侧 feature flag / kill switch 降级；
  - 严重问题发布新 patch 版本；
  - 强制更新通过 `minSupportedVersion` 控制；
  - 分阶段发布期间发现异常可暂停发布。
- 保留 dSYM 并上传崩溃监控；监控工具引入前需做隐私评审。

## 8. 兼容窗口与发布节奏

- Server/Web：沿用 `vX.Y.Z`，每周多次。
- iOS：每 2~4 周或按里程碑；TestFlight 可更频繁；App Store 审核通常 1~3 天。
- 破坏性契约变更必须等 iOS 最低支持版本提高后再移除旧字段。
- iOS 版本与 server 版本独立；发布记录中记录当前 App 构建基于的 server 契约版本。

## 9. 当前待办与门禁

1. 移动 Bearer 鉴权评审（实施门禁）。
2. `ios/` 工程骨架、XcodeGen 配置与 `ios.yml` 落地。
3. `ios-release.yml` 与 App Store Connect API Key / GitHub Environment 配置。
4. `.test` 的 App Store Connect 测试记录创建。
5. 生产 App Store 记录与名称查重（v1 前）。
6. App Review 演示账号、隐私政策、支持 URL（负责人：项目负责人）。
7. `ios-v1.0.0` 基础功能范围定义（随开发进度）。
