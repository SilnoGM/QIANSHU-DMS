# 千树 DMS iOS 架构

| 项目 | 说明 |
| --- | --- |
| 状态 | 当前有效；随 `ios/` 骨架与移动鉴权落地持续更新 |
| 适用范围 | `ios/` 独立工具链域、iOS 原生客户端 |
| 相关文档 | [iOS 开发规范](./iOS开发规范.md)、[iOS 界面设计规范](./iOS界面设计规范.md)、[iOS 契约接入](./iOS契约接入.md)、[iOS 发版与部署](./iOS发版与部署.md) |

## 1. 定位与边界

- iOS 客户端与 `server/`、`web/`、`mp/` 并列，是仓库内的第四个独立工具链域：自有 Xcode 工程描述、自有依赖、自有 CI、自有版本与发布轨道。
- 采用全原生 SwiftUI，**不使用 WebView**；业务规则、权限、状态机、编号、搜索、图片渲染与审计以 Server 为唯一真相源。
- 最低支持 iOS 26，仅 iPhone、仅竖屏；不支持 iPad 布局与横屏；暂不做繁体中文本地化。
- 客户端只通过 HTTP 与 `server/openapi/openapi.json` 契约协作，**不引用 `server/` 或 `web/` 源码**，也不使用跨目录依赖。
- 移动端 Bearer 鉴权已通过评审并随 v2.2.12 发布；客户端按固定契约接入，不直接依赖 Web 协议。
- Web 管理端继续保留，用于批量导入、权限矩阵、字典/编号维护、审计检索等重管理操作；iOS 不追求与 356 个 Web 页面逐页 1:1 对应，而是按移动场景重排导航与信息架构。

## 2. 目录结构

```text
ios/
├── AGENTS.md                 # iOS 专属 Agent 与协作者规则
├── README.md                 # 本地生成、运行与测试说明
├── project.yml               # XcodeGen 工程描述；不提交 .xcodeproj
├── .xcode-version            # 固定 Xcode 版本（26.6）
├── App/
│   ├── QianshuDMSApp.swift   # App 入口
│   ├── RootView.swift        # 根视图（按登录状态切换）
│   └── Assets.xcassets/      # 资源与 App 图标
├── Config/
│   ├── Shared.xcconfig       # Team、版本号、Deployment Target、设备族
│   ├── Debug.xcconfig        # .dev Bundle ID、千树DMS开发版、本地 API
│   ├── Staging.xcconfig      # .test Bundle ID、千树DMS内测版（内测环境）、测试 API
│   ├── Release.xcconfig      # .qsdms Bundle ID、千树DMS、生产 API
│   └── Info.plist            # 只引用 xcconfig 变量；不写死敏感配置
├── Packages/
│   ├── CoreKit/              # 配置、错误、日志、并发与通用扩展
│   ├── DesignSystem/         # 品牌色、排版、基础组件
│   ├── Networking/           # OpenAPI 生成客户端封装、拦截器、重试
│   ├── Auth/                 # Keychain、令牌刷新、本地门禁
│   ├── Community/            # 社群领域模型、服务、富文本白名单编解码
│   ├── Home/                 # 首页领域模型、服务、金额格式化与日历/目标逻辑
│   ├── ProductCatalog/       # 产品库领域模型、筛选/别名逻辑与媒体服务
│   ├── MachineViewing/       # 看机预约领域模型、上海日期/校验、状态动作与服务映射
│   ├── SalesOrders/          # 销售订单领域模型、筛选/展示/金额与地址校验、开单改单、Phase 4 履约/结算/采购逻辑、写操作与服务映射
│   ├── PurchaseOrders/       # 采购订单领域模型、筛选/展示/格式化、Phase 2 轻写、Phase 3A 审核与 Phase 3B 审核增强逻辑、服务映射
│   ├── PurchaseShipments/    # 到仓货件领域模型、仓库筛选/计数/展示逻辑、出货信息、木架提报、发海快与木架付款列表/服务映射
│   ├── OceanContainers/      # 海运柜次领域模型、查询逻辑、运费预估、收件人复制、修改/撤销校验与通知文案、服务映射
│   ├── ShipmentStorage/      # 货物寄仓领域模型、筛选/展示/装柜分组、调货映射/收件人/代收校验与服务映射
│   ├── InvoiceRequests/      # 开票申请领域模型、状态/展示、表单金额/营业税校验、重复解析与服务映射
│   ├── PersonalFinance/      # 个人财务领域模型、流水/提款展示与时间规则、提款金额校验与服务映射
│   ├── NetworkAds/           # 网络与广告领域模型、节点/广告户风险规则、续费/充值展示与粘贴解析、服务映射
│   └── Domain/               # 按业务域拆分的领域层
├── Contract/                 # 固定版本的 OpenAPI 快照与版本记录
├── Scripts/                  # 契约同步/校验、版本检查等 Node 脚本
├── Tests/                    # App 层单元测试
└── release-notes/            # TestFlight / App Store 文案（独立于 release/notes）
```

