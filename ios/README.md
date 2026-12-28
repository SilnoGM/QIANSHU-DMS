# 千树 DMS iOS

iOS 原生客户端（SwiftUI），与 `server/`、`web/`、`mp/` 同仓但独立工具链域。

## 环境

- macOS 26+
- Xcode 26.6（见 `.xcode-version`）
- XcodeGen 2.46.0
- Node.js `^24.15.0`（仅用于契约辅助脚本）

## 生成与运行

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

## 配置

| Scheme | Bundle ID | 显示名 | 用途 |
| --- | --- | --- | --- |
| `Debug` | `com.liguangda.qsdms.dev` | 千树DMS开发版 | 本地调试 |
| `Staging` | `com.liguangda.qsdms.test` | 千树DMS测试版 | TestFlight |
| `Release` | `com.liguangda.qsdms` | 千树DMS | App Store |

- 工程由 `project.yml` + `Config/*.xcconfig` 生成；`.xcodeproj`、`DerivedData/`、`.build/` 不提交。
- 最低 iOS 26，仅 iPhone、竖屏；暂不做繁体中文本地化。
- 移动 Bearer 鉴权已通过评审，契约已固定 `v2.2.13`；当前提供登录、强制改密、会话恢复、退出、个人中心与主壳（底部 3 Tab 胶囊：首页 / 业务 / 社群 + 右下角独立圆形通知按钮）；社群页已接入信息流、详情、富文本与图片、点赞、评论/回复/置顶、发布/编辑/删除本人帖子与评论（不含管理端）；首页已接入公告、业绩目标、出单日历、业绩排行榜四个区块（含月初强制目标与管理员调整确认）；业务页已接入目录骨架（常用业务、六个工作台 Tabs、分组卡片、业务搜索与通用空页面，首批 67 个入口按权限过滤）；运营工作台「产品库」已接入真实页面（产品列表/筛选分页/详情/个人别名编辑）；运营与采运工作台「看机预约」共用真实页面（列表/筛选/分页/详情/预约编辑/反馈/取消/手动标记/照片全链路）；运营工作台「待办订单/全部订单」共用真实页面（列表/筛选/状态计数/详情/收款申请与单据查看，Phase 1 查询闭环 + Phase 2 货物签收/表外收款/取消收款申请/取消订单 + Phase 3 四步开单/核对与订单信息/产品两页签改单）；其余入口暂为空页面；通知暂为空态。

规范见 [iOS 架构](../docs/iOS文档/iOS架构.md)、[iOS 开发规范](../docs/iOS文档/iOS开发规范.md)、[iOS 界面设计规范](../docs/iOS文档/iOS界面设计规范.md)、[iOS 契约接入](../docs/iOS文档/iOS契约接入.md)、[iOS 发版与部署](../docs/iOS文档/iOS发版与部署.md)。
