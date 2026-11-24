# 小程序首阶段任务与验收

## 基线

| 项 | 值 |
| --- | --- |
| 基线提交 | `main` @ `90f93253`（v1.7.0） |
| 工作树 | `.worktrees/mp-auth` |
| 分支 | `feat/mp-auth` |
| 首阶段终点 | `0.0.1` 体验版跑通登录链路，**不提交审核** |

## 任务拆分

### T0 环境准备（0.5 天）

- 复制主工作树的 `server/.env` 到本工作树（该文件不入库），修改两处：
  - `DATABASE_URL` 指向独立库 `qianshu_dms_mp`；
  - `PORT=3100`，避免与主工作树冲突。
- 建库并迁移：`createdb qianshu_dms_mp` + `pnpm -C server exec prisma migrate deploy`。
- 安装与初始化：`pnpm -C server install`、`pnpm -C server build`、`pnpm -C server seed:run`、`pnpm -C server auth:bootstrap-admin`。
- 在 `server/.env` 配 `MP_APP_ID` / `MP_APP_SECRET`，用开发者工具取一个真实 `code` 验证 `code2session` 可通。
- 跑一遍认证相关测试，记录基线结果。

> 必须使用独立数据库：本工作树的迁移目录基于 `main`，与主工作树当前分支的迁移历史不同，共用一个库会触发漂移。

### T1 迁移与模型（1.5 天）

- 按 [数据模型](./data-model.md) 修改 `schema.prisma` 并新增迁移 `20261124090000_mp_identity_and_channel`。
- `pnpm -C server prisma:generate`；`prisma migrate deploy` 应用到 `qianshu_dms_mp`。
- 在 `docs/后端文档/数据库迁移规范.md` 补迁移记录。
- 验证：`prisma migrate status` 为最新；`prisma validate` 通过。

### T2 认证拆分（2.5 天）

- `AuthService` 拆出 `authenticateCredentials()` 与 `issueSessionInTransaction()`；`login()` 行为与错误码保持不变。
- 新增 `loginWithBoundIdentity()`。
- `AuthenticatedSession`、`RequestAuthContext` 增加 `channel`。
- `AuthSessionService.createInTransaction` 接受 `channel` 与 `mpIdentityId`。
- `AuthModule` 导出 `AuthService`。
- 验证：现有认证单测与 e2e 全绿（限流、禁用、改密、logout-all、并发）；新增针对 channel 的用例。

### T3 微信客户端（1.5 天）

- 新增注入式 `fetch` 的 `code2session` 客户端：固定 host、10 秒超时、错误分类、禁止记录含 secret 的 URL。
- 单测覆盖：成功、`40029` code 失效、`40163` code 已用、网络超时、响应缺 `openid`。

### T4 小程序认证接口（2.5 天）

- 新增 `modules/mp-auth`：controller、service、DTO。
- 实现 [接口契约](./api.md) 的 6 个接口。
- 绑定的三个分支、上限 3、按绑定撤销会话、`lastLoginAt` 更新、审计写入一并完成。
- 验证：接口单测 + e2e；绑定与会话同事务，失败不留下孤立会话。

### T5 通道边界（2 天）

- `isMpRoute()` 共享判定；`MpAuthenticationGuard` 注册为全局 Guard，只处理 `/api/mp/` 前缀。
- `AuthenticationGuard` 对 mp 前缀放行；`CsrfProtectionGuard` 加「前缀 + 无 Cookie + 有 Authorization」三条同时满足的窄例外。
- 测试矩阵：
  - Bearer 打 Web 路由 → 401；
  - 带 Cookie 打 mp 路由 → 403/401；
  - `channel = WEB` 的 token 当 Bearer → 401；
  - 大小写/编码变体 → 拒绝（fail-closed）。

### T6 契约扩展（2 天）

- 新 scheme `bearerSession`；`ApiApplicationContract` 增加 `auth?: 'cookie' | 'bearer'`。
- 校验不变量：`auth: 'bearer'` 必须 `session: 'required'` 且 `csrf: false`；只有显式 bearer 才输出该字段。
- 重新生成 `server/openapi/openapi.json`，执行 `contract:sync` 同步到 Web。
- 验证：契约校验与新增的正反用例通过；既有 operation 的 `x-qianshu-contract` 字节不变。

### T7 审计通道与 Web 列（1 天）

- 登录/登出审计写入 `client_channel`；新增 `MP_IDENTITY_BOUND` / `MP_IDENTITY_UNBOUND`。
- Web 审计列表增加「来源通道」列；三语文案原位置插入。
- 验证：同一账号分别从 Web 与小程序登录，审计分别显示 `WEB` / `MP`。

### T8 CLI 重置（0.5 天）

```bash
pnpm -C server mp-identity:list  -- --username <name>
pnpm -C server mp-identity:reset -- --binding-id <uuid> --apply
pnpm -C server mp-identity:reset -- --username <name> --all --apply
pnpm -C server mp-identity:reset -- --openid <openid> --apply
```

