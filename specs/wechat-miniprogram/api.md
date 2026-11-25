# 小程序接口契约（首阶段）

## 通用约定

| 项 | 约定 |
| --- | --- |
| Base | `https://dms.qianshu.ltd/api` |
| 鉴权 | `Authorization: Bearer <token>`；不接受 Cookie |
| CSRF | 不要求 `Origin` 与 `X-Qianshu-CSRF`；服务端仅在「mp 前缀 + 无 Cookie +（有 Authorization 或预登录 login/bind）」时跳过校验 |
| 响应缓存 | 所有响应 `Cache-Control: private, no-store` |
| 错误结构 | `{ code, message, requestId, fieldErrors? }`，与 Web 一致 |
| 凭据缺失 | 未配置 `MP_APP_ID` / `MP_APP_SECRET` 时，登录与绑定返回 `503 MP_AUTH_UNAVAILABLE` |

`me` 对象（下文多处引用）：

```json
{
  "user": {
    "id": "uuid",
    "username": "mp-test",
    "displayName": "张三",
    "mustChangePassword": false,
    "mobileE164": "+886912345678",
    "email": "zhangsan@example.com",
    "avatarAssetId": "uuid-or-null",
    "lastLoginAt": "2026-11-23T10:05:00.000Z"
  },
  "permissions": ["invoice-requests:read", "invoice-requests:return"],
  "bindings": [
    {
      "id": "uuid",
      "maskedOpenid": "o6_b…9f2c",
      "boundAt": "2026-11-23T10:00:00.000Z",
      "lastLoginAt": "2026-11-23T10:05:00.000Z",
      "current": true
    }
  ],
  "currentBindingId": "uuid"
}
```

`maskedOpenid` 只保留前 4 位与后 4 位；完整 `openid` 不出接口、不进审计。

`user` 中的 `mobileE164`、`email`、`avatarAssetId`、`lastLoginAt` 均可为 `null`，仅返回当前登录人自己的资料；`lastLoginAt` 是账号全局最近登录时间，当前微信最近登录仍取绑定项的 `lastLoginAt`。

## 1. `POST /api/mp/auth/login`

| 项 | 内容 |
| --- | --- |
| 鉴权 | 匿名（`session: none`） |
| 请求 | `{ "code": "<wx.login 返回的一次性 code>" }` |
| 成功 | `200 { "status": "BOUND", "token": "...", "me": {...} }` |
| 未绑定 | `200 { "status": "UNBOUND" }` |
| 错误 | `400 WECHAT_CODE_INVALID`、`422 VALIDATION_FAILED`、`503 MP_AUTH_UNAVAILABLE`、`503 WECHAT_UNAVAILABLE` |

行为：

1. `code2session` 换 `openid`；
2. 按 `(appid, openid)` 查绑定；
3. 命中且用户 `ACTIVE` → 签发 MP 会话，返回 token；
4. 未命中 → 返回 `UNBOUND`，不写失败审计（这是正常的首次登录状态）。

## 2. `POST /api/mp/auth/bind`

| 项 | 内容 |
| --- | --- |
| 鉴权 | 匿名（`session: none`） |
| 请求 | `{ "code": "...", "username": "...", "password": "..." }` |
| 成功 | `200 { "token": "...", "me": {...}, "addedBinding": true }` |
| 错误 | `400 WECHAT_CODE_INVALID`、`401 INVALID_CREDENTIALS`、`409 MP_IDENTITY_ALREADY_BOUND`、`409 MP_BINDING_LIMIT_REACHED`、`422 VALIDATION_FAILED`、`429 AUTH_RATE_LIMITED`、`503 MP_AUTH_UNAVAILABLE`、`503 WECHAT_UNAVAILABLE` |

行为：

1. `code2session` 换 `openid`；
2. 先查 `openid` 是否已绑定：已绑到其他账号 → `409`，不消耗密码尝试；
3. 校验账号密码（复用现有 argon2、假哈希、用户名/IP 双桶限流）；
4. 已绑到本账号 → `addedBinding: false`，直接签会话；
5. 未绑定 → 统计该账号绑定数，`>= 3` → `409 MP_BINDING_LIMIT_REACHED`；否则插入绑定并在同一事务内签会话；
6. 返回体中的 `me` 已包含新增后的绑定列表。

## 3. `GET /api/mp/auth/me`

| 项 | 内容 |
| --- | --- |
| 鉴权 | Bearer（`session: required` + `auth: bearer`） |
| 请求 | 无 |
| 成功 | `200 { me }` |
| 错误 | `401 AUTHENTICATION_REQUIRED`、`503 AUTH_SERVICE_UNAVAILABLE` |

`mustChangePassword=true` 时仍返回 200，并带该标记；客户端提示「请先在电脑端修改密码」。业务接口在强制改密状态下仍由 `PasswordChangeRequiredGuard` 返回 403。

## 4. `POST /api/mp/auth/logout`

| 项 | 内容 |
| --- | --- |
| 鉴权 | Bearer |
| 请求 | `{}` |
| 成功 | `204` |
| 错误 | `401 AUTHENTICATION_REQUIRED`、`503 AUTH_SERVICE_UNAVAILABLE` |