约束：

- `.xcodeproj`、`.xcworkspace`、`DerivedData/`、`.build/`、签名文件与 `.p8` 不进入 Git。
- 生成客户端不提交；由 SPM build plugin 从 `ios/Contract/openapi.json` 生成。
- `Contract/` 已固定 v2.2.13 的真实契约；更新只走显式同步/校验流程，不在每次拉取后自动覆盖。
- 发布文案独立维护在 `ios/release-notes/ios-vX.Y.Z.md`，不写入 Web 的 `release/notes/`，不读取或复用 Web 的 `release.json` / `release-notes.json`；规则见 [iOS 发版与部署](./iOS发版与部署.md) 第 9 节。

## 3. 分层与依赖方向

```text
App（入口、路由、DI 组合根）
  → Domain/<业务域>
      → Networking（生成客户端封装）
      → Auth（会话与令牌）
      → CoreKit（配置、错误、日志、并发）
  → DesignSystem（纯 UI 令牌与组件）
```

- `App` 是唯一组合根，负责创建 Service、Model、Router 与共享 Store。
- `Domain` 只依赖协议与 `CoreKit`；业务域之间不互相 import，跨域协作通过 App 层组合或 Service 协议。
- `Networking` 不依赖 SwiftUI / DesignSystem；只暴露请求、DTO 解码与错误映射。
- `Auth` 不依赖具体页面；令牌只存 Keychain，界面通过会话状态读取。
- `DesignSystem` 不依赖网络、存储与业务模型；只负责视觉令牌与无业务组件。
- 生成客户端归属 `Networking`；禁止在 View 或 Model 中直接使用 `URLSession`。

## 4. 状态与导航

