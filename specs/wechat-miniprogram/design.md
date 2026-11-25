# 微信小程序首阶段落地设计

## 文档信息

| 项目 | 内容 |
| --- | --- |
| 文档状态 | 方案定稿，未实施 |
| 方案定位 | 内部员工工具；首阶段只交付页面基础壳与登录认证 |
| 适用范围 | `server/src/modules/mp-auth`、各业务域的 `mp-*.controller.ts`、`mp/` |
| 基线 | `main` @ `90f93253`（v1.7.0） |
| 实施分支 | `feat/mp-auth` |
| 最后更新 | 2026-11-23 |
| 关联文档 | [索引](./README.md)、[接口](./api.md)、[数据模型](./data-model.md)、[任务](./tasks.md)、[用户认证与权限体系设计](../../docs/全局文档/用户认证与权限体系设计.md) |

## 0. 关键决策

| 决策 | 结论 | 影响 |
| --- | --- | --- |
| 接口形态 | 新增 `/api/mp/*` 专用表面，内部调用现有领域服务 | 需要契约扩展与适配层，但不动 Web 的既有 operation |
| 适配层边界 | 禁止 Prisma、禁止业务分支；请求 DTO 复用、响应 DTO 专用 | 避免出现第二套业务真相 |
| 认证 | 小程序原生登录 + Bearer；Bearer 只在前缀内生效 | 不改 Web 的 Cookie 通道 |
| 会话 | 复用 `auth_sessions`，增加 channel 与绑定关联 | 保留禁用即踢、`authVersion` 撤销等既有能力 |
| 绑定 | 账密绑定，最多 3 个微信；每次绑定验密码 | 多绑定的入口仍是登录页，不是登录后的「添加」按钮 |
| 管理 | 首阶段无后台页，用 CLI 重置 | 后台页与 `mp-identities:manage` 留到第二阶段 |
| 契约 | 单份 `openapi.json` + `mp` tag + `bearerSession` | 快照同步一次，Web 生成客户端自动重生成 |
| 审计 | 通道写 `client_channel` | 能区分 Web 与小程序操作 |
| 版本 | `0.0.x` 独立版本，上传时手填 | 不与产品版本同步 |

## 1. 目标与非目标

### 1.1 首阶段目标

1. 小程序能在微信开发者工具与真机上跑起来，页面壳、请求层、登录态管理可用。
2. 员工能用账号密码完成首次绑定，之后免密进入。
3. 一个账号最多绑定 3 个微信，可逐条解绑；管理员重置密码时清空绑定。
4. 审计能区分小程序登录与 Web 登录。
5. 产出 `0.0.1` 体验版，跑通上传链路，不提交审核。

### 1.2 非目标

- 任何业务接口（开票、对账、审批）。
- 上传凭证、相机/相册、订阅消息。
- 绑定管理后台页与 `mp-identities:manage` 权限。
- Web 端微信扫码登录、微信开放平台、`unionid`。
- 环境切换（只按 `envVersion` 区分本地与线上）。

## 2. 现状与阻塞

- 现有认证是纯 Cookie Session：`__Host-qianshu_session`，`HttpOnly`、`SameSite=Strict`、生产 `Secure`。
- 全局 CSRF 是第一位 Guard，要求 `Origin === APP_ORIGIN`、`X-Qianshu-CSRF: 1`、JSON 或 multipart、且不是 `Sec-Fetch-Site: cross-site`。
- 小程序请求不带浏览器 Origin（实现首日实测确认），Cookie 也缺少可靠的浏览器语义，因此按现状**没有任何业务接口可用**。
- 系统没有 `openid` / `unionid` 字段，微信身份完全未接入。
- Web 端第三方登录与 JWT 在认证设计文档中被明确排除；本次只新增一条受限的 Bearer 通道，不改变 Web 的认证方式。

## 3. 架构

### 3.1 路由与模块

- `/api/mp/auth/*`：集中在 `modules/mp-auth`，负责登录、绑定、解绑、绑定列表、登出、微信客户端。
- 业务接口（第二阶段起）：落在各自领域模块的 `mp-*.controller.ts`，例如 `modules/invoice-requests/mp-invoice.controller.ts`；同模块直接注入现有 service，不需要扩大模块导出。
- 管理端（第二阶段）：`/api/mp-identities`，Cookie 鉴权，属于 Web 面。

