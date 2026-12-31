# 千树 DMS iOS 发版与部署

| 项目 | 说明 |
| --- | --- |
| 状态 | 当前有效；随移动鉴权评审与 CI 落地更新 |
| 适用范围 | `ios/` 版本、TestFlight、App Store 发布与环境配置 |
| 相关文档 | [iOS 架构](./iOS架构.md)、[iOS 开发规范](./iOS开发规范.md)、[iOS 契约接入](./iOS契约接入.md)、[移动端 Bearer 鉴权评审](./移动端Bearer鉴权评审.md)、[App Store Connect 与发布密钥配置](./AppStoreConnect与发布密钥配置.md)、[发布与版本管理](../全局文档/发布与版本管理.md) |

## 1. 版本线

| 版本线 | 标签 | 渠道 | 说明 |
| --- | --- | --- | --- |
| 产品版本 | `vX.Y.Z` | Web / Server | 沿用现有六附件发布流程 |
| iOS 开发期 | `ios-v0.x.y`（如 `ios-v0.0.1`、`ios-v0.1.0`） | TestFlight（`.test`） | 仅内部测试，不提交 App Store |
| iOS 1.0 内测期 | `ios-v1.0.x-Beta`（如 `ios-v1.0.0-Beta`、`ios-v1.0.1-Beta`） | TestFlight（`.test`） | 1.0 正式版前内测；修正版递增 patch 并加 `-Beta` 后缀 |
| iOS 正式期 | `ios-v1.0.0` 起 | TestFlight → App Store（`.qsdms`） | 基础功能完成后开始；正式版 Tag 不带后缀 |

- iOS 版本独立于产品版本，不要求与 `v2.2.9` 等一一对应。
- `ios/Config/Shared.xcconfig` 维护 `MARKETING_VERSION` 与 `CURRENT_PROJECT_VERSION`；`MARKETING_VERSION` 严格跟随 Tag 去掉 `-Beta` 后的基础版本（如 `ios-v1.0.1-Beta` 对应 `1.0.1`，随后正式 `ios-v1.0.0` 对应 `1.0.0`）；每次上传 TestFlight 必须递增 build number，禁止复用。
- `-Beta` 后缀大小写敏感且仅允许单个修正版 Tag 使用一次；后续内测修正依次使用 `ios-v1.0.1-Beta`、`ios-v1.0.2-Beta` 等，禁止移动或复用旧 Tag。
- `ios-v*` Tag 不触发 `release.yml` 的 `v*.*.*` 发布流程；iOS 使用独立发布轨道。
- 正式 `ios-v1.0.0` 的“基础功能”范围由开发进度决定；打正式 Tag 前需完成 App Store 生产前置条件。

## 2. 三套环境与 App 身份

| 环境 | Bundle ID | 桌面显示名 | App Store Connect 名称 | 用途 |
| --- | --- | --- | --- | --- |
| 本地 Debug | `com.liguangda.qsdms.dev` | 千树DMS开发版 | 不建记录 | 本地运行、测试环境 API |
| TestFlight / 内测 | `com.liguangda.qsdms.test` | 千树DMS内测版 | 千树DMS内测版 | `ios-v0.x` 与 `ios-v1.0.x-Beta` 内测预发布 |
| 生产 | `com.liguangda.qsdms` | 千树DMS | 千树DMS | `ios-v1.0.0` 起公开 App Store |

- Team：GUANGDA LI，Team ID `MPQKFUQU26`。
- `.test` 与生产是两个独立的 App Store Connect App：TestFlight 历史、测试人员、构建记录不自动继承；v1 时测试人员安装生产 App 并重新登录。
- 本地 Keychain、本地数据、推送 topic 均按 Bundle ID 隔离。
- 暂不做繁体中文本地化；仅保留 zh-Hans。
- 生产 App Store 名称只使用 `千树DMS`，不含“测试版/开发版”。

## 3. 签名与密钥

