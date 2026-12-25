# 千树 DMS iOS 契约接入

| 项目 | 说明 |
| --- | --- |
| 状态 | 当前有效；已从 v2.2.13 固定真实移动契约 |
| 适用范围 | `ios/Contract/`、`ios/Packages/Networking/`、Server 契约变更 |
| 相关文档 | [iOS 架构](./iOS架构.md)、[iOS 开发规范](./iOS开发规范.md)、[移动端 Bearer 鉴权评审](./移动端Bearer鉴权评审.md)、[接口契约规范](../后端文档/接口契约规范.md) |

## 1. 契约真相源

- Server Controller、DTO 与 OpenAPI decorators 是接口定义真相源；`server/openapi/openapi.json` 是离线生成的机器契约。
- 仓库内已有两份当前快照：`server/openapi/openapi.json` 与 `web/openapi/openapi.json`，由根入口 `node --run contract:sync` 同步并保持字节一致。
- iOS 使用**第三份固定快照** `ios/Contract/openapi.json`，通过 `ios/Contract/version.txt` 记录其来源 `serverTag` 与 `sha256`。
- `Networking` 的 SPM 生成插件只接受 target 源码目录内的 OpenAPI 文件；`sync-contract.mjs` 从固定快照派生 `ios/Packages/Networking/Sources/Networking/openapi.json`：现有域按 tag（`mobile-auth` 鉴权 + `profile` 个人资料与头像 + `community` 社群信息流、详情、评论与发布/编辑/图片上传），首页四区块按 operationId 白名单（`announcements_active`、`sales_performance_targets_current`、`sales_performance_targets_self_update`、`sales_performance_targets_notice`、`sales_performance_targets_notice_acknowledge`、`sales_performance_leaderboard`、`sales_orders_calendar`）引入，避免把 `sales-orders` tag 的 44 个销售单操作全部带入生成客户端。`check-contract.mjs` 校验派生文件与固定快照一致，不手改派生文件。
- 生成器配置 `openapi-generator-config.yaml` 不再按 tag 二次过滤，派生契约就是唯一操作白名单；否则按 operationId 引入的首页操作会被 tag 过滤掉。
- iOS 只追已发布的 server tag，不追 `main` 上的未发布 WIP 契约；快照更新是显式动作，不在每次拉取后自动覆盖。

## 2. 当前状态与门禁

- 当前 Server 契约中，业务接口同时接受 Cookie Session（`WEB`）与移动端 Bearer（`MOBILE`）；Bearer 在小程序专用前缀 `/api/mp/*` 只接受 `MP` 会话。
- 移动端 Bearer 鉴权评审已通过（D1–D10），Server 实现已落在 `feat/mobile-auth`，接口为 `/api/mobile/auth/*`；评审与实现口径见 [移动端 Bearer 鉴权评审](./移动端Bearer鉴权评审.md)。
- 移动端 Bearer 鉴权已随 v2.2.12 发布；`ios/Contract/openapi.json` 已固定到 v2.2.13，正在实施 iOS `ios-v0.0.1` 真实登录基础。
- CI 的 Contract Job 运行 `node ios/Scripts/check-contract-compat.mjs`，校验当前 Server 契约相对 iOS 固定快照保持向后兼容。
- 已实现的安全边界：登录无 Cookie/CSRF 预登录例外；其余接口只接受无 Cookie 的 Bearer 或完整 CSRF 的 Cookie；Cookie→WEB、非 mp Bearer→MOBILE、`/api/mp/*`→MP，跨通道统一 401。

## 3. 固定与同步流程

生成新快照（需先有对应 server tag）：

```bash
node ios/Scripts/sync-contract.mjs --from-tag vX.Y.Z
```

脚本行为：

1. 通过 `git show vX.Y.Z:server/openapi/openapi.json` 读取该 Tag 的契约；
2. 校验 `info.version` 与 Tag 一致；
3. 写入 `ios/Contract/openapi.json` 与 `ios/Contract/version.txt`；
4. 从固定快照派生 `ios/Packages/Networking/Sources/Networking/openapi.json`（`mobile-auth` / `profile` / `community` tag + 首页 7 个 operationId 白名单），并同步 `ios/Config/Shared.xcconfig` 的 `CONTRACT_VERSION`；
5. 不修改 `server/`、`web/` 快照。

只读校验：

```bash
node ios/Scripts/check-contract.mjs
```

- 校验 `version.txt` 格式、快照 sha256、`info.version` 与 `serverTag` 一致，并校验 Networking 派生契约与固定快照一致、`Shared.xcconfig` 的 `CONTRACT_VERSION` 与 Tag 一致；
- 快照未固定时脚本会明确失败；CI 在 `ios/Contract/openapi.json` 存在时才执行该校验。
- 禁止手工编辑 `ios/Contract/openapi.json`；禁止手写或提交生成的客户端代码。

