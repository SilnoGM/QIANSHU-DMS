# 千树 DMS 移动端 Bearer 鉴权评审

| 项目 | 说明 |
| --- | --- |
| 状态 | **已评审通过并完成 Server 实现（2026-12-22，`feat/mobile-auth`）**；Android/iOS 客户端尚未开始 |
| 日期 | 2026-12-22 |
| 适用范围 | Server 移动端 Bearer 会话、Guard / CSRF / 审计 / OpenAPI 契约，以及 iOS `ios-v0.0.1` 登录与鉴权 |
| 相关文档 | [iOS 架构](./iOS架构.md)、[iOS 契约接入](./iOS契约接入.md)、[iOS 发版与部署](./iOS发版与部署.md)、[用户认证与权限体系设计](../全局文档/用户认证与权限体系设计.md)、[接口契约规范](../后端文档/接口契约规范.md) |

## 1. 评审结论摘要（建议方案）

建议 **复用现有 `AuthSession` 会话体系，不做独立 JWT/Refresh Token 体系**：

1. **凭证**：复用 `SessionTokenProvider` 的 opaque token（`uuid.secret`），数据库只存 `tokenHash`；移动端使用 `Authorization: Bearer <token>`，不接收也不下发 Cookie。
2. **通道**：新增 `AuthChannel.MOBILE`，移动端登录创建 `channel=MOBILE` 的 `AuthSession`；不新增 Session 表。复用现有 48 小时 idle / 30 天绝对过期、实时 `authVersion` 校验、登出、全设备登出、改密轮换、登录限流与审计。
3. **无 Refresh**：`v0.0.1` 不提供 `/refresh`；每个有效请求按现有规则延长 idle，超过 48 小时空闲或 30 天绝对期限后返回 401，由 App 回到登录页。若后续需要长期静默登录，再单独评审 access + refresh 方案。
4. **接口面**：移动端鉴权生命周期放在 `/api/mobile/auth/*`；业务接口继续使用现有 `/api/*`，由全局认证 Guard 在“无 Cookie + 合法 Bearer”时接受 `MOBILE` 会话，不复制一套 BFF 接口。
5. **CSRF**：保持 Cookie 请求的完整 CSRF 校验；仅对“无 Session Cookie + Bearer”与“无 Cookie 的 `/api/mobile/auth/login`”放行，且要求 `Sec-Fetch-Site` 不为 `cross-site`；Bearer 令牌仍由认证 Guard 在后续校验。
6. **通道隔离**：Cookie 只接受 `WEB` 会话；非小程序 Bearer 只接受 `MOBILE` 会话；`/api/mp/*` 只接受 `MP` 会话；跨通道令牌一律返回 401。
7. **设备管理**：`v0.0.1` 不新增 `mobile_devices` 表，不提供按设备列表/踢出；以 `logout`（当前会话）、`logout-all`（该用户全部会话）和改密/禁用账号强制失效覆盖。按设备管理作为后续增量。
8. **改密换票**：移动端改密复用 `PasswordChangeService`，新会话保持 `MOBILE` 通道并返回新 token；旧 token 立即失效；Web 行为不变。
9. **审计**：复用 `AuthChannel` 作为审计的 `client_channel`，新增 `MOBILE` 枚举值；登录成功/失败、登出、全设备登出、改密审计记录通道为 `MOBILE`；审计页新增中文展示名。
10. **契约**：新增移动端鉴权 DTO/接口加入 OpenAPI；`bearerSession` security scheme 复用，不新增第二套 Bearer scheme。

以上方案在本评审通过前只作为建议，不写 Server 代码、不实现 iOS 真实登录。

## 2. 现状事实（代码核对）

