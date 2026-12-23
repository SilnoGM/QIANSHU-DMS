# 千树 DMS iOS 开发规范

| 项目 | 说明 |
| --- | --- |
| 状态 | 当前有效；随 `ios/` 骨架与移动鉴权落地持续更新 |
| 适用范围 | `ios/` 目录下的开发、验证与协作 |
| 相关文档 | [iOS 架构](./iOS架构.md)、[iOS 界面设计规范](./iOS界面设计规范.md)、[iOS 契约接入](./iOS契约接入.md)、[iOS 发版与部署](./iOS发版与部署.md) |

## 1. 环境前置

- macOS 26 及以上；固定使用 **Xcode 26.6**（`ios/.xcode-version`），带 iOS 26.5 SDK。
- Swift 6 语言模式；XcodeGen 2.46（`ios/project.yml` 生成工程）。
- Node.js `^24.15.0` 与 pnpm `11.9.0`（沿用根仓库要求，用于契约与辅助脚本）。
- 首次安装：

```bash
pnpm -C server install --frozen-lockfile
pnpm -C web install --frozen-lockfile
```

iOS 无独立 lockfile 时，以 Xcode / SPM 的 `Package.resolved` 为准；提交 `Package.resolved`，不提交生成工程。

## 2. 工程生成与常用命令

```bash
cd ios
node Scripts/prepare-project.mjs
open QianshuDMS.xcodeproj
```

测试：

```bash
xcodebuild \
  -project QianshuDMS.xcodeproj \
  -scheme QianshuDMS \
  -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO \
  -skipPackagePluginValidation \
  test
```

- 修改 `project.yml` / xcconfig / 新增文件后重新运行 `node Scripts/prepare-project.mjs`（内部执行 `xcodegen generate` 并恢复 `Package.resolved`）。
- `swift-openapi-generator` 为 Apple 的 SPM 构建插件，CI 与本地 CLI 需要 `-skipPackagePluginValidation` 跳过 Xcode 交互式插件信任校验；包版本由 `Package.resolved` 固定，不拉取浮动的生成器。
- 生成工程由 `.gitignore` 忽略；不要手工提交 `.xcodeproj`。
- 本地模拟器不存在时先用 `xcrun simctl list devices available` 查看可用设备，不要硬编码不存在的设备名。
- 生成工具未安装时，安装方式需按环境变更规则确认；不要用临时下载或全局工具绕过授权边界。

## 3. 分支与 Git

- `main` 保持可发布；从最新 `origin/main` 切短分支，例如 `feat/ios-*`、`fix/ios-*`。
- 标准路径：功能分支 → 小步提交 → PR → Required Check（`CI gate`；iOS 相关工作另需 `iOS gate`）→ 审阅 → **Create a merge commit**。
- 不使用 Squash / Rebase 合并；不直接 push `main`；不改写已推送历史。
- 提交信息：英文 type + 中文描述，例如 `feat: 添加 iOS 工程骨架`。
- 只暂存本任务文件，禁止 `git add -A`；并行任务使用 worktree 并划分写入范围。

## 4. 代码与架构约定

- MVVM + `@Observable` + `ViewState`；Service 通过协议注入；不引入 TCA。
- `@MainActor` 约束 UI Model；Service 为 `Sendable`；异步任务使用 `.task` / `.task(id:)`，禁止 `Task.detached`。
- 金额从服务端 string 解码为 `Decimal`，禁止 `Double`；按币种（TWD/MYR/CNY）展示。
- 时间使用 ISO 8601 解析；业务展示按时区处理，当前服务端口径为 `Asia/Shanghai`。
- 权限与菜单由服务端下发的权限码驱动；不在客户端硬编码角色判断。
- 仅做 zh-Hans；不创建 zh-Hant 本地化文件与繁体 App 名称。
- 公开类型、函数、Service 协议与关键业务逻辑必须提供中文注释或 JSDoc 风格说明，解释用途、约束、失败传播与不直观边界；注释与代码同步更新，禁止空泛套话与敏感信息。
- 不写不必要的兼容代码与抽象，遵循 YAGNI；新增第三方依赖需先确认。

## 5. 测试与验证矩阵

| 范围 | 定向/快速验证 | 完整验证 |
| --- | --- | --- |
| 文档与治理 | `node --test scripts/root-governance.test.mjs` | `node --run test:root` |
| iOS Model / App | `xcodebuild test` 单 scheme | 同左，Debug 配置 |
| CoreKit / DesignSystem | `swift test --package-path ios/Packages/<name>` | 同左 |
| 契约 | `node ios/Scripts/check-contract.mjs`（快照存在时） | 同左 |
| 真机/模拟器 UI | 关键 10 条流程人工或 UI 测试 | 发布前补测 |

- 行为变更、新功能、BUG 修复默认先写有意义的失败测试（Model 层优先）。
- 纯文字、颜色、纯文档修改不强制 TDD。
- 不在提交中放入生成工程、DerivedData、`.build`、真实 `.env`、`.p8`、证书或描述文件。

## 6. Definition of Done

- [ ] 需求范围完成，无无关改动。
- [ ] 新行为有 Model 测试；关键流程有可复现验证或 UI 测试。
- [ ] `xcodebuild test` 通过；涉及包时 `swift test` 通过。
- [ ] 契约版本与 `ios/Contract/version.txt` 记录正确（有固定契约时）。
- [ ] 无密钥、证书、`.p8`、`.env`、生成工程或构建产物进入提交。
- [ ] 文案、权限、金额、时区、空态与错误态已检查。
- [ ] 相关文档与索引已同步。
- [ ] 提交范围准确，`git diff --cached --check` 通过。

## 7. 并行 Agent / 协作者规则

- 一个 Agent/任务一个 worktree 与一个路径范围（`ios/`、`server/`、`web/` 或 `docs/`），禁止跨域改文件。
- 共享文件（`ios/Contract/`、`docs/文档索引.md`、根脚本、workflow、权限目录、设计令牌）串行修改，避免合并冲突。
- 生成工程、生成客户端、构建产物不入库；Agent 不修改生成文件。
- 涉及公共 API、移动鉴权、数据库 schema 的变更不得由 Agent 自行决定，必须先走评审与授权。
- 移动端真实登录按已通过评审的移动 Bearer 鉴权接入；仍禁止客户端访问生产数据。
- UI 实现遵循 [iOS 界面设计规范](./iOS界面设计规范.md) 与 `DesignSystem` 语义令牌，不写死颜色、间距或字体。