## 4. 客户端生成

- 使用 `swift-openapi-generator` 作为 SPM build plugin，从派生契约 `ios/Packages/Networking/Sources/Networking/openapi.json`（由 `ios/Contract/openapi.json` 固定快照派生）生成客户端；生成代码不进入 Git。
- `Package.resolved` 提交，锁定生成器与运行时版本。
- 生成客户端归属 `ios/Packages/Networking`；Domain 与 App 只依赖封装后的 Service。
- 如果全量契约生成导致编译过慢，再按 tag/业务域拆分生成目标；不要在客户端手写 DTO 绕过。
- 例外：`community_post_images_upload` 的生成 multipart 序列化会固定文件 part 的 `Content-Type: application/octet-stream`，而服务端按 part 声明 MIME 校验；iOS 在 Networking 层按同一契约手工构造 multipart（`mediaType` 在前、`file` 携带真实 MIME），仍解码生成的响应 DTO。

## 5. 契约变更规则

- **只做加法**：新增字段、新增端点、新增枚举值允许；删除、重命名、改类型、改可空性属于破坏性变更，默认阻断。
- 需要破坏性变更时：新字段/新端点并行，Server 双读双写，客户端迁移后再删除；保留窗口至少两个 iOS 小版本或 90 天（取更长者）。
- 枚举新增值：客户端必须容忍未知值；Swift 侧不能用穷举 enum 直接解码服务端枚举，使用 String + 领域值映射并走 fallback。
- 可空性：新增字段一律 optional 或有默认值；不要把已有非空字段改为可空。
- 鉴权、权限、默认值、状态机、幂等语义变化即使 OpenAPI diff 看不出来，也必须在 PR 与变更记录中说明。

PR 阶段：

1. Server PR 修改 Controller/DTO/decorator；
2. 运行 `node --run contract:sync` 更新 server/web 快照；
3. CI 校验契约一致性，并运行 `node ios/Scripts/check-contract-compat.mjs` 校验当前契约与 iOS 固定快照的向后兼容性；
4. PR 模板填写 API 变更说明；破坏性变更需单独审批；
5. 合并后按版本记录到 `release/api-changes/vX.Y.Z.md`（技术视角）。

iOS 适配阶段：

1. 更新 `ios/Contract/openapi.json` 与 `version.txt`；
2. 重新生成客户端并修复编译/测试；
3. 更新 Domain/Service 映射与契约测试；
4. 将对应服务端契约版本记录到 `ios/release-notes/ios-vX.Y.Z.md`（见 [iOS 发版与部署](./iOS发版与部署.md) 第 9 节）。

## 6. API 变更记录

技术变更记录位于 `release/api-changes/vX.Y.Z.md`，用于 iOS 滞后适配与跨端排查。模板：

```markdown
# API 变更 vX.Y.Z（相对 vX.Y.(Z-1)）

## 破坏性变更
- 无 / 列出

## 新增
- ...

## 调整
- ...

## 废弃
- ...

## 鉴权/权限变化
- ...

## 业务语义变化
- 默认值、状态机、幂等、通知副作用

## iOS 适配步骤
1. ...

## 验证要点
- ...
```

## 7. OpenAPI 质量要求

- 新增或修改的 operation 必须有 `summary` 与 `description`；DTO 字段必须有 `description`。
- 移动端使用的关键接口至少有请求/响应 example。
- 金额、权限、状态流转、分页、幂等字段必须说明单位与取值。
- 现有契约的人读信息覆盖不均；移动端涉及的接口优先补齐，不要求一次性全量重写。
- 公开接口的 `summary`、`description`、`example` 属于契约文档，不重复堆进代码注释。

## 8. 数据规则

- 金额：服务端以 string 传输，iOS 解析为 `Decimal`，禁止 Double；币种按 `TWD/MYR/CNY` 处理，不自行换算。
- 时间：ISO 8601；展示按业务时区，当前服务端口径 `Asia/Shanghai`。
- 分页：沿用服务端分页契约；长列表按接口能力选择 offset 或 cursor，不假设 pagesize 无上限。
- 幂等：创建/付款/收款等写操作使用服务端幂等键；重试与离线队列必须复用同一幂等键。
- 敏感字段：日志、崩溃信息与本地缓存不得输出金额、客户信息、令牌或完整请求体。

## 9. 禁止事项

- 禁止让 iOS 读取 `server/` 或 `web/` 源码来推断接口。
- 禁止用桌面 HTML API 快照作为开发真相源。
- 禁止手工修改 `server/openapi/openapi.json`、`web/openapi/openapi.json`、`ios/Contract/openapi.json` 或生成的客户端。
- 禁止在契约未更新时先写依赖新字段的客户端代码。
- 禁止绕过根 `contract:sync` 分别维护多份当前快照。