```text
AppModule
├─ AuthModule            （导出 AuthSessionService / 限流 / 密码 / 审计；本次增加导出 AuthService）
├─ MpAuthModule          （新：/api/mp/auth/*、CLI 复用的管理服务、微信客户端、mp Guard）
└─ 其他领域模块           （首阶段不改；第二阶段各自新增 mp controller）
```

### 3.2 适配层职责

允许：

- 解析与校验请求 DTO；
- 调用领域 service；
- 把领域 DTO 映射为小程序瘦身 DTO；
- 把失败统一成既有 `ApiException` 错误码。

禁止：

- 注入 `PrismaService`；
- 写状态判断、金额计算、权限归属判断；
- 自写分页/排序 SQL；
- 新增业务权限码（管理端除外）。

用一条结构性测试扫描 `modules/**/mp-*.controller.ts` 与 `modules/mp-auth/**`，出现 Prisma 即失败；这条测试是「专用接口」不腐化成第二套业务的保险。

## 4. 认证

### 4.1 三条链路

```text
openid 登录
  wx.login → code → code2session → openid
    → 查 mp_identities (appid, openid)
      ├ 命中且用户 ACTIVE → 签发 MP 会话
      └ 未命中 → 返回 UNBOUND，前端展示账密绑定页

账密绑定（首次与追加共用）
  code → openid → 验账号密码
    ├ openid 已绑定到本次账号 → 直接签会话
    ├ openid 已绑定到其他账号 → 409 MP_IDENTITY_ALREADY_BOUND
    └ openid 未绑定 → 统计该账号已有绑定
          ├ ≥ 3 → 409 MP_BINDING_LIMIT_REACHED
          └ 写入绑定 + 签会话 + 审计

解绑 / 重置
  删除绑定 + 撤销该绑定签发的会话
```

多绑定的入口是登录页而不是登录后的「添加」按钮：`wx.login` 只能拿到当前微信账号的 `openid`，在已绑定微信 A 的手机上再次调用只会得到 A 的 `openid`。要绑定微信 B，必须在微信里切换账号后重新打开小程序。

### 4.2 `AuthService` 拆分

现有 `AuthService.login()` 把「密码校验 + 限流 + 建会话」耦合在一个私有方法里。首阶段做一次最小的、行为不变的拆分：

| 方法 | 职责 |
| --- | --- |
| `authenticateCredentials(input)` | 用户名/IP 双桶限流预占、用户查询、argon2 校验（含假哈希）、失败审计、释放预占 |
| `issueSessionInTransaction(tx, user, options)` | 锁用户、校验快照、读取实时权限、更新 `lastLoginAt`、创建会话、写登录审计 |
| `login()` | `authenticateCredentials` + `issueSessionInTransaction(WEB)`，Web 行为与错误码保持不变 |
| `loginWithBoundIdentity()` | 按 `userId` 载入快照 + `issueSessionInTransaction(MP)` |

小程序绑定在 `mp-auth` 的事务里写绑定并调用 `issueSessionInTransaction(MP)`，保证「绑定成功但会话没签发」不会留下半成品。

这是首阶段风险最高的一处改动：改动前后都必须跑完整的认证 e2e（限流、禁用、改密、logout-all、并发）。

### 4.3 会话

- `auth_sessions.channel`：`WEB` / `MP`，默认 `WEB`。
- `auth_sessions.mp_identity_id`：MP 会话关联绑定；Web 为空；`onDelete: SetNull`。
- 现有 idle 48h / absolute 30d / touch 窗口 5 分钟沿用，不新增会话类型。
- mp Guard 要求 `channel === 'MP'`；Web Cookie Guard 只接受 `WEB`。即使 token 值泄露到另一侧，也不能跨通道使用。

### 4.4 限流

- 绑定与账密登录复用现有「用户名 + IP」双桶，避免分通道拆分尝试次数。
- openid 登录不写数据库限流：它只在启动或令牌过期时调用，且必须持有微信侧一次性 `code`；如后续出现滥用，再在反向代理或进程内加宽松桶。

### 4.5 配置与出站

- `MP_APP_ID` / `MP_APP_SECRET` 缺失时**不阻止进程启动**，只让小程序登录/绑定返回 `503 MP_AUTH_UNAVAILABLE`。理由：新增必填环境变量会让现有 CI 的 production 启动夹具与发布冒烟一起失败。
- 出站只允许 `https://api.weixin.qq.com`；10 秒超时；错误分类为「code 失效 / code 已用 / 凭据错误 / 网络不可用」。
- 不记录含 `appsecret` 与 `js_code` 的完整 URL；错误消息只输出固定文案。

## 5. 通道边界

