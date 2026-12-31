# App Store Connect 与发布密钥配置

| 项目 | 说明 |
| --- | --- |
| 状态 | 已完成（2026-12-22 验证；App 记录、API Key、GitHub Environment 与 Secrets 已配置） |
| 适用范围 | 首次建立 `千树DMS内测版`（原 `千树DMS测试版`）TestFlight 记录、App Store Connect API Key、GitHub Environment `ios-release` |
| 相关文档 | [iOS 发版与部署](./iOS发版与部署.md)、[iOS 契约接入](./iOS契约接入.md) |

## 1. 重要前提

- App Store Connect 官方 API **不支持**创建 App 记录，也不支持创建 API Key；这两项必须在 App Store Connect 网页由 Account Holder / Admin 完成。
- 执行前需确认：
  - Apple Developer 团队 `GUANGDA LI`（Team ID `MPQKFUQU26`）已登录且具备 App Store Connect 管理权限；
  - 本机 `gh auth status` 成功且对 `SilnoGM/QIANSHU-DMS` 有管理员权限（当前 `gh` 登录态需重新认证）；
  - 不把 `.p8`、Key ID、Issuer ID 写入仓库、脚本、聊天记录或提交历史。

## 2. 步骤一：注册 `.test` Bundle ID 并创建测试 App 记录

### 2.1 注册 Bundle ID

1. 打开 Apple Developer → Certificates, Identifiers & Profiles → Identifiers。
2. 点击 `+` → 选择 App IDs → App → Continue。
3. Description 填写 `Qianshu DMS Test`；Bundle ID 选择 Explicit，填写：
   `com.liguangda.qsdms.test`
4. Capabilities 首期保持默认（APNs 等后续按通知方案再加）；注册。
5. 确认 Identifiers 列表出现 `com.liguangda.qsdms.test`。

### 2.2 创建 App Store Connect App 记录

1. 打开 App Store Connect → Apps → 点击 `+` → New App。
2. 填写：
   - Platform：iOS
   - Name：`千树DMS内测版`（创建记录历史名称为 `千树DMS测试版`，已创建记录按当前名称更名）
   - Primary Language：简体中文
   - Bundle ID：选择 `com.liguangda.qsdms.test`
   - SKU：`qsdms-ios-test`（唯一即可，例如 `QIANSHU-QSDMS-TEST`）
   - User Access：Full Access
3. 创建后记录该 App 记录（App ID/SKU），用于 TestFlight 上传与后续排查。
4. 说明：
   - 该记录只用于 TestFlight，不提交 App Store；
   - 生产记录 `千树DMS`（`com.liguangda.qsdms`）在 `ios-v1.0.0` 前单独创建，不要与测试记录混用；
   - 若名称 `千树DMS内测版` 被占用或 Apple 拒绝，先记录实际错误再决定备选名称，不要擅自改成生产名称。

## 3. 步骤二：创建 App Store Connect API Key

1. 打开 App Store Connect → Users and Access → Integrations → App Store Connect API。
2. 在 Team Keys 中点击 `+`：
   - Name：`QianshuDMS iOS CI`
   - Access：推荐 **App Manager**（最小可用）；需确保该 Apple ID 在 Users and Access 中具备 “Access to Certificates, Identifiers & Profiles” 权限；若自动签名报 403，可改用 Admin 角色或补权限后重建。
3. 生成后立即下载 `.p8` 文件（只可下载一次），并记录：
   - Key ID（形如 `XXXXXXXXXX`）
   - Issuer ID（UUID 形式）
4. 将 `.p8` 存入密码管理器或受控密钥存储；不要放入仓库、`~/.appstoreconnect` 之外的项目目录或聊天消息。
5. 校验：不要用 cat/echo 打印 `.p8` 内容。

## 4. 步骤三：创建 GitHub Environment `ios-release` 与密钥

### 4.1 重新认证 `gh`

```bash
gh auth status
# 若显示 token invalid：
gh auth login -h github.com
```

### 4.2 创建 Environment

当前状态（2026-12-22）：`ios-release` 已创建，Required reviewer 为 `SilnoGM`，Deployment branches and tags 仅允许 Tag `ios-v*`；3 个 Secrets 已写入（名称见第 4.3 节，值不入库）。

如环境丢失或需要重建，在 GitHub 仓库 Settings → Environments → New environment 创建 `ios-release`：

- 建议开启 Required reviewers（至少项目负责人本人）；
- 建议限制 Deployment branches and tags 仅允许 Tag `ios-v*`（发布 workflow 由 `ios-v*` Tag 触发）；
- 不把所有分支暴露给发布密钥。