| 项目 | 当前实现 |
| --- | --- |
| Web 会话 | Cookie `__Host-qianshu_session`，HttpOnly / Secure / SameSite=Strict；`AuthSession.channel = WEB` |
| 会话模型 | `AuthSession`：`id`（selector）、`tokenHash`、`authVersion`、`createdAt`、`lastActivityAt`、`idleExpiresAt`（48h）、`absoluteExpiresAt`（30d）、`revokedAt/revokedReason`、`channel`、`mpIdentityId` |
| 小程序 | `/api/mp/*` 使用 Bearer；`MpAuthenticationGuard` 只处理该前缀，并要求 `session.channel = MP` |
| 全局 Guard 顺序 | `CsrfProtectionGuard` → `AuthenticationGuard` → `MpAuthenticationGuard` → `PasswordChangeRequiredGuard` → `PermissionGuard` |
| Cookie 认证 | `AuthenticationGuard` 只读取 Cookie；对 `/api/mp/*` 跳过；当前未按通道限制 Cookie 会话 |
| CSRF | `CsrfProtectionGuard` 对写请求要求 `Origin`、`X-Qianshu-CSRF: 1`、JSON/multipart、非 cross-site；唯一例外是 `/api/mp/` 无 Cookie 且 Bearer 或预登录 login/bind |
| 登录 | `POST /api/auth/login` 固定签发 `channel=WEB` 并设置 Cookie；使用 `AuthRateLimit` 的 username/IP 双桶限流；`AuthService.issueSessionInTransaction` 已支持传入 `channel` |
| 改密 | `PasswordChangeService` 吊销该用户全部 Session，创建新 Session（当前默认 `WEB`），Web Controller 将新 token 写入 Cookie |
| 登出 | `POST /api/auth/logout` 为 OptionalSession，幂等；`POST /api/auth/logout-all` 吊销全部并递增 `authVersion`；Web Controller 清理 Cookie |
| 权限 | `PermissionGuard` 每次请求读取 PostgreSQL 实时权限；`AuthContextDto` 返回 user / permissions / session（不含 token） |
| 审计 | `AuditEvent.clientChannel` 复用 `AuthChannel` 枚举；当前只有 `WEB`、`MP`；审计页 `formatAuditChannel` 只映射 Web / 小程序 |
| 迁移 | `20261130110000_mp_identity_and_channel` 创建 `auth_channel` 枚举（WEB, MP）；新增枚举值需独立迁移并登记迁移基线 |

## 3. 目标与非目标

### 3.1 `ios-v0.0.1` 目标

- 用户名/密码登录，复用现有账号、密码策略、Argon2 容量队列、登录限流与锁定逻辑（`AuthRateLimit`）。
- 返回 Bearer token、当前用户、实时权限、Session 时间信息。
- 支持获取当前用户与权限、当前会话登出、全部会话登出、修改密码（含 `mustChangePassword`）。
- 业务接口（销售、采购、财务、开票、看机等现有 `/api/*`）可直接用 Bearer 调用，由现有权限 Guard 与 DataScope 实时判定。
- 移动端与 Web/小程序会话通道隔离；审计可区分 `MOBILE`。
- App 端 Keychain 存储、401 处理、无 Cookie 依赖。

### 3.2 非目标

- 不自助注册，不做注册/邀请/找回密码流程（账号继续由管理员创建和重置）。
- 不做 SSO、微信/Apple 第三方登录、生物识别服务端认证。
- `v0.0.1` 不做 access/refresh 双令牌、不做刷新令牌轮换/重放检测。
- `v0.0.1` 不做独立设备表、设备列表、按设备踢出。
- 不做 APNs 推送、离线缓存、Android 客户端。
- 不改变 Web 的 Cookie、CSRF、登录/登出/改密路径与响应语义。

## 4. 威胁模型与安全边界