- 采用 MVVM + 单向状态机：View 持有 `@Observable @MainActor` Model；状态用 `ViewState` 枚举表达；Service 通过协议注入；不引入 TCA。
- 简单页面使用方法（`load()`、`submit()`）；多步骤流程（批量付款、采购创建等）在 feature 内部使用 `Event` 枚举与 `reduce`，不扩散为全局状态机。
- 共享状态单独建模：`AppSession`（当前用户/权限/令牌状态）、`ReferenceDataStore`（字典、币种、地区）、`NotificationBadgeStore`（通知角标）、`AppRouter`（类型化路由与深链）。
- 登录后主壳底部为 3 Tab 玻璃胶囊（首页 / 业务 / 社群）+ 右侧独立圆形「通知」按钮，各入口持有独立 `NavigationStack`；个人中心由首页右上角头像+用户名椭圆入口压栈进入，进入后隐藏底部导航；社群页已接入 Web 社群板块的普通用户完整流程（信息流、详情、评论、发布/编辑/删除本人帖子与评论，不含管理端与分享），详情与编辑压栈后同样隐藏底部导航；首页已接入公告、业绩目标、出单日历、业绩排行榜四个纵向区块（含月初强制目标与管理员调整确认门禁，由主壳统一持有模型）；业务页已接入目录骨架：常用业务（本地按用户计数、上限 8 个、默认权重补位，顶部无卡片横向滚动方形区块）+ 六个工作台 Tabs（按准入码与入口权限过滤）+ 分组卡片（分组标题 + 两列白色入口卡）+ 业务搜索弹窗（本地按当前权限匹配标题/副标题/工作台/分组）；运营工作台「产品库」已接入真实页面（列表/筛选分页/详情/个人别名编辑，ProductCatalog 领域包）；运营与采运工作台的「看机预约」共用真实页面（列表/筛选/分页/详情/预约编辑/反馈/取消/手动标记/照片上传与查看，MachineViewing 领域包）；运营工作台的「待办订单/全部订单」共用真实页面（列表/筛选/状态计数/详情/收款申请与单据查看 + Phase 2 货物签收/表外收款/取消收款申请/取消订单写操作 + Phase 3 四步开单与订单信息/产品两页签改单 + Phase 4 终止/撤销终止/作废收款/工厂发货/货物入仓/新增采购/退回待采购纠正与结单核算整页含资金账户变更，SalesOrders 领域包；写接口手工 multipart 上传、显式 JSON 可空键/互斥键编码与幂等键冻结，零服务端改动）；运营工作台「待办采购/全部采购」共用列表与详情页（状态收进筛选 Sheet、无金额汇总、图片与单据查看 + Phase 2 采购单工厂发货/仓库入仓/取消采购单轻写动作 + Phase 3A 采运工作台「采购审核」四页签检索、审核详情图片草稿生成与审核通过/驳回 + Phase 3B 自动托管设置、批量审核、已确认/已完成金额修改与复制采购信息 + 待办「付款」复制 Web 同款采购付款文案与链接（不做财务工作台），PurchaseOrders 领域包；运营工作台「到仓货件」列表（待到仓/已到仓、仓库筛选计数、搜索）、货件详情、采购/销售详情跳转、复制出货信息 + Phase 2 木架提报（历史核对/待付款改金额/CHENGXIN 固定收款资料或 OTHER 收款码/截图上传/原幂等键重试/复制付款申请）与发海快（顺联航确认、优集四项校验），PurchaseShipments 领域包；运营工作台「木架付款」列表（状态页签/搜索/分页、凭证缩略图与预览、复制付款申请与待付款改金额，PackagingCostImageStore 会话缓存）；运营工作台「海运柜次」查询与写操作闭环（个人/全部柜次列表、按范围展开装柜明细、明细抽屉与运费预估、复制收件信息、来源销售/采购订单跳转；Phase 2 本人在线修改收件信息/修改代收/取消代收、核对复制通知、4 步确认、成功 5 秒倒计时与撤销、冲突重读与未知结果冻结重试，以及按权限/仓库/归属/货件开放的木架补报复用包装费用提报弹窗，OceanContainers 领域包）；运营工作台「货物寄仓」查询与写操作闭环（Phase 1：状态页签计数、搜索、位置/仓库筛选、寄仓卡片、详情抽屉基础信息/装柜信息、成本转移/位置历史与产品主图会话缓存；Phase 2：申请调货抽屉（本人待采购订单排除原单、目标行映射与自定义手动映射、跨产品确认+原因、装柜收件人/代收草稿同步与校验、严格 JSON 与未知结果冻结重试）和申请人撤销确认/刷新，ShipmentStorage 领域包；采运「寄仓管理」留后续）；运营工作台「发票管理」开票记录查询与开票申请写操作闭环（状态页签计数/搜索/详情抽屉/发票照片会话缓存；新建与退回补开表单、开票主体核验、明细金额与 5% 营业税/容差校验、关联销售单、疑似重复确认、未知结果冻结重试、详情关联/清空销售单，InvoiceRequests 领域包）；运营工作台「个人财务」资金账户与提款申请（本人账户/流水关键词搜索与分页/流水详情、提款状态页签计数与分页、详情抽屉与付款截图会话缓存、申请提款金额校验/幂等键冻结与未知结果重试；不展示分成比例、不提供运营取消入口，PersonalFinance 领域包）；运营工作台「网络与广告」四个入口（静态代理/静态节点：服务端时间校准倒计时、状态筛选与配置复制；猎豹广告户：风险筛选、余额/续航/进度、复制与充值带入；静态续费与广告户充值：状态页签计数/关键词搜索/分页/详情/私有图片缓存/复制，新增申请（节点选择/粘贴识别/收款码上传/严格 JSON 与幂等键/未知结果冻结重试）与确认撤回，NetworkAds 领域包）），其余入口仍进入通用空页面（`BusinessDestinationID` 与 Web 路由 name 对齐，后续供深链映射复用）；通知暂为空态，其他数据接口后续分批接入。
- 导航按角色与权限动态生成，不照搬 Web 菜单树；`AppRouter` 负责路由与深链映射，未登录时暂存目标路由，登录后跳转。
- 服务端返回的状态与 `allowedActions` 是流转依据；客户端不自行复制状态机，409 冲突时回滚并刷新。