- 使用 Xcode 自动签名 + App Store Connect API Key；不在仓库提交证书、描述文件或 `.p8`。
- 首次建立 `.test` App 记录、API Key 与 GitHub Environment `ios-release` 的逐步操作见 [App Store Connect 与发布密钥配置](./AppStoreConnect与发布密钥配置.md)。
- 本地开发：Xcode 登录 GUANGDA LI 团队账号，自动签名 `.dev` / `.test` / `.qsdms` 对应 App ID。
- CI 发布：使用 GitHub Environment（`ios-release`，需人工审批）保存：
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
- 现有 `contract` Job 已增加与 `ios/Contract/openapi.json` 的兼容性检查（`node ios/Scripts/check-contract-compat.mjs`）。
- 发布 Workflow `.github/workflows/ios-release.yml` 由 `ios-v*` Tag 触发，分 `verify` 与 `release` 两个 Job：
  - `verify`：校验 annotated Tag、`MARKETING_VERSION` 与 Tag 去掉 `-Beta` 后的基础版本一致、`CURRENT_PROJECT_VERSION`、`ios/release-notes/<tag>.md` 的 H1 与渠道必需小节、Tag 提交可从 `origin/main` 到达；`ios/Contract/openapi.json` 存在时执行 `check-contract`；
  - `release`：使用 `environment: ios-release`（人工审批，仅允许 `ios-v*` Tag），`macos-26` + Xcode 26.6；带 `-Beta` 或 `major === 0` 选择 `Staging`（`.test` / 内测），无后缀的 `1.x+` 选择 `Release`（`.qsdms` / 正式），自动签名归档、导出 IPA、校验并上传 TestFlight，归档 dSYM；不进入 Web/Server 六附件。
  - 文案必需小节：带 `-Beta` 或 `0.x` 只要求 `## 测试说明（TestFlight）`；无后缀的 `1.x+` 同时要求 `## 测试说明（TestFlight）` 与 `## App Store 更新说明`。
- macOS runner 仅在 iOS 路径变化时运行；私有仓库按平台计费规则消耗更多额度。

## 5. 环境配置

| Scheme | Bundle ID | 显示名 | API 环境 | 分发 |
| --- | --- | --- | --- | --- |
| `Debug` | `com.liguangda.qsdms.dev` | 千树DMS开发版 | 本地 `http://127.0.0.1:3000` 或测试 | Xcode |
| `Staging` | `com.liguangda.qsdms.test` | 千树DMS内测版 | 测试环境（环境标签显示「内测环境」） | TestFlight 内测 |
| `Release` | `com.liguangda.qsdms` | 千树DMS | 生产环境（`https://dms.qianshu.ltd`） | TestFlight 正式分发 / App Store 人工提交 |

- Release 不允许运行时切换环境；ATS 例外只允许 Debug 本地地址。
- 测试环境账号、数据、媒体前缀沿用现有测试环境边界；不得使用生产账号调试。
- 测试/生产 API 地址（公开域名）分别写入 `Staging.xcconfig` / `Release.xcconfig`，xcconfig 中使用 `https:/$()/host` 写法避免 `//` 被当作注释；密钥、证书与 `.p8` 仍禁止写入仓库。
- 当前 `Debug.xcconfig`（本地 `http://127.0.0.1:3000`）、`Staging.xcconfig`（测试环境）、`Release.xcconfig`（生产环境 `https://dms.qianshu.ltd`）均已配置 `API_BASE_URL`。

## 6. 发布流程

### 6.1 开发期与 1.0 内测（0.x / 1.0.x-Beta）

```text
功能分支 → PR → CI + ios-gate → 合并 main
→ 打 annotated Tag ios-v0.0.N 或 ios-v1.0.x-Beta → ios-release.yml
→ archive .test → 上传 TestFlight 内测
→ 内部测试（不提交 App Store）
```

- 内测修正版依次使用 `ios-v1.0.1-Beta`、`ios-v1.0.2-Beta` 等；`MARKETING_VERSION` 跟随去掉 `-Beta` 的版本号，`CURRENT_PROJECT_VERSION` 每次递增，禁止复用旧 Tag 或构建号。
- 内测版本只要求 `## 测试说明（TestFlight）` 小节。

- `ios-v0.0.1` 范围：登录与鉴权（用户名密码登录、获取当前用户与权限、登出/全部登出、修改密码、Keychain 存储、401 处理、`mustChangePassword` 处理）；采用 opaque `AuthSession` token，**不提供 refresh 接口**，过期后 401 回到登录；不含业务页面。
- 移动 Bearer 鉴权已通过评审并随 v2.2.12 发布，真实登录实现按 `ios-v0.0.1` 范围进行。
- 测试环境地址与测试账号由测试环境提供；不得连接生产数据。
- 每次上传 TestFlight 前，按第 9 节准备 `ios/release-notes/ios-v0.0.N.md` 的测试说明。

### 6.2 正式期（1.x）

```text
基础功能完成 → 定义 v1 范围 → 完成内测与生产前置 → ios-v1.0.0（无后缀）
→ TestFlight internal/external（外部需 Beta App Review）
→ 人工提交 App Store 审核 → 审核通过 → 分阶段发布 → 观察
```

- 正式 `ios-v1.0.0` 必须在包含最终修正的提交上打 Tag，且 `MARKETING_VERSION = 1.0.0`；允许其源码版本值在随后正式提交中从内测修正版的 `1.0.x` 回退到 `1.0.0`。
- 正式版使用 `Release` 配置（`.qsdms` / `千树DMS` / 生产 API），文案同时要求 TestFlight 与 App Store 更新说明两节。