只撤销当前会话，不删除绑定。

## 5. `GET /api/mp/auth/bindings`

| 项 | 内容 |
| --- | --- |
| 鉴权 | Bearer |
| 请求 | 无 |
| 成功 | `200 { "items": [ ...MpBinding ] }` |
| 错误 | `401 AUTHENTICATION_REQUIRED`、`503 AUTH_SERVICE_UNAVAILABLE` |

按绑定时间升序；`current` 由会话的 `mp_identity_id` 判定，不接受客户端传参。

## 6. `DELETE /api/mp/auth/bindings/:bindingId`

| 项 | 内容 |
| --- | --- |
| 鉴权 | Bearer |
| 请求 | 无 |
| 成功 | `204` |
| 错误 | `401 AUTHENTICATION_REQUIRED`、`404 MP_BINDING_NOT_FOUND`、`503 AUTH_SERVICE_UNAVAILABLE` |

只允许删除属于当前用户的绑定。删除某条绑定时撤销**该绑定签发的会话**：

- 删除的是当前绑定：当前客户端下一次请求得到 401，回到登录页；
- 删除的是其他绑定：当前会话不受影响；
- 删除最后一条绑定后，该账号只能重新走账密绑定。

## 7. `GET /api/mp/profile/avatar`

| 项 | 内容 |
| --- | --- |
| 鉴权 | Bearer（`session: required` + `auth: bearer`） |
| 请求 | 无（只取当前登录人自己的头像） |
| 成功 | `200` 图片流（`image/jpeg` / `image/png` / `image/webp`）+ `ETag`，`Cache-Control: private, no-store` |
| 无上传头像 | `404 MP_AVATAR_NOT_FOUND`（包括历史外链头像） |
| 错误 | `401 AUTHENTICATION_REQUIRED`、`404 MP_AVATAR_NOT_FOUND`、`503 MEDIA_STORAGE_UNAVAILABLE` |

客户端用 `wx.downloadFile` 携带 Bearer 下载，成功后保存到本地并按 `userId + avatarAssetId` 缓存；无头像或下载失败时回退姓名首字。服务端不接受任意 `assetId`，避免通过头像接口枚举媒体对象。

## 错误码汇总

| HTTP | code | 场景 |
| --- | --- | --- |
| 400 | `WECHAT_CODE_INVALID` | code 失效、已使用、appid 与 code 不匹配 |
| 401 | `INVALID_CREDENTIALS` | 绑定时的账号密码错误 |
| 401 | `AUTHENTICATION_REQUIRED` | Bearer 缺失、过期、已撤销或通道不匹配 |
| 403 | `PASSWORD_CHANGE_REQUIRED` | 强制改密状态下访问业务接口（首阶段不出现） |
| 404 | `MP_BINDING_NOT_FOUND` | 删除不属于本人或不存在的绑定 |
| 404 | `MP_AVATAR_NOT_FOUND` | 当前账号没有可用的媒体头像 |
| 409 | `MP_IDENTITY_ALREADY_BOUND` | 该微信已绑定其他账号 |
| 409 | `MP_BINDING_LIMIT_REACHED` | 超过 3 条绑定 |
| 422 | `VALIDATION_FAILED` | 字段缺失、超长或类型错误 |
| 429 | `AUTH_RATE_LIMITED` | 账密尝试触发限流 |
| 503 | `MP_AUTH_UNAVAILABLE` | 服务端未配置小程序凭据 |
| 503 | `WECHAT_UNAVAILABLE` | 微信接口超时或网络失败 |
| 503 | `AUTH_SERVICE_UNAVAILABLE` | 数据库或权限读取暂时不可用 |
| 503 | `MEDIA_STORAGE_UNAVAILABLE` | 头像存储暂时不可用 |

## 契约元数据

匿名接口：

```ts
@ApiApplicationContract({
  operationId: 'mp_auth_login',
  session: 'none',
  csrf: false,
  badRequest: true,
  validation: true,
  privateNoStore: true,
  errors: [...],
})
```

需要登录的接口：

```ts
@ApiApplicationContract({
  operationId: 'mp_auth_me',
  session: 'required',
  auth: 'bearer',
  privateNoStore: true,
  errors: [...],
})
```

写操作（`logout`、`DELETE bindings`）额外声明 `csrf: false`。`auth: 'bearer'` 只在显式声明时输出到 `x-qianshu-contract`，Web 的既有 operation 保持字节不变。

头像读取接口 `mp_profile_avatar` 同样使用 `session: 'required'` + `auth: 'bearer'`，并声明 `privateNoStore` 与 `404 MP_AVATAR_NOT_FOUND`。

## 第二阶段接口（本阶段不实现）

```text
GET  /api/mp/invoice-requests
GET  /api/mp/invoice-requests/counts
GET  /api/mp/invoice-requests/:id
POST /api/mp/invoice-requests/:id/return
POST /api/mp/invoice-requests/:id/notify
POST /api/mp/invoice-requests/:id/document
GET  /api/mp/invoice-requests/:id/document
GET  /api/mp-identities            （管理端，Cookie + mp-identities:manage）
DELETE /api/mp-identities/:userId  （管理端）
```
