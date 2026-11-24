# 微信小程序（千树数管系统小助理）文档索引

## 当前状态

- 首阶段后端认证链路（T1–T6）与小程序登录/绑定页面（T9）已在 `feat/mp-auth` 落地。
- `mp/` 已在微信开发者工具跑通「登录 → 绑定 → 首页 → 我的 → 解绑/退出」。
- 上传工具链（T10）已配置：`pnpm -C mp check`、`Mini Program Upload` 工作流、`release-notes/0.0.1.md`。
- `0.0.1` 上传与体验版设置待执行；首阶段仍**不提审**。
- 本文档目录基于 `main` 的 `90f93253`（v1.7.0）编写，实施分支为 `feat/mp-auth`。
- 小程序 AppID：`wxc777a586ba953fbb`；生产域名 `dms.qianshu.ltd`，测试域名 `dms-test.qianshu.ltd`。
- 微信认证已完成；小程序备案号 `鲁ICP备2026017329号-2X`；服务器域名 request / uploadFile / downloadFile 已配置为 `https://dms.qianshu.ltd`。

## 已确认决策

| 主题 | 结论 |
| --- | --- |
| 定位 | 内部员工工具，最终承担审批、对账确认、开票等写操作；首阶段不接业务 |
| 接口 | 新增 `/api/mp/*` 专用接口表面；内部调用现有领域服务，不重写业务规则 |
| 适配层红线 | 禁止注入 Prisma、禁止业务分支；请求 DTO 复用、响应 DTO 专用 |
| 认证 | 小程序原生 `wx.login` + 服务端 `code2session`；Bearer 只对 `/api/mp/*` 生效 |
| 会话 | 复用 `auth_sessions`；新增 `channel` 与 `mp_identity_id`；idle 48h / absolute 30d |
| 绑定 | 首次用工号密码绑定；每个账号最多 3 个微信；每次新增绑定都要验密码 |
| 解绑/重置 | 本人可按条解绑；管理员重置密码时清空该用户全部小程序绑定；首阶段无后台页，用 CLI |
| 契约 | 单份 `openapi.json` 增加 `mp` tag 与 `bearerSession`；`auth: 'bearer'` 只在显式声明时输出 |
| 审计 | `audit_events.client_channel`；登录复用现有事件，新增 `MP_IDENTITY_BOUND / MP_IDENTITY_UNBOUND` |
| 小程序技术栈 | 原生小程序 + TypeScript + TDesign MiniProgram，按需引入 |
| 仓库位置 | 同仓 `mp/`，第三个独立依赖域 |
| 版本号 | 从 `0.0.1` 起，上传时手动指定；`mp/package.json` 固定 `0.0.0`，不进入产品版本校验 |
| 上传 | `miniprogram-ci`；关闭上传密钥 IP 白名单 + GitHub Environment 手动审批 |
| 首阶段不做 | 业务接口、上传/相机、管理后台页、订阅消息、提审 |

## 阅读顺序

1. [落地设计](./design.md)：架构、认证链路、通道边界、契约与审计、发布节奏。
2. [接口契约](./api.md)：6 个首阶段接口、错误码、契约元数据。
3. [数据模型](./data-model.md)：表结构、枚举、索引与迁移顺序。
4. [任务与验收](./tasks.md)：任务拆分、验收标准、版本与文案规则、风险。

## 文档职责

| 文档 | 解决什么问题 | 不写什么 |
| --- | --- | --- |
| `design.md` | 为什么这样分层、认证与通道怎么设计、阶段怎么走 | 逐字段 schema、逐接口请求响应 |
| `api.md` | 小程序调用什么、返回什么、错误码是什么、契约怎么声明 | 数据库字段、任务排期 |
| `data-model.md` | 表长什么样、索引与约束是什么、迁移顺序 | 业务流程、页面交互 |
| `tasks.md` | 按什么顺序做、怎么验收、版本与文案规则、风险 | 架构论证 |

## 关联文档

- [用户认证与权限体系设计](../../docs/全局文档/用户认证与权限体系设计.md)：现有 Cookie Session、CSRF、RBAC 与首期不做项。
- [后端接口契约规范](../../docs/后端文档/接口契约规范.md)：OpenAPI 快照、契约元数据与错误矩阵。
- [发布与版本管理](../../docs/全局文档/发布与版本管理.md)：产品版本、Tag 与 Release 文案规则。