- App Store Connect 生产记录提前创建（Bundle ID `com.liguangda.qsdms`），确认名称 `千树DMS` 可用与商标无冲突。
- 提交审核前准备：隐私政策 URL、支持 URL、App Privacy 标签、`PrivacyInfo.xcprivacy`、iPhone 竖屏截图、审核演示账号、年龄分级、出口合规声明。
- 当前无 App 内注册；是否需要账号删除入口按 Apple 审核要求确认。
- 审核演示账号、隐私政策、支持 URL 由项目负责人（SilnoGM 本人）负责；演示账号使用最小权限并确保不暴露敏感数据。
- 提交 TestFlight 与 App Store 审核前，按第 9 节准备 `ios/release-notes/ios-vX.Y.Z.md` 的测试说明与更新说明。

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

## 9. 发布文案与更新提示规则

iOS 发布文案与 Web/Server 的 `release/notes/vX.Y.Z.md` 分开维护；两端版本线、页面范围和更新动作不同，不得互相照搬。

### 9.1 与 Web 文案的边界

| 项目 | Web / Server | iOS |
| --- | --- | --- |
| 版本线与标签 | `vX.Y.Z` | `ios-vX.Y.Z`（内测为 `ios-vX.Y.Z-Beta`，开发期为 `ios-v0.0.N`） |
| 用户文案文件 | `release/notes/vX.Y.Z.md` | `ios/release-notes/ios-vX.Y.Z.md`（内测同名 `ios-vX.Y.Z-Beta.md`） |
| 结构要求 | `本版影响角色：` 头行、四个固定分类、每条 `【角色】` 标签，由 `release:check` 强校验 | 按 TestFlight 测试说明、App Store 更新说明分节，不使用角色头行与四分类强校验 |
| 承载位置 | GitHub Release 正文、Web 更新弹窗、版本更新日志页、`release.json` / `release-notes.json` | TestFlight 测试说明、App Store 更新说明；App 内展示时使用 iOS 自己的文案来源 |
| 更新动作 | 旧页面轮询同源清单后刷新页面 | 通过 TestFlight 或 App Store 更新，后续由 `/api/mobile/app-config` 支持强制/软更新 |

- iOS 文案不写入 `release/notes/`，不进入 GitHub Release 正文，不进入六附件，也不受 `release:check` 的四分类与角色校验约束。
- iOS 不读取、不复用 Web 构建产物 `release.json`、`release-notes.json` 或版本更新日志页面的文案。
- Web 与 iOS 版本号不要求一一对应，同一功能在两端的上线时间可以不同。
- 两端只共享撰写原则和业务变更事实：使用用户能理解的语言、不写技术词汇与内部实现；具体措辞按各端入口和界面分别撰写，不要求逐字一致。

### 9.2 iOS 文案文件结构

每个 iOS 版本一个文件 `ios/release-notes/ios-vX.Y.Z.md`（内测为同名 `ios-vX.Y.Z-Beta.md`，如 `ios-v1.0.0-Beta.md`；开发期为 `ios-v0.x.y.md`，如 `ios-v0.0.1.md`、`ios-v0.1.0.md`），首个 iOS 版本文案落地时创建目录，按渠道分节：

```markdown
# ios-vX.Y.Z
# 内测 Tag 使用 # ios-vX.Y.Z-Beta

- 对应服务端契约：vA.B.C（契约未固定时写“未固定”，无变化时写“无变化”）
- 构建号：<CURRENT_PROJECT_VERSION>

## 测试说明（TestFlight）
测试范围、重点验证项与已知问题；开发期 0.0.x 必填，1.x 每次 TestFlight 分发同样填写。

## App Store 更新说明
面向终端用户的更新说明：本版在 iOS 上新增或优化了什么、修复了什么问题；1.0.0 起提交 App Store 时必填，0.0.x 不适用时可省略。

## 维护者记录
契约适配、功能开关、已知限制等仅供内部追溯的说明；可选。
```

- `测试说明（TestFlight）` 面向内部测试人员，可写测试范围、重点路径、已知问题与规避方式，供测试人员判断要验证什么；不得写入真实账号密码、令牌、内部地址或敏感业务数据。
- `App Store 更新说明` 面向终端用户与审核人员：只写 iOS App 内可感知的变化，使用日常业务语言，不写技术词汇、内部实现或 Web 管理端专属能力；篇幅符合 App Store Connect 字段限制。
- iOS 不使用 Web 的 `本版影响角色：` 头行、四个固定分类与 `【角色】` 标签强结构；测试说明按分节组织，App Store 更新说明写成简短条目或段落。
- 审核演示账号、隐私政策与支持 URL 在 App Store Connect 中维护，真实账号与密码不写入 `ios/release-notes/`。
- 若后续 App 内增加版本更新日志或软更新弹窗，其用户可见内容以 iOS 自己的文案来源为准，复用本节规则，不读取 Web 静态清单。