全局 Guard 顺序保持不变：CSRF → Authentication → PasswordChangeRequired → Permission。

- `AuthenticationGuard` 对 `/api/mp/` 前缀直接放行，交给新的 `MpAuthenticationGuard`。
- `MpAuthenticationGuard` 只处理该前缀：读 `Authorization: Bearer` → `AuthSessionService.authenticate()` → 校验 `channel === 'MP'` → 绑定请求上下文。
- `CsrfProtectionGuard` 只在**同时满足**以下三条时跳过：
  1. 路径前缀 `/api/mp/`（小写比较）；
  2. 没有 Session Cookie（用 `SessionCookieProvider.readValue` 判断，而不是看 `Cookie` 头是否存在）；
  3. 存在 `Authorization` 头，或请求是预登录的 `/api/mp/auth/login`、`/api/mp/auth/bind`。

预登录接口尚未取得 Bearer，只接受微信一次性 code，且不接受 Cookie，因此不需要 CSRF 语义；其余 mp 请求仍必须带 Bearer。

路径判断不做 URL 解码。伪装大小写或编码导致前缀不匹配时，请求会回到原有 Cookie 校验并得到 401 —— 失败方向是拒绝，不是放行。这条要写成测试。

## 6. 契约

- 新 scheme `bearerSession`（`type: http`，`scheme: bearer`）。
- `ApiApplicationContract` 增加可选 `auth: 'cookie' | 'bearer'`，缺省表示 cookie。
- `auth: 'bearer'` 必须与 `session: 'required'` 同时出现；mp 的写操作必须 `csrf: false`，GET 可以不声明。
- **只有显式声明 bearer 时才在 `x-qianshu-contract` 输出该字段**，避免现有 operation 全量 diff。
- 小程序 operation 进同一份 `server/openapi/openapi.json`，打 `mp` tag；`contract:sync` 同步到 Web。
- 服务端对小程序接口只加不改：新增字段可以，改名或删除必须等旧版本退出。

## 7. 审计

- `audit_events.client_channel` 默认 `WEB`。
- 登录/登出复用 `AUTH_LOGIN_SUCCEEDED` / `AUTH_LOGIN_FAILED` / `AUTH_LOGOUT`，靠通道列区分。
- 新增 `MP_IDENTITY_BOUND` / `MP_IDENTITY_UNBOUND`；`metadata.source` 取 `SELF | ADMIN | CLI | PASSWORD_RESET`。
- 审计不写完整 `openid`；解除绑定类事件用绑定 id 作为 target。
- Web 审计列表增加「来源通道」列，这是首阶段唯一能直观验证通道生效的证据。

## 8. 发布与兼容

- 服务端先上，小程序后上；任何新接口先在生产可用，再让使用它的版本进入体验或审核。
- 小程序版本独立 `0.0.x`，上传时手动指定；`mp/package.json` 固定 `0.0.0`，不加入 `scripts/release-version.mjs` 的 `productFiles`。
- 上传前必须存在 `mp/release-notes/<version>.md`，文件不存在则上传失败。
- 三类文案分流：上传版本描述（内部）、提审备注（审核员）、员工可见说明（业务语言，四小节 + 角色标签 + 无技术词）。
- 首阶段不提审，只到体验版。

## 9. 阶段划分

| 阶段 | 范围 | 终点 |
| --- | --- | --- |
| 首阶段 | 页面壳 + 登录认证 + 多微信绑定 + CLI 重置 | `0.0.1` 体验版跑通登录，不提审 |
| 第二阶段 | 开票退回/通知/上传凭证、绑定管理后台页与权限 | 提交审核并通过 |
| 第三阶段 | 对账、审批等更多业务域，按同一适配层模式扩展 | 按业务排期 |

## 10. 风险

1. **`AuthService` 拆分**：安全关键路径，回归面最大；必须有改动前后的完整认证 e2e 对比。
2. **契约工具改动**：`x-qianshu-contract` 是被 CI 严格校验的安全元数据，新增字段要有正向与反向用例。
3. **多绑定放大凭证面**：一个账号最多三个免密入口，必须靠「上限 + 每次验密码 + 可自查列表 + 审计」共同控制。
4. **适配层腐化**：一旦在 `mp-*.controller.ts` 里写业务分支或直接查库，专用接口的收益会变成第二套真相；靠结构性测试与评审规则挡住。
5. **首阶段无业务功能**：误把只有登录壳的版本提审，大概率以「功能不完整」驳回；验收里显式检查「未提审」。