| 威胁 | 处理 |
| --- | --- |
| Bearer 令牌泄露/重放 | Keychain 存储、不写日志/URL/崩溃信息；HTTPS；支持 logout-all、改密、禁用账号立即失效；不引入长效 refresh token |
| 跨通道令牌混用（Web Cookie token 当 Bearer、MP token 调业务接口、Mobile token 调小程序） | Guard 强制通道隔离：Cookie→WEB，非 mp Bearer→MOBILE，`/api/mp/*`→MP；跨通道统一 401 |
| CSRF 借道 Bearer 例外 | 仅无 Session Cookie + Bearer 时放行；带 Cookie 请求仍完整 CSRF；Bearer 由认证 Guard 校验；拒绝 cross-site Fetch Metadata；不启用 CORS |
| 登录 CSRF/预登录绕过 | 仅精确路径 `/api/mobile/auth/login`、无 Cookie、非 cross-site 放行；登录不设置 Cookie、不读取现有会话 |
| 暴力破解/撞库 | 复用 `LOGIN_USERNAME` / `LOGIN_IP` 双桶限流与审计；失败统一 `INVALID_CREDENTIALS`；Argon2 容量队列共享 |
| 凭证错误信息泄露 | 统一错误码/文案；不暴露用户是否存在、令牌过期原因、通道不匹配原因 |
| 令牌被日志/监控采集 | 响应 `Cache-Control: private, no-store`；不记录 Authorization、token、Cookie；审计只记 channel/user/session id（Session id 是否进入审计按现有策略） |
| `mustChangePassword` 被绕过 | 复用 `PasswordChangeRequiredGuard`；移动端仅放行 me / password change / logout / logout-all；业务接口返回 `PASSWORD_CHANGE_REQUIRED` |
| 权限变更滞后 | 复用实时 `AccessControlService` 读库，不缓存权限；认证 Guard 每次验证 Session |
| 公共 NAT 下 IP 限流误伤 | 复用现有 IP 桶；上线后观察 429 分布；如误伤改为独立移动 IP scope 或提高阈值（评审项 D9） |
| 服务器回滚后旧代码读 `MOBILE` 枚举 | 迁移与回滚窗口见第 5.7 节；回滚前撤销 MOBILE 会话并评估旧版本读取枚举的风险 |

## 5. 详细设计

### 5.1 Token 与会话

- Token 值 = `SessionTokenProvider.generate()` 生成的 `uuid.secret`；不引入 JWT、不新增签名密钥。
- 登录创建 `AuthSession`：`channel = MOBILE`；TTL 沿用 48h idle / 30d absolute。
- Token 只出现在登录成功与改密成功的响应体中；`/me`、业务响应、日志、审计不返回 token。
- Session 过期、撤销、用户禁用、`authVersion` 不匹配、密码重置/修改后，认证一律返回 401 `AUTHENTICATION_REQUIRED`。
- 不提供 `/refresh`；`/me` 成功请求会按现有 5 分钟 touch 规则延长 idle。
- 同一用户可在多台设备/多次登录产生多个 MOBILE Session；`logout` 只撤销当前 Session，`logout-all` 撤销该用户全部 Session（含 Web/MP）。

### 5.2 通道隔离与 Guard 变更

当前 `AuthChannel` 只有 `WEB` / `MP`；新增 `MOBILE`。认证 Guard 建议改为：

```text
if isMpRequest:
  AuthenticationGuard 跳过（保持现状，交给 MpAuthenticationGuard，要求 channel=MP）

if public:
  跳过

cookieToken = Cookie 中的 session token
if cookieToken 存在:
  只走 Cookie 认证；要求 session.channel = WEB
  optional 路由使用 validateWithoutTouch
  失败/通道不符 → 401（optional 视为匿名）
else if Authorization 匹配 Bearer:
  解析 Bearer token；走 AuthSessionService.authenticate/validateWithoutTouch
  要求 session.channel = MOBILE
  失败/通道不符 → 401（optional 视为匿名）
else:
  无凭证 → 401（optional 视为匿名）
```

规则：

- **Cookie 优先**：同时带 Cookie 与 Bearer 时只按 Cookie 处理，不自动回退 Bearer；带 Cookie 的请求必须走完整 CSRF。
- **通道唯一**：Cookie 路径要求 `WEB`（建议同时收紧现有实现）；移动端 Bearer 要求 `MOBILE`；`/api/mp/*` 维持 `MP`。同一 token 不能跨通道使用。
- **移动端鉴权命名空间**：`/api/mobile/auth/*` 的受保护接口要求 `channel = MOBILE`；Web Cookie 会话即使带 CSRF 也不得通过这些接口获取移动 token（避免改密接口返回 token 被 Web 通道复用）。
- 不新增全局 Guard 的 App 级顺序；可新增 `mobile-auth` 模块/控制器，必要时使用控制器级校验或轻量 Guard 限定通道。
- `MpAuthenticationGuard` 不改；`PermissionGuard`、`PasswordChangeRequiredGuard` 不改（只补移动端路由的 metadata）。