### 9.3 内容取舍

- 只写本版本 iOS App 实际提供且用户能感知的变化；不写规划中、本版本尚未提供或仅 Web 端可用的能力；Web 管理端的批量导入、权限矩阵、字典/编号维护、审计检索等重管理能力不写入 iOS 文案。
- iOS 原生问题（登录、性能、交互等）不写入 Web `release/notes/`；Web 专属改动也不写入 iOS 文案。
- 服务端共享业务规则变化同时影响两端时，分别按两端入口和表现改写；只影响一端时只写该端。
- 纯内部改动（重构、依赖升级、日志与配置调整）不写入面向用户的部分，必要时放 `维护者记录`。
- 已知问题写现象、影响范围与临时规避办法；不写未验证的承诺。

### 9.4 更新提示与发布门禁

- Web 的更新方式为页面轮询同源 `release.json` 后刷新页面，提示文案使用“立即刷新/稍后提醒”；iOS 更新只能通过 TestFlight 或 App Store 完成，App 内提示必须使用 iOS 动作语义（如“前往 App Store 更新”“请更新后继续使用”“稍后提醒”），不得复用 Web 的“立即刷新”。
- iOS 的更新检查与强制/软更新由后续 `/api/mobile/app-config` 提供最低支持版本、最新版本、功能开关与维护状态；强制更新通过 `minSupportedVersion` 控制，提示文案需区分强制更新与可选更新；该接口在移动鉴权评审后定义，当前尚未实现。
- 打 `ios-v*` Tag 前应提交对应 `ios/release-notes/<tag>.md`；`ios-release.yml` 的 `verify` Job 调用 `ios/Scripts/release-check.mjs` 校验 Tag 命名、`MARKETING_VERSION` 匹配去掉 `-Beta` 后的基础版本、文件存在非空与渠道必需小节（`-Beta`/0.x 的测试说明，无后缀 1.x+ 的测试说明与 App Store 更新说明）；校验失败时停止上传并保持安全失败。
- 现有 `release:check` 的用户文案校验只检查 `release/notes/vX.Y.Z.md`，不检查 `ios/release-notes/`；不要把 iOS 文案并入 Web 文案，也不要为 iOS 复用 Web 的四分类校验。

## 10. 当前待办与门禁

1. 移动 Bearer 鉴权已通过评审（2026-12-22）并随 v2.2.12 发布；iOS 契约已固定到 v2.2.13（无 API 变化），正在实施 iOS `ios-v0.0.1` 登录与鉴权基础。
2. `ios/` 工程骨架、XcodeGen 配置与 `ios.yml`：已落地。
3. `ios-release.yml` 已准备；App Store Connect API Key 与 GitHub Environment `ios-release` 已配置；首次 TestFlight 上传待 `ios-v0.0.1`。
4. `.test` App Store Connect 内测记录：已创建（`com.liguangda.qsdms.test`）；2026-12-31 已由 `千树DMS测试版` 更名为 `千树DMS内测版`。
5. 生产 App Store 记录 `千树DMS`（`com.liguangda.qsdms`，SKU `qsdms-ios-prod`）已于 2026-12-31 创建。
6. App Review 演示账号、隐私政策、支持 URL（负责人：项目负责人）。
7. `ios-v1.0.0` 基础功能范围定义（随开发进度）。
8. `ios-v0.0.1` 的 `Staging.xcconfig` 测试环境 API 地址与 `ios/release-notes/ios-v0.0.1.md` 已补齐；待模拟器/真机联调与 TestFlight 上传。
9. `ios-v1.0.0-Beta`（`MARKETING_VERSION = 1.0.0`，构建号 5）已于 2026-12-31 通过 `ios-release.yml` 上传 TestFlight；构建状态 VALID 并已加入内部测试组「内部测试」，后续修正版按 `ios-v1.0.1-Beta` 递增。
10. `ios-v1.0.0` 正式版（`MARKETING_VERSION = 1.0.0`，构建号 6）已于 2026-12-31 通过 `ios-release.yml` 以 Release 配置上传生产 App 记录 `千树DMS` 的 TestFlight；构建状态 VALID（版本 1.0.0）并归属内部测试组「千树文传-运营团队」；未提交 App Store 审核；该组当前尚无测试员，需要在 TestFlight 添加内部测试员。
