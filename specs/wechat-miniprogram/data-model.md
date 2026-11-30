# 小程序首阶段数据模型

## 变更概览

| 变更 | 目的 |
| --- | --- |
| 新增枚举 `AuthChannel` | 区分 Web 与小程序的会话和审计来源 |
| `auth_sessions.channel` | 会话归属通道；mp Guard 强校验 |
| `auth_sessions.mp_identity_id` | 会话关联具体微信绑定，支持按绑定撤销 |
| `audit_events.client_channel` | 审计区分 Web / 小程序操作 |
| 新表 `mp_identities` | `(appid, openid)` ↔ `user_id` 的绑定关系 |
| 新增审计事件 `MP_IDENTITY_BOUND` / `MP_IDENTITY_UNBOUND` | 绑定生命周期可追溯 |

首阶段**不新增权限码**。`mp-identities:manage` 与绑定管理后台页一起留到第二阶段。

## 枚举

```prisma
enum AuthChannel {
  WEB
  MP

  @@map("auth_channel")
}
```

审计枚举追加两个值（位置不影响语义）：

```prisma
enum AuditEventType {
  // ...既有值
  MP_IDENTITY_BOUND
  MP_IDENTITY_UNBOUND
}
```

## 新表 `mp_identities`

```prisma
model MpIdentity {
  id          String    @id @default(dbgenerated("gen_random_uuid()")) @db.Uuid
  appid       String    @db.VarChar(64)
  openid      String    @db.VarChar(64)
  userId      String    @map("user_id") @db.Uuid
  lastLoginAt DateTime? @map("last_login_at") @db.Timestamptz(6)
  createdAt   DateTime  @default(now()) @map("created_at") @db.Timestamptz(6)
  updatedAt   DateTime  @default(now()) @updatedAt @map("updated_at") @db.Timestamptz(6)

  user     User          @relation(fields: [userId], references: [id], onDelete: Cascade)
  sessions AuthSession[]

  @@unique([appid, openid], map: "mp_identities_appid_openid_key")
  @@index([userId, appid], map: "mp_identities_user_id_appid_idx")
  @@map("mp_identities")
}
```

约束说明：

- `unique(appid, openid)`：一个微信只能绑定一个账号，这是硬约束；
- `index(user_id, appid)`：一个账号可有多条绑定，用于列表与计数；
- **不设** `unique(user_id, appid)`：这一条是多微信能力的核心；
- 「最多 3 条」由服务层常量控制，不写成数据库约束。原因是上限属于产品策略，后续调整不应要求迁移。

`User` 需要补一条反向关系：

```prisma
model User {
  // ...
  mpIdentities MpIdentity[]
}
```

## `auth_sessions` 变更

```prisma
model AuthSession {
  // ...既有字段
  channel      AuthChannel @default(WEB)
  mpIdentityId String?     @map("mp_identity_id") @db.Uuid
  mpIdentity   MpIdentity? @relation(fields: [mpIdentityId], references: [id], onDelete: SetNull)

  @@index([mpIdentityId], map: "auth_sessions_mp_identity_id_idx")
}
```

- Web 会话：`channel = WEB`，`mp_identity_id = null`；
- 小程序会话：`channel = MP`，`mp_identity_id = 签发它的绑定 id`；
- 删除绑定时 `onDelete: SetNull`，但服务层必须先撤销该绑定的会话再删绑定，不能只依赖级联；
- 现有 `(user_id, revoked_at, absolute_expires_at)`、`idle_expires_at` 索引不变。

## `audit_events` 变更

```prisma
model AuditEvent {
  // ...既有字段
  clientChannel AuthChannel @default(WEB) @map("client_channel")
}
```

- 默认 `WEB`，既有行无需回填；
- 小程序登录/绑定/解绑显式写 `MP`；
- 业务写操作在第二阶段才接入通道透传；
- 审计不写完整 `openid`；解绑类事件用绑定 id 作为 `targetId`，`metadata.source` 记录 `SELF | ADMIN | CLI | PASSWORD_RESET`。

## 迁移

建议文件名（基于当前 `main` 的迁移 head `20261123110000` 之后）：

```text
server/prisma/migrations/20261124090000_mp_identity_and_channel/migration.sql
```

顺序：

1. `CREATE TYPE "auth_channel" AS ENUM ('WEB', 'MP')`；
2. `ALTER TABLE "auth_sessions" ADD COLUMN "channel" "auth_channel" NOT NULL DEFAULT 'WEB'`；
3. `CREATE TABLE "mp_identities"` + 唯一约束 + 索引；
4. `ALTER TABLE "auth_sessions" ADD COLUMN "mp_identity_id" UUID` + 外键（`ON DELETE SET NULL`）+ 索引；
5. `ALTER TABLE "audit_events" ADD COLUMN "client_channel" "auth_channel" NOT NULL DEFAULT 'WEB'`；
6. `ALTER TYPE "audit_event_type" ADD VALUE 'MP_IDENTITY_BOUND'`、`'MP_IDENTITY_UNBOUND'`。

注意事项：

- PostgreSQL 的 `ALTER TYPE ... ADD VALUE` 与「同一事务内使用新值」存在版本限制。本迁移**不使用**新审计值插入任何行，因此可以放在同一条迁移里；如果实施时还需要写数据，必须拆成两条。
- 新列都有默认值，不需要回填；`mp_identities` 是全新表，不存在存量数据。
- Prisma 生成客户端后，`AuthChannel` 会以枚举形式进入类型系统。
- 迁移记录按既有做法补到 `docs/后端文档/数据库迁移规范.md`。

## 回滚

- 代码回滚：Web 不读取新列，回滚到旧版本仍可运行（新列保留）。
- 数据回滚：删除 `auth_sessions.mp_identity_id` 外键与列、`channel`、`audit_events.client_channel`、`mp_identities` 表；枚举值无法安全移除，保留即可。
- 不做破坏性数据操作：本迁移不删除任何既有行。

## 数据保留

- 绑定：解绑或管理员重置时直接删除行；审计事件保留。
- 会话：沿用现有 `auth-cleanup` 的过期清理；新增列不改变保留期。
- `openid` 属于个人信息：只存于 `mp_identities` 与 `auth_sessions` 的关联，不出接口、不进日志；管理端展示必须脱敏。

## 与权限的关系

首阶段不新增权限码。小程序接口继续使用既有业务权限码（第二阶段接入时），绑定管理后台页再新增 `mp-identities:manage`：

- `system_only = true`，只通过迁移授予 `system_admin`；
- 普通角色无法在角色管理页获得该权限（`RolesService` 会拒绝 `systemOnly` 权限）；
- 权限 UUID 沿用迁移中的编号惯例，实施时先确认未被占用。