### 5.3 CSRF 例外算法

`CsrfProtectionGuard` 只处理非安全方法。建议顺序：

```text
1. 方法为 GET/HEAD → 通过
2. 若 Cookie 中存在 Session cookie（无论是否有效）→ 绝不走 Bearer/预登录例外；执行完整 CSRF
3. 若为 mp 无 Cookie 请求且（预登录 login/bind 或 Bearer）→ 保持现有例外
4. 若为精确路径 /api/mobile/auth/login 且无 Cookie 且 Sec-Fetch-Site 不为 cross-site → 放行预登录
5. 若无 Cookie 且 Authorization 匹配 Bearer 且 Sec-Fetch-Site 不为 cross-site → 放行（令牌真伪由 AuthenticationGuard 校验）
6. 其余 → 完整 CSRF 校验（Origin、X-Qianshu-CSRF、JSON/multipart、非 cross-site）
```

说明：

- 第 5 步只绕过来源/CSRF 检查，不绕过认证；无效 Bearer 在认证 Guard 返回 401。
- 浏览器跨站请求无法在无 CORS 情况下自动携带 `Authorization`；仍拒绝 `Sec-Fetch-Site: cross-site` 作为纵深防御。
- `/api/mobile/auth/login` 精确匹配，不做 URL 解码、不接受子路径；带任何 Session Cookie 时回到完整 CSRF。
- 现有小程序例外与 Web 流程不得回归；新增/调整测试覆盖。

### 5.4 接口面

| 方法与路径 | 认证 | Session | CSRF | 成功响应 | 关键错误 |
| --- | --- | --- | --- | --- | --- |
| `POST /api/mobile/auth/login` | Public | 无 | 预登录例外（无 Cookie） | 200 `MobileAuthSessionDto` | 400/401 `INVALID_CREDENTIALS`/409 `AUTH_STATE_CHANGED`/429/503 |
| `GET /api/mobile/auth/me` | Bearer | Required | 自动（GET） | 200 `AuthContextDto` | 401/503 |
| `POST /api/mobile/auth/logout` | Bearer | Required | Bearer 例外 | 204 | 401/503 |
| `POST /api/mobile/auth/logout-all` | Bearer | Required | Bearer 例外 | 204 | 401/409 `AUTH_STATE_CHANGED`/503 |
| `POST /api/mobile/auth/password/change` | Bearer | Required（允许 `mustChangePassword`） | Bearer 例外 | 200 `MobileAuthSessionDto`（新 token） | 401/409/422 `CURRENT_PASSWORD_INVALID`/`PASSWORD_MUST_DIFFER`/`PASSWORD_POLICY_VIOLATION`/429/503 |

- **不提供** `/refresh`、设备列表/按设备撤销接口（v0.0.1）；`logout-all` 撤销全部通道会话。
- 登录请求复用 `LoginRequestDto`（`username`、`password`）；改密请求复用 `ChangePasswordRequestDto`；`mustChangePassword` 时 `currentPassword` 可省略的现有语义不变。
- 响应 DTO：

```json
{
  "token": "<opaque-session-token>",
  "tokenType": "Bearer",
  "user": {
    "id": "<uuid>",
    "username": "example_user",
    "displayName": "示例名称",
    "mustChangePassword": false
  },
  "permissions": ["sales-orders:read"],
  "session": {
    "createdAt": "2026-12-22T00:00:00.000Z",
    "lastActivityAt": "2026-12-22T00:00:00.000Z",
    "idleExpiresAt": "2026-12-24T00:00:00.000Z",
    "absoluteExpiresAt": "2027-01-21T00:00:00.000Z"
  }
}
```

- `GET /api/mobile/auth/me` 返回与现有 `GET /api/auth/me` 相同的 `AuthContextDto`；不返回 token。
- 所有响应 `Cache-Control: private, no-store`；不设置 `Set-Cookie`。
- 登录失败统一 `401 INVALID_CREDENTIALS`，不区分用户名不存在/密码错误/账号禁用。