- 默认 dry-run；`--all` 必须显式给出；输出脱敏 `openid`。
- 复用 `MpIdentityAdminService`，第二阶段的后台页共用同一服务。

### T9 小程序页面壳与登录（9–10 天，可与 T2 之后并行）

- 工程：原生 + TypeScript + TDesign；`project.config.json`、`pnpm-workspace.yaml`（`nodeLinker: hoisted`，pnpm 11 的配置位置）、TS 配置。
- `project.config.json` 的 `miniprogramNpmDistDir` 必须指向 `./src/`：构建 npm 的产物要落在 `src/miniprogram_npm`，落在项目根会导致编译报「组件未找到」。
- 请求层：Bearer 注入、401 静默重登一次、错误码中文映射、超时。
- 页面：登录/绑定（单页双态）、首页壳、我的（绑定列表 + 逐条解绑 + 版本号）。
- 基址：`envVersion === 'develop'` 用 `http://127.0.0.1:3100/api`，否则 `https://dms.qianshu.ltd/api`。
- 验证：开发者工具与真机各跑一遍；杀进程后免密进入。

### T10 工程与 CI（1.5 天）

- `mp/` 增加 `typecheck` / `check`；根 `scripts/check.mjs` 与 `ci.yml` 增加 `mp-check-build` Job，并同步 `scripts/ci-workflows.test.mjs`。
- 新增 `mp-upload` Job：`workflow_dispatch` 输入 `version`，校验 `mp/release-notes/<version>.md` 存在，绑定 `mp-upload` Environment 手动审批。
- `mp/package.json` 固定 `0.0.0`；确认 `scripts/release-version.mjs` 的 `productFiles` 不包含它。
- 文档：组织方案改为三个依赖域；契约规范补 Bearer 与小程序通道。

### T11 上传与验收（0.5 天）

- 上传 `0.0.1`、设为体验版、按 DoD 逐条走一遍。
- **不提交审核**。

## 验收标准（DoD）

### 登录与绑定

1. 首次进入 → 输工号密码 → 绑定 → 杀进程重进 → 免密进入首页。
2. 同一账号绑定第二个微信：切换微信账号后打开小程序，走同一绑定流程，成功后两条绑定并存。
3. 绑定第三个微信返回 `409 MP_BINDING_LIMIT_REACHED`。
4. 「我的」显示绑定列表，当前绑定有标记；移除一个微信后，另一个仍可正常登录。
5. 移除当前绑定后，当前客户端回到登录页。
6. 管理员重置密码后，该用户全部小程序绑定被清除，两个微信都需要重新绑定。
7. 本人改密码后，绑定保留，两个微信仍可免密登录（预期行为）。

### 认证与会话

8. 令牌过期 → 静默重登一次成功。
9. 账号被禁用 → 下一次请求 401，回到登录页并提示。
10. `mustChangePassword` 账号 → 提示先去电脑端改密。

### 通道与契约

11. Bearer 打任意 Web 路由 → 401；带 Cookie 打 `/api/mp/*` → 403/401；`WEB` 会话当 Bearer → 401；路径变体 → 拒绝。
12. 现有认证与契约测试全绿；契约快照已同步；结构性测试确认 `mp-*` 适配层无 Prisma。

### 审计与发布

13. 审计列表能看到 `MP` 来源的登录/绑定/解绑，Web 登录仍是 `WEB`。
14. `0.0.1` 已上传并设为体验版；**未提交审核**。

## 版本与文案规则（方案 A）

- 版本号真相源是 CI 输入；上传前必须存在 `mp/release-notes/<version>.md`。
- `mp/package.json` 固定 `0.0.0`，不进入产品版本校验。
- 上传描述：`<version> | <范围> | <短SHA>`，不放测试账号。
- 提审备注：内部使用说明 + 测试账号 + 操作路径 + 隐私说明；每次提审重新复制。
- 员工可见说明：固定四小节（功能新增 / 功能优化 / 缺陷修复 / 已知问题），每条带【角色】，不写技术词、路径、提交号。
- 服务端先上、小程序后上；服务端对 `/api/mp/*` 只加不改。

## 验证命令

```bash
# 服务端
pnpm -C server check
pnpm -C server test:e2e          # 需要可用的 PostgreSQL

# 契约
node ./scripts/contract-check.mjs
node ./scripts/contract-sync.mjs

# Web（改到审计列或绑定页时）
pnpm -C web check

# 小程序（脚手架完成后）
pnpm -C mp check
```

## 风险

1. `AuthService` 拆分是安全关键路径，改动前后都必须有完整的认证 e2e 对比。
2. 契约工具新增字段要有正反用例，避免把 `bearerSession` 变成可被误用的宽通道。
3. 多绑定放大免密凭证面：上限、每次验密码、可自查列表、审计四者缺一不可。
4. 适配层一旦写入业务分支或直接查库，专用接口就会退化成第二套业务真相。
5. 首阶段没有业务功能，任何提审尝试都应被验收项显式拦住。