也可通过 API 创建（等价；平台外部状态，不在仓库文件中）：

```bash
gh api --method PUT repos/SilnoGM/QIANSHU-DMS/environments/ios-release
```

### 4.3 写入 Secrets

在 GitHub Environment `ios-release` 中新增三个 Secret（名称固定）：

| Secret | 值 |
| --- | --- |
| `APP_STORE_CONNECT_API_KEY_P8` | `.p8` 文件的完整文本内容（包含 BEGIN/END 行） |
| `APP_STORE_CONNECT_KEY_ID` | API Key 的 Key ID |
| `APP_STORE_CONNECT_ISSUER_ID` | App Store Connect 的 Issuer ID |

命令行方式（值从本地文件/交互输入读取，不进入 shell 历史）：

```bash
read -r -s APP_STORE_CONNECT_KEY_ID
export APP_STORE_CONNECT_KEY_ID

read -r -s APP_STORE_CONNECT_ISSUER_ID
export APP_STORE_CONNECT_ISSUER_ID

gh secret set APP_STORE_CONNECT_API_KEY_P8 --env ios-release < /path/to/AuthKey_XXXXXXXXXX.p8
gh secret set APP_STORE_CONNECT_KEY_ID --env ios-release
gh secret set APP_STORE_CONNECT_ISSUER_ID --env ios-release
```

- 使用 `gh secret set` 的交互提示或标准输入，不要把真实值写进命令行参数或脚本。
- 不设置 `APP_DISPLAY_NAME`、Bundle ID、Team ID 到 Secrets；这些非敏感值在 `ios/Config/*.xcconfig`。

### 4.4 验证

```bash
gh api repos/SilnoGM/QIANSHU-DMS/environments/ios-release --jq '{name, protection_rules, deployment_branch_policy}'
gh secret list --env ios-release
```

- `gh secret list` 只显示名称与更新时间，不显示值；
- 确认三个 Secret 名称齐全；确认只有授权人员可查看 Environment 配置。

## 5. 后续验证（TestFlight 流水线落地后）

- 在 `.github/workflows/ios-release.yml` 落地后，以 `ios-v0.0.1` TestFlight 上传验证 API Key、自动签名与 App 记录匹配。
- 在本地可用 App Store Connect API 客户端做只读校验（列出 `com.liguangda.qsdms.test` App），不要上传真实构建到生产记录。
- 若自动签名失败：先核对 Team ID、Bundle ID、API Key 角色与 Certificates/Identifiers/Profiles 权限，再检查 `xcodebuild -allowProvisioningUpdates` 的认证参数。

## 6. 安全与清理

- 上传后从本机临时位置删除 `.p8`，只保留受控密钥存储中的副本；
- 不在 issue、PR、聊天或日志中粘贴 `.p8`、Key ID、Issuer ID；
- 泄露时立即在 App Store Connect 撤回旧 Key 并重建，更新 GitHub Secret；
- 该配置属于平台外部状态，仓库文件不能证明其已生效；以 App Store Connect 页面与 GitHub Environment 页面为准。

## 7. 当前完成状态（2026-12-22）

- App Store Connect 测试 App 记录已创建并通过 API 只读校验：
  - Apple ID：`6850583200`
  - 名称：`千树DMS内测版`（2026-12-22 创建时名称为 `千树DMS测试版`；2026-12-31 已通过 App Store Connect API 更名为 `千树DMS内测版`）
  - Bundle ID：`com.liguangda.qsdms.test`
  - SKU：`qsdms-ios-test`
- App Store Connect API Key 已创建，Key ID 与 Issuer ID 已写入 GitHub Environment `ios-release` 的 Secrets；`.p8` 内容同样以 Secret 形式保存，未进入仓库。
- GitHub Environment `ios-release`：Required reviewer `SilnoGM`，Deployment branches and tags 仅允许 Tag `ios-v*`；Secrets 名称为：
  - `APP_STORE_CONNECT_API_KEY_P8`
  - `APP_STORE_CONNECT_KEY_ID`
  - `APP_STORE_CONNECT_ISSUER_ID`
- 使用本地 `.p8` 以 JWT 调用 `GET https://api.appstoreconnect.apple.com/v1/apps?filter[bundleId]=com.liguangda.qsdms.test` 返回 200，匹配到上述 App 记录。
- 尚未执行：`ios-release.yml` 落地与 `ios-v0.0.1` 首次 TestFlight 上传；移动 Bearer 鉴权评审决策。