### 5.5 服务复用与代码影响面

| 现有组件 | 建议改动 |
| --- | --- |
| `AuthChannel`（Prisma enum / DB） | 新增 `MOBILE`；需独立 migration（`ALTER TYPE ... ADD VALUE`）并登记迁移基线 |
| `AuthService` | 增加移动端登录入口（如 `loginMobile`）复用 `authenticateCredentials` + 事务内 `issueSessionInTransaction({channel:'MOBILE'})`；不调用 `assertBrowserIsAnonymous`；登录失败审计带上 channel |
| `AuthService.authenticateCredentials` / `recordInvalidCredentials` | 增加可选 channel 参数，移动端失败登录审计记为 `MOBILE`；保持 Web/MP 既有调用兼容 |
| `AuthSessionService` | 不改核心逻辑；`createInTransaction` 已支持 `channel`；`validateToken` 已返回 channel |
| `PasswordChangeService` | 复用 `input.auth.channel`（Web=WEB，移动=MOBILE）；轮换新 Session 保持通道；审计写入 `clientChannel`；移动 Controller 从 `LoginResult` 返回新 token |
| `LogoutService` | 复用；移动 Controller 不清理 Cookie，返回 204；`logout` required、`logout-all` required（Bearer 契约要求 required Session） |
| `AuthContextService` | 移动 me 复用 `AuthContextDto`；移动登录/改密在响应外层附加 token（不进入 Web `AuthContextDto`）；需从 `AuthModule` 导出 `AuthContextService` |
| `mobile-auth` 模块 | 新增 Controller/Service（可参考 `mp-auth` 结构）；`AuthModule` 需导出 `PasswordChangeService` 或提供移动端专用封装 |
| `AuthenticationGuard` | 增加 Bearer 解析、通道校验、Cookie 优先规则；`/api/mp/` 跳过逻辑不变 |
| `CsrfProtectionGuard` | 按 5.3 增加无 Cookie Bearer 与移动登录预登录例外；保持 Cookie 完整校验 |
| 路由辅助 | 新增移动登录预登录路径精确判定（可扩展 `mp-route.ts` 为通用 route helper 或新增 `mobile-route.ts`） |
| 审计 DTO / Web 审计页 | `auth-channel` 枚举描述加入 `MOBILE`；`formatAuditChannel` 增加 `MOBILE` 中文标签（如“iOS App”或“移动端”，评审项 D8） |
| OpenAPI / 契约 | 新接口使用 `@ApiApplicationContract`（summary/description/example，`auth: 'bearer'`，`csrf: false` 或按装饰器规则），同步 server/web snapshot 与 Web types；`ios/Contract` 在实现后固定 |
| 测试 | 认证 Guard、CSRF Guard、AuthService、PasswordChangeService、LogoutService、审计 DTO/Web 展示、OpenAPI 契约与 e2e 全量补测 |

注意：

- `AuthContextDto` 明确不包含 token；移动登录响应应使用独立 DTO（如 `MobileAuthSessionDto`），避免把 token 带入 Web 契约。
- `AuthModule` 当前未导出 `AuthContextService` / `PasswordChangeService`，新增移动模块前需补充 exports，或把移动 Controller 放进 AuthModule（二选一，建议独立 `mobile-auth` 模块 + 补充 exports）。
- `AuthController` 现有 `login`/`password/change` 保持 Web Cookie 行为；不要复用其 Set-Cookie 逻辑给移动端。
- `AuthService.login` 的 `ALREADY_AUTHENTICATED` 是浏览器既有会话保护，移动端登录不适用；移动端允许多设备重复登录。
- `AuthSession` 现有 `channel` 默认 WEB；新增枚举值不改变历史数据。

### 5.6 审计与可观测