## 5. 网络与会话

- 客户端由 `ios/Contract/openapi.json` 生成；接口变更通过契约版本升级，不手写 DTO。
- 统一拦截器负责：鉴权头、请求 ID、语言、客户端版本、超时、重试、取消与错误归一化。
- 取消归一化：URLSession 取消（`URLError.cancelled`）会被 OpenAPI 运行时包进 `ClientError.underlyingError`，网络层必须递归识别并统一转为 `CancellationError`；搜索防抖/筛选切换取消的请求不得展示为网络异常，调用模型在取消分支重置加载态且不写错误信息。
- 错误映射为 `AppError(code, message, retryable)`；401/403/409/422 有固定处理策略。
- 原生客户端使用移动 Bearer 会话，不复用 Web 的 Cookie + CSRF；契约要求写操作携带的 `X-Qianshu-CSRF: 1` 固定头由 Networking 自动注入。
- 请求头统一携带 `X-Client-Version`、`X-Client-Platform`、`X-Contract-Version`（具体名称以鉴权评审和契约文档为准）。
- 令牌只存 Keychain；日志、崩溃信息与界面不得输出令牌、密码或完整敏感请求体。

## 6. 持久化与离线

- Keychain：访问令牌、刷新令牌（实现阶段按评审结论确定）。
- 本地缓存：需要时使用 SwiftData 或 Core Data；当前骨架阶段不引入。
- 切换账号必须清空所有用户相关缓存；禁止跨用户复用本地数据。
- 写操作离线队列只在具备幂等键与冲突处理方案后引入；一期不做离线写队列。

## 7. 配置与环境

| Scheme | Bundle ID | 显示名 | API 环境 | 用途 |
| --- | --- | --- | --- | --- |
| `Debug` | `com.liguangda.qsdms.dev` | 千树DMS开发版 | 本地 / 测试 | 本地运行与调试 |
| `Staging` | `com.liguangda.qsdms.test` | 千树DMS内测版 | 测试环境（环境标签「内测环境」） | TestFlight 内测 |
| `Release` | `com.liguangda.qsdms` | 千树DMS | 生产环境 | App Store 正式发布 |

- 环境、Bundle ID、显示名与 API Base URL 均由 xcconfig 注入 `Info.plist`；禁止在代码中写死生产地址或密钥。
- `Debug` 可使用本地 `http://127.0.0.1:3000`；`Staging` / `Release` 的地址在发布前按环境配置，不进入调试构建。
- 生产 App Store 名称使用 `千树DMS`；`Staging` 的显示名与 App Store Connect 记录目标名称为 `千树DMS内测版`；本地 Debug 不建 App Store Connect 记录。

## 8. 非目标

- 不使用 WebView / WKWebView 承载业务页面。
- 不支持 iPad 布局与横屏。
- 首期不做繁体中文本地化。
- 首期不做 APNs 系统推送（通知先用站内 Inbox + 企业微信；APNs 二期按通知规范引入）。
- 不做离线写操作与复杂同步。
- 不重写 Web 管理端，不做 Android 客户端。