- 复用事件：`AUTH_LOGIN_SUCCEEDED`、`AUTH_LOGIN_FAILED`、`AUTH_LOGOUT`、`AUTH_LOGOUT_ALL`（按现有枚举）、`USER_PASSWORD_CHANGED`；`clientChannel` 记 `MOBILE`。
- 不记录 token、密码、完整 Authorization Header、请求体；不记录 session secret。
- 指标沿用认证指标：登录成功/失败、Session 创建/撤销；如需按通道拆分，后续再评估，不在 v0.0.1 引入高基数标签。
- 登录失败审计需传 channel；否则默认会落到 `WEB`，需在实现时修正。

### 5.7 迁移、部署与回滚

1. 迁移：`auth_channel` 枚举新增 `MOBILE`；PostgreSQL `ALTER TYPE ... ADD VALUE` 按现有规范拆独立迁移，登记迁移基线与空白库自检。
2. 部署顺序：迁移 → Server（支持 `MOBILE`）→ Web（审计标签/契约）→ iOS `v0.0.1`。迁移必须先于 Server 发布。
3. 旧 Web/MP 行为不受影响；新增枚举值不改变默认值或历史行。
4. 回滚风险：旧版本 Prisma client 不知道 `MOBILE` 枚举值，若存在 `MOBILE` 会话或审计行，旧版本读取可能失败。移动端仅内部 TestFlight 期间，若必须回滚 Server，先通过受控 SQL 撤销/清理 `MOBILE` 会话并评估审计行，或保留支持 `MOBILE` 的 Server 版本；不得把回滚当作零成本操作。
5. 鉴权评审通过前不创建迁移、不实现接口；通过后按上述顺序拆分提交。

### 5.8 OpenAPI 与 iOS 契约

- 新接口必须补齐 `summary`、`description`、安全要求与示例；`token` 示例使用占位符，不写真实值。
- `bearerSession` security scheme 复用；需更新其描述，说明同时服务 `/api/mp/*` 与移动端，通道由 Server 隔离。
- iOS 固定契约在实现完成后按 `ios/Contract` 流程从 server Tag 同步；`ios-v0.0.1` 只依赖本评审通过的接口。
- `X-Client-Version` / `X-Client-Platform` / `X-Contract-Version` 可在后续版本引入；`v0.0.1` 不强制，但建议客户端在请求头预留，服务端不解析也不影响。

### 5.9 iOS 客户端要求

- Token 存 Keychain；建议 `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`，禁止 iCloud 同步；不得写 UserDefaults、日志、崩溃信息、URL。
- 禁用 URLSession Cookie 存储（`httpShouldSetCookies = false`、使用独立 `HTTPCookieStorage` 或 nil），避免与 Web Cookie 语义混淆。
- 请求统一带 `Authorization: Bearer <token>`；401 清除 token 并回到登录页；403 `PASSWORD_CHANGE_REQUIRED` 进入强制改密；429/503 展示可重试提示。
- 启动/前台通过 `/api/mobile/auth/me` 校验本地 token；密码修改成功用响应新 token 替换 Keychain；登出无论 API 结果如何先清本地 token。
- 不实现 WebView 登录；不使用 Cookie/CSRF Header 作为认证手段；不记录敏感请求体。
- 生物识别可作本地门禁，不改变服务端会话；后续再评估。

### 5.10 测试与验收计划

**Server 单元/集成：**

- 登录成功：channel=MOBILE；返回 token；`me` 返回 user/permissions/session；业务接口可调用；权限按实时 DB；`mustChangePassword` 拦截业务但放行 me/password change/logout。
- 失败：密码错误/禁用用户/未知用户统一 401；限流 429；Argon2 容量 503。
- 会话生命周期：idle/absolute 过期 401；logout 只撤销当前；logout-all 撤销全部通道；管理员禁用/密码重置后旧 token 401；`authVersion` 变化后 401。
- 改密：Mobile 改密后旧 token 全部失效、新 token `MOBILE` 且可用；Web 改密仍返回 Cookie 语义。
- 通道隔离：WEB token 当 Bearer、MP token 调业务接口、MOBILE token 当 Cookie、MOBILE token 调 `/api/mp/*` 全部拒绝。
- CSRF：带 Cookie + Bearer 写请求仍校验 CSRF；无 Cookie + 有效/无效 Bearer 的写请求；`/api/mobile/auth/login` 无 Cookie 放行、带 Cookie 不接受预登录例外；cross-site 拒绝；现有 Web/MP CSRF 回归。
- 审计：成功/失败登录、登出、全设备登出、改密的 `client_channel` 为 MOBILE；审计查询/Web 展示中文标签；OpenAPI 枚举/描述同步。

**联调/E2E：**

- 测试环境：iOS 登录 → me → 任意只读业务接口 → 登出 → 401；改密 → 旧 token 401 / 新 token 成功；`logout-all` 使 Web 会话失效（如预期）。
- 契约：`contract:sync`/`contract:check`、OpenAPI 文档质量门禁、Web 生成类型；iOS 固定契约与生成客户端编译。

## 6. 待拍板决策

| 编号 | 决策 | 推荐 | 备选/影响 |
| --- | --- | --- | --- |
| D1 | Token 模型：复用 opaque `AuthSession`，无 refresh | **推荐** | access + refresh 需新表、轮换/重放检测、改密/撤销语义重做，工期和风险更高 |
| D2 | `v0.0.1` 是否做设备表/按设备撤销 | **不做**，用 logout-all | 需要 `mobile_devices` 表与接口、设备信息上报、审计与 UI；可作为 P1 |
| D3 | 移动端 Session TTL 是否沿用 Web 48h/30d | **沿用** | 若需更长免登录，单独评估安全风险，不默认放宽 |
| D4 | `logout-all` 是否撤销所有通道会话 | **是**（复用现有） | 若只撤销 MOBILE，需要新增按通道撤销逻辑并定义 Web 是否受影响 |
| D5 | Cookie 路径是否只接受 `WEB` 通道 | **是**（顺手收紧） | 不改则保留跨通道残余风险；改需补认证 Guard 测试 |
| D6 | 移动改密是否返回新 token | **是** | 备选：改密后强制重新登录（实现更简单但体验差），需改 Service/客户端流程 |
| D7 | 是否全局支持 Bearer 访问现有 `/api/*` 业务接口 | **是** | 备选：所有移动接口重写到 `/api/mobile/*`（BFF 复制成本过高） |
| D8 | `MOBILE` 审计展示名 | **iOS App** 或 **移动端**，择一 | 只影响审计文案，不影响协议 |
| D9 | 移动登录是否复用现有 IP 限流桶 | **复用**并观察 | 公共 NAT 误伤时再拆 `LOGIN_MOBILE_IP` 范围 |
| D10 | 枚举名 `MOBILE` 还是 `IOS` | **MOBILE** | 为 Android 预留；平台可后续写入审计元数据/设备表 |

**评审结论（2026-12-22）**：D1–D10 全部按推荐项接受，作为后续 `feat/mobile-auth` 与 iOS `ios-v0.0.1` 的实施依据；Server 实现已在 `feat/mobile-auth` 完成，iOS 客户端尚未开始。

## 7. 评审门禁与后续

- **门禁状态**：评审通过（2026-12-22），D1–D10 全部按推荐项接受；Server 端 `feat/mobile-auth` 已实现迁移、模块、Guard/CSRF 与测试；iOS 客户端尚未开始。
- **实现说明**：为避免 OpenAPI Bearer 契约要求 required Session，`POST /api/mobile/auth/logout` 采用 Required 而非 Optional；客户端收到 401 时应清本地 token 并回到登录页。
- **历史前提交叉**：评审通过前 iOS `ios-v0.0.1` 只允许骨架、Mock 与设计系统，不接真实登录；现在该限制解除，但 iOS 实际代码尚未实现。
- 评审通过后的建议实施顺序：
  1. `auth_channel` 新增 `MOBILE` 迁移 + 迁移基线；
  2. Server `mobile-auth`、Guard/CSRF/AuthService/PasswordChangeService/审计与测试；
  3. OpenAPI 契约同步 + Web 审计展示；
  4. iOS `ios-v0.0.1` 登录/me/改密/登出与 Keychain；
  5. TestFlight 内测。
- 评审记录在本文件更新结论与日期后，才能作为实施依据。
