# 千树 DMS iOS 界面设计规范

| 项目 | 说明 |
| --- | --- |
| 状态 | 当前有效；`ios-v0.0.1` 及后续 iOS 界面实施基线 |
| 适用范围 | `ios/App`、`ios/Packages/DesignSystem`、iOS 业务页面与预览/验收 |
| 相关文档 | [iOS 架构](./iOS架构.md)、[iOS 开发规范](./iOS开发规范.md)、[iOS 发版与部署](./iOS发版与部署.md)、[UI 设计规范与页面开发指南](../前端文档/UI设计规范.md) |
| 参考基线 | Apple Human Interface Guidelines、Liquid Glass 官方文档；开源 Agent Skill 仅作参考，不作为项目依赖 |

## 1. 定位与原则

千树 DMS iOS 是面向内部业务人员的原生工具应用，不是 Web 管理端的等比缩小版，也不是面向消费者的展示型 App。

- **原生优先**：使用 SwiftUI 与 iOS 26 系统控件；不使用 WebView；导航、表单、弹窗、键盘和材料优先遵循 HIG。
- **任务优先**：首屏明确回答“这是什么页面、当前状态是什么、下一步能做什么”；不堆叠说明文字与装饰元素。
- **克制且有密度**：以字号、字重、间距和语义色建立层级；不使用营销式大标题、装饰渐变、持续动画或重复卡片。
- **状态明确**：加载、提交、空态、错误、无权限、禁用和成功都要有明确文字反馈，不能只依赖颜色、图标或动画。
- **品牌服从系统**：品牌绿只作为强调色和主操作色；系统背景、文字、分割线、警告/错误色使用语义色，不把品牌绿等同于所有“成功”状态。
- **移动端重排**：不复用 Web 的表格、抽屉、菜单树与高密度工具栏；按手机单手操作和纵向阅读重排信息。

从 Web 端继承的内容：

- 品牌绿、克制的信息层级、明确的状态反馈和业务文案口径；
- 金额带币种、单号和日期使用等宽数字、状态与动作以服务端语义为准；
- 不隐藏关键业务含义，不用颜色替代文字。

不从 Web 端照搬的内容：

- 桌面端 Fa/Qs 组件、Arco Design Vue、表格/抽屉和复杂筛选栏；
- Noto Sans SC / Noto Sans Mono 本地字体与 Web 字号体系；
- 356 个页面的导航结构与桌面断点。

## 2. 平台基线（iOS 26）

| 项目 | 约束 |
| --- | --- |
| 最低系统 | iOS 26；构建使用 Xcode 26.6、iOS 26.5 SDK |
| 设备 | 仅 iPhone、仅竖屏；不支持 iPad 布局与横屏 |
| 语言 | 仅 zh-Hans；不创建 zh-Hant 本地化 |
| 技术 | SwiftUI；最低部署目标与工程配置见 `ios/project.yml`、`ios/Config/Shared.xcconfig` |
| 外观 | 跟随系统亮色/暗色；页面与组件不得只适配单一外观 |

### 2.1 Liquid Glass 与系统材料

- 导航栏、工具栏、Tab Bar、Sheet、Alert 等优先使用系统控件，默认由 iOS 26 应用 Liquid Glass 与系统材料。
- **不要在内容层滥用玻璃/材质**：列表、表单、正文卡片、登录表单主体使用系统背景或纯色表面；玻璃效果只用于系统控件、导航与短暂浮层。
- 不全局覆盖系统导航栏、Tab Bar、按钮和开关外观来“仿 iOS”；确需定制时只调整品牌 tint、背景与可读性。
- 尊重 Reduce Transparency、Reduce Motion、Increase Contrast；系统关闭透明效果时自动退回纯色表面，不额外叠加半透明遮罩。
- 当前基线是 iOS 26；不要直接使用 iOS 27 专属 API 或设计资源。Apple Design Resources 中 iOS 27 内容只作为后续升级参考。

### 2.2 触控与反馈

- 所有可点击控件最小 44×44pt；相邻操作保持至少 8pt 间距。
- 主要操作使用系统按钮/自定义 `Qs` 按钮；不使用 hover 作为唯一反馈。
- 触感反馈克制：提交成功、错误、确认操作可按需使用轻触感；不连续震动。
- 转场使用系统导航动画与短时淡入/位移；开启 Reduce Motion 时移除自定义动画。

## 3. 色彩与外观

### 3.1 品牌色与语义色

所有颜色统一由 `ios/Packages/DesignSystem` 暴露的语义令牌提供；业务 View 不得直接写 `Color(hex:)`、`UIColor(...)` 或散落色值。

| Token | Light | Dark | 用途与约束 |
| --- | --- | --- | --- |
| `brand` | `#008236` | `#30D158` | 品牌强调、主操作背景、链接/选中态；与 Web 主色同源，暗色采用 iOS 系统绿基调 |
| `onBrand` | 白色 | 黑色 | 位于 `brand` 填充上的文字/图标；保证对比度 |
| `background` | 系统背景 | 系统背景 | 页面主背景，使用 `systemBackground` 语义色 |
| `secondaryBackground` | 系统次级背景 | 系统次级背景 | 表单分组、次级区域，使用 `secondarySystemBackground` |
| `groupedBackground` | 系统分组背景 | 系统分组背景 | Form/设置列表底色，使用 `systemGroupedBackground` |
| `surface` | 系统次级背景 | 系统次级背景 | 通用次级表面，使用 `secondarySystemBackground`；避免额外渐变和重阴影 |
| `groupedSurface` | 白色 | 深灰 | 分组背景上的卡片与输入框表面，使用 `secondarySystemGroupedBackground`，保证亮暗外观都与底色可区分 |
| `cardShadow` | 黑色 8% | 黑色 8% | 卡片轻阴影；亮暗统一低透明度黑色，避免深色模式出现白色泛光 |
| `textPrimary` | 系统主文字 | 系统主文字 | 标题、正文、关键值，使用 `label` |
| `textSecondary` | 系统次文字 | 系统次文字 | 说明、辅助信息，使用 `secondaryLabel` |
| `textTertiary` | 系统弱文字 | 系统弱文字 | 占位符、非关键元信息，使用 `tertiaryLabel` |
| `separator` | 系统分割线 | 系统分割线 | 列表/表单分割，使用 `separator`；不把分割线当卡片边框滥用 |
| `error` | 系统红 | 系统红 | 错误、危险操作、校验失败；使用 `systemRed` |
| `warning` | 系统橙 | 系统橙 | 警告、待处理提醒；使用 `systemOrange` |
| `success` | 系统绿 | 系统绿 | 成功状态；与 `brand` 语义区分，不因颜色接近而混用 |
| `info` | 系统蓝 | 系统蓝 | 中性提示/信息；使用 `systemBlue` |

约束：

- 正常文字对比度不低于 4.5:1，大号文字与 UI 控件边界不低于 3:1；亮暗两套都必须检查。
- 品牌色不用于大面积背景、正文长段落或所有状态标签；主操作每屏只保留一个视觉主按钮。
- 状态不能只靠颜色表达，必须同时提供文字、图标或语义标签。
- 颜色令牌的实现值可由 Asset Catalog 或 `Color(uiColor:)` 动态提供；修改 Light/Dark 值必须同步更新本表与 `DesignSystem`。

### 3.2 深浅色与背景

- 默认跟随系统外观，不提供应用内“强制亮色”开关；v0.0.1 不实现主题切换入口。
- 登录与个人中心可使用 `groupedBackground` 叠加低透明度 `brand` 弧形浅底（`BrandBackgroundView`），不使用大面积渐变、插画背景或玻璃叠玻璃。
- 表单分组使用 `groupedBackground` + `groupedSurface` 或系统 `Form` 分组样式；卡片最多一层 `cardShadow`，不堆叠多层阴影。
- 登录/改密等身份相关屏幕不得使用易造成“可编辑/可点击”误解的装饰背景。

## 4. 字体与排版

### 4.1 字体选择

- 使用 iOS 系统字体：英文/数字为 SF Pro，中文自动回退苹方（PingFang SC）；等宽场景使用 SF Mono。
- v0.0.1 不内嵌 Noto Sans SC / Noto Sans Mono：减少包体、保持原生中文渲染与 Dynamic Type，品牌一致性通过 Logo、品牌色与留白实现。
- 不使用自定义字体文件；如未来确需品牌字体，必须单独评估许可证、包体和 Dynamic Type 表现。

### 4.2 语义排版角色

| 场景 | SwiftUI 角色 | 字重与用法 |
| --- | --- | --- |
| 登录品牌标题 | `.largeTitle` 或 `.title` | `.bold()`，仅用于登录页品牌主标题 |
| 页面标题 | `.title2` | `.semibold()`；改密页、账号页标题 |
| 分区/表单标题 | `.headline` | `.semibold()`；不靠全大写英文制造层级 |
| 正文与输入内容 | `.body` | 默认字重；表单输入、说明正文 |
| 次级说明/辅助信息 | `.subheadline` 或 `.footnote` | `textSecondary`；环境信息、错误补充说明 |
| 按钮文字 | `.headline` | 主按钮 `.semibold()`；次按钮 `.medium()` |
| 错误/校验文字 | `.footnote` | `error` 色 + 文字语义，不只变色 |
| 金额、单号、日期、数量 | `.body` / `.footnote` + `.monospacedDigit()` | 金额/单号可用 `.fontDesign(.monospaced)`；右对齐或统一列宽；使用 `tabular-nums` 语义 |
| 标签/状态 | `.caption` 或 `.footnote` | `.medium()`；保证最小可读字号，不缩小到 10pt 以下 |

约束：

- 所有文字使用语义文本样式，禁止在正文与表单中写死 `font(.system(size: 13))` 等固定字号；需要缩放布局时使用 `@ScaledMetric`，不要缩放正文替代 Dynamic Type。
- 支持 Dynamic Type 从默认到辅助功能大字号；大字号下页面必须可滚动，字段标签与按钮文字不能截断或重叠。
- 中文正文正常使用系统字体，不将普通中文设为 Mono；单号、金额、日期等数据才使用等宽数字/等宽字体。
- 密码、用户名输入保持系统默认大小写与自动纠错关闭；密码字段使用安全输入。

## 5. 布局、间距与触控

### 5.1 间距与尺寸

| Token | 值 | 用途 |
| --- | --- | --- |
| `spacing.xs` | 4pt | 图标与文字紧邻间距 |
| `spacing.sm` | 8pt | 标签与控件、列表行内间距 |
| `spacing.md` | 12pt | 常规控件间间距 |
| `spacing.lg` | 16pt | 页面边距、字段组间距、卡片内边距 |
| `spacing.xl` | 24pt | 页面主要分区间距 |
| `spacing.xxl` | 32pt | 登录页品牌区与表单区的大间距 |
| 页面水平边距 | 16pt | 所有 iPhone 页面统一；安全区域外不硬编码 |
| 主按钮高度 | 50pt | 登录/改密等表单主操作；最小不得低于 44pt |
| 紧凑控件高度 | 44pt | 图标按钮、设置行、次要操作 |
| 圆角 | 8/12/16pt | 小控件 8pt、输入框/按钮 12pt、卡片 16pt；系统 Sheet/Alert 跟随系统 |

- 以 8pt 为基础网格；页面内边距优先通过 `safeAreaPadding` / `padding(.horizontal, 16)`，不硬编码状态栏、刘海或 Home Indicator 高度。
- 表单页面使用纵向单列；字段标签在上、输入框在下，错误文字紧跟字段下方；不要做复杂多列表单。
- 长内容使用 `ScrollView`；底部固定操作使用 `safeAreaInset(edge: .bottom)`，避免被键盘和 Home Indicator 遮挡。
- 键盘弹出时保证当前输入框可见；支持点击空白/键盘 Done 收起；不要让键盘遮住主按钮或错误提示。

### 5.2 触控与手势

- 点击区域最小 44×44pt；图标按钮通过 `contentShape` 扩大命中区域，不使用小于 44pt 的裸图标。
- 主要操作放在拇指易达区域；登录/改密页主按钮全宽。
- 不依赖长按、双击、滑动删除等隐藏手势完成关键操作；关键动作必须有可见控件。
- 返回使用系统导航返回；不自定义遮挡系统返回手势的容器。

## 6. 基础组件规范（v0.0.1）

组件归属 `ios/Packages/DesignSystem`，只负责视觉、交互状态与无障碍，不包含网络、会话或业务规则。业务页面通过组合组件完成布局。

### 6.1 组件清单

| 组件 | 必需能力 | 状态要求 |
| --- | --- | --- |
| `QsTextField` | 标签、可选标签/前置图标、占位、输入内容、辅助说明、错误文字、键盘类型、提交键、焦点管理 | 默认/聚焦/禁用/错误/只读 |
| `QsSecureField` | 安全输入、可选标签/前置图标、显示/隐藏密码切换、`textContentType`、密码自动填充 | 默认/聚焦/禁用/错误/可见切换 |
| `QsPrimaryButton` | 全宽主操作、文字、可选前置/尾部图标、加载态 | 默认/按下/加载/禁用；加载时禁止重复提交 |
| `QsSecondaryButton` | 次级操作、描边/浅底、文字、可选图标 | 默认/按下/禁用 |
| `QsDestructiveButton` | 退出全部登录等危险操作、可选图标 | 默认/确认弹窗/禁用 |
| `QsInlineError` | 字段级错误或页面级说明 | 单行/多行/可朗读 |
| `QsErrorBanner` | 表单级错误（网络/429/503/401） | 可关闭/可重试/带图标与文字 |
| `QsLoadingView` | 启动恢复会话或页面加载 | 明确 loading 文案，避免空白页 |
| `QsEmptyState` | 图标、标题、说明、可选操作 | 仅空数据时使用，不替代错误态 |
| `QsSettingsRow` | 标题、副标题、值、图标、图标着色、右箭头/操作 | 默认/禁用/可点击 |
| `QsConfirmationDialog` | 退出全部登录等危险确认 | 使用系统 Alert/ConfirmationDialog，不手写假系统弹窗 |

### 6.2 表单与输入规则

- 所有输入框必须有可见标签或可访问标签；占位符不能替代标签。
- 用户名：`.textContentType(.username)`、关闭自动大写/自动纠错、`submitLabel(.next)`。
- 密码：`.textContentType(.password)`（登录）或 `.newPassword`（改密）；安全输入默认隐藏，显示/隐藏按钮带可访问名称。
- 字段校验错误放在字段下方；提交时优先聚焦第一个错误字段；错误不因用户修改而闪烁消失，应在重新校验后更新。
- 提交中禁用输入与按钮，显示进度；失败后保留已输入内容（密码按安全策略可保留或清空，需在实现中一致）。
- 不在客户端重复实现服务端密码复杂度规则；展示服务端返回的 `PASSWORD_POLICY_VIOLATION` / `PASSWORD_MUST_DIFFER` 文案，前端只做必要空值与确认密码一致性校验。

### 6.3 按钮与弹窗

- 每屏最多一个 `QsPrimaryButton`；取消/次要操作使用 `QsSecondaryButton` 或系统 `.cancel`。
- 加载态按钮显示进度指示，禁用重复点击；不要先关闭页面再提示失败。
- 退出全部登录、危险/不可逆动作必须二次确认，使用系统 `confirmationDialog` 或 `alert`；确认文案明确说明影响范围。
- 普通信息提示使用行内 Banner 或系统 Alert，不引入自定义 HUD 和层层嵌套弹窗。

## 7. 页面模式与 v0.0.1 范围

### 7.1 登录页

结构：

```text
安全区
  ├─ 品牌区：品牌图标 / 千树DMS / 内部业务管理系统
  ├─ 登录卡片（白色圆角卡片，带轻描边与轻阴影）
  │   ├─ 欢迎登录标题与简短说明
  │   ├─ 带标签图标的用户名输入（输入框前置 person 图标）
  │   ├─ 带标签图标的密码安全输入（输入框前置 lock 图标与显隐切换）
  │   ├─ 记住账号复选框 + 联系管理员
  │   ├─ 错误 Banner（服务端/网络错误时显示）
  │   └─ 登录主按钮（全宽，尾部箭头）
  ├─ 卡片下方居中提示语
  └─ 底部：分割线 + 实心环境胶囊（开发/测试/生产）+ 版本号
```

- 品牌区与登录卡片之间保留约 96pt 顶部呼吸空间（大字号下收紧到 32pt）；页面背景使用低透明度品牌色浅底。
- 记住账号：默认勾选；登录成功后把**用户名**（不保存密码或 token）与勾选状态写入本地 `UserDefaults`，下次启动预填；取消勾选并成功登录后清除已保存用户名；登录失败不覆盖已保存值。
- 联系管理员：点击弹出系统 Alert，提示联系系统管理员重置密码或处理账号问题；不提供自助找回密码入口。
- 不提供自助注册、第三方登录；账号由管理员维护。
- 登录请求进行中：禁用输入和按钮，按钮显示加载态。
- 成功：保存 token 到 Keychain，进入已登录状态；如果 `mustChangePassword=true`，立即进入强制改密页。
- `INVALID_CREDENTIALS`：清空密码、保留用户名，在卡片内显示统一错误（无重试按钮），不提示“用户名不存在/密码错误”区别。
- `AUTH_RATE_LIMITED`：显示服务端/统一限流文案，保留输入，避免重复自动提交。
- `503` 或网络错误：显示可重试 Banner，不丢输入。
- 不显示 token、请求体、服务器地址等调试信息；环境标识仅用于区分开发/测试/生产。

### 7.2 强制改密页与修改密码页

- 触发：登录响应或 `/api/mobile/auth/me` 返回 `mustChangePassword=true`；在改密成功前不能进入业务页面。
- 字段：**新密码**、**确认新密码**；强制改密模式下不要求当前密码（服务端以受限 Session 作为准入）。
- 正常账号主动改密时：增加**当前密码**字段，以全屏 Sheet + 导航栏标题呈现，提交 `/api/mobile/auth/password/change`。
- 两种模式共用卡片式表单、带图标标签/前置图标与全宽箭头主按钮；强制模式保留紧凑品牌头部与当前账号提示。
- 密码输入使用 `.newPassword`；显示密码策略提示（长度/规则以服务端为准）；确认密码不一致在本地提示，不发起请求。
- 成功后：用响应中的新 token 替换 Keychain，更新会话与用户状态；强制模式直接进入四 Tab 主界面（首页），正常模式在 Sheet 内展示成功态（密码已修改 + 完成）。
- 错误码映射：`CURRENT_PASSWORD_INVALID` 定位到当前密码并清空；`PASSWORD_MUST_DIFFER` / `PASSWORD_POLICY_VIOLATION` 定位到新密码。
- 提交中禁用输入与取消、禁止下滑关闭；提供“退出登录”，避免用户无法退出当前账号；不在改密页展示业务入口。

### 7.3 个人中心

个人中心不占底部 Tab，由首页导航栏右上角图标压栈进入；页面使用外层首页的 `NavigationStack`，不自建导航栈，不放置不可点击的占位入口：

- 大标题「个人中心」与轻品牌浅底。
- 资料卡：绿色圆形首字头像；`displayName`、`@username`；环境胶囊（浅色底 + 语义色文字）与权限胶囊（「已授权 N 项权限」，0 项显示「暂无可用权限」）；不自行判断角色，不把权限码直接当中文界面文案。
- 「登录与安全」卡片：卡片内分区标题与分割线，行图标使用品牌绿；包含修改密码（打开正常改密 Sheet）与退出当前登录（调用 `logout`，失败也先清理本地 token 并回登录页）。
- 「应用信息」卡片：版本号。
- 「退出全部登录」：带退出图标的浅红按钮；二次确认后调用 `logout-all`，成功后清理本地 token 并回登录页；失败在当前页显示可重试 Banner。
- 401/409 时统一清理 Keychain 并回登录页，分别提示“登录已失效，请重新登录”/“登录状态已变化，请重新登录”；不保留上一个用户的业务数据。

### 7.4 启动与会话恢复

- 启动先显示简洁 Loading 状态，读取 Keychain 后调用 `/api/mobile/auth/me`；无本地 token 直接显示登录页，不闪现已登录页面。
- 恢复成功：根据 `mustChangePassword` 决定进入强制改密页或四 Tab 主界面（首页）。
- 恢复失败：401 清理会话并回到登录页；网络/503 显示错误与重试入口，不误判为未登录而清空 token（仅 401/会话失效时清理）。
- 所有页面状态由 `AppSession` 统一驱动，不在 View 内各自维护 token。

### 7.5 主导航壳（四 Tab）

- 登录后固定四个一级 Tab，顺序为 **首页 / 通知 / 业务 / 社群**；不在客户端按角色增删 Tab，内容可见性与能力由权限决定。
- 每个 Tab 持有独立 `NavigationStack`；首页是默认落点，个人中心由首页右上角图标压栈进入。
- 通知 Tab 的未读角标由共享 `NotificationBadgeStore` 提供，接口接入前未读数为 0 时不显示角标；退出登录需重置。
- 当前正式壳版本的四个 Tab 内容先使用明确的空态占位（说明后续版本提供），不放置模拟数据或不可点击的假入口；公告、业绩、通知、业务目录与社群帖子按数据接口分批接入。

## 8. 状态、错误与反馈

### 8.1 状态模型

页面至少覆盖：

- `idle`：初始可操作；
- `loading`：首次加载或恢复会话；
- `submitting`：表单提交中（按钮 loading + 输入禁用）；
- `empty`：无数据（仅业务列表/结果使用时）；
- `error`：网络、服务端或校验失败，带可执行动作（重试/返回/修改输入）；
- `success`：清晰反馈或状态切换；不依赖短暂 Toast 作为唯一结果。

### 8.2 错误展示

- 优先使用服务端 `ApiError.message` 与字段错误；不把 `code`、`requestId`、异常堆栈直接展示给业务用户。
- 字段级 `fieldErrors` 映射到对应输入框；无法归属的字段错误汇总为表单级 Banner。
- 网络超时/断网：文案说明“网络异常，请检查后重试”，提供重试；不自动无限重试。
- 401：清理会话并回登录页；403 `PASSWORD_CHANGE_REQUIRED`：进入强制改密页；409：提示状态已变化并刷新/重新登录；429：提示稍后重试；503：提示服务暂时不可用并允许重试。
- 错误显示在页面内稳定位置，不使用阻塞式弹窗作为所有错误的默认形式；只有需要用户确认的系统级操作才使用 Alert/ConfirmationDialog。

## 9. 无障碍与系统设置

- **Dynamic Type**：使用语义字体；在默认、最大辅助字号下检查登录、改密、账号页；表单可滚动，不截断关键文字。
- **VoiceOver**：输入框有标签与必填/错误提示；按钮有明确名称；图标按钮必须有 `accessibilityLabel`；错误出现时通过无障碍通知/可读文案及时播报。
- **点击区域**：所有可操作元素 44×44pt 以上；可点击行使用 `contentShape`。
- **对比度**：正文 ≥ 4.5:1，大字号/控件边界 ≥ 3:1；不只用颜色表达状态。
- **系统辅助设置**：支持 Reduce Motion、Reduce Transparency、Increase Contrast；关闭透明时使用不透明表面，关闭动态效果时移除自定义动画。
- **键盘**：支持外接键盘与系统密码自动填充；焦点顺序符合从上到下、从字段到主按钮。
- **安全**：不在界面、日志、崩溃信息、剪贴板或可访问性标签中泄露 token、密码、完整请求体；密码显示切换不改变 VoiceOver 的安全语义。
- **语言**：仅 zh-Hans；界面文案使用清晰中文业务语言，不直接展示英文权限码、状态枚举或内部错误码。

## 10. 数据展示与业务页面基线

本节为后续 `ios-v0.0.2+` 业务页面的统一约束，v0.0.1 不实现业务页面，但基础令牌需为其预留：

- 金额：服务端 string 转为 `Decimal`，不使用 `Double`；显示币种（TWD/MYR/CNY），金额使用等宽数字；不自行换算汇率。
- 状态：使用服务端状态值与文案语义，状态标签同时显示文字；`allowedActions` 驱动操作，不在客户端复制状态机。
- 单号/日期：单号使用等宽字符；日期遵循服务端业务时区 `Asia/Shanghai`；相对时间与绝对时间区分清楚。
- 长文本：标题/备注支持多行与截断提示；重要业务字段不被单行截断。
- 列表：优先系统 `List` 或轻量卡片；不做桌面表格；每行只保留一个主操作与必要次要入口。
- 图片/附件：使用系统照片选择/预览能力，失败态明确；不在页面展示未授权资源 URL。

## 11. DesignSystem 落地与代码边界

`ios/Packages/DesignSystem` 已按本规范实现基础令牌与组件（2026-12-23）；`AppTheme.brand` 仅保留为骨架兼容入口并指向 `AppColor.brand`：

```text
DesignSystem/
├── AppColor.swift        # 语义颜色令牌与亮暗适配
├── AppTypography.swift   # 语义字体角色（优先直接使用系统 Text Style）
├── AppSpacing.swift      # 间距、圆角、控件高度
├── Components/
│   ├── QsFieldChrome.swift      # 表单字段共用外壳（内部）
│   ├── QsTextField.swift
│   ├── QsSecureField.swift
│   ├── QsButton.swift           # QsButton / Primary / Secondary / Destructive
│   ├── QsInlineError.swift
│   ├── QsErrorBanner.swift
│   ├── QsLoadingView.swift
│   ├── QsEmptyState.swift
│   ├── QsSettingsRow.swift
│   └── QsConfirmationDialog.swift
└── Previews/             # 亮/暗、大字体、错误/禁用状态
```

约束：

- `ios/App/Components` 维护无业务模型的共用视图：`BrandMarkView`（品牌图标裁切与阴影）、`EnvironmentBadge`（环境胶囊，subtle/solid 两种样式）、`BrandBackgroundView`（品牌浅底背景）、`CardSurface`（卡片表面、描边与轻阴影）。
- `DesignSystem` 不依赖 `Networking`、`Auth`、业务模型、`SwiftUI` 之外的框架；不发起网络请求、不读取 Keychain。
- 业务 View 不得写死颜色、圆角、间距或自定义字体；只组合 `Qs` 组件与系统控件。
- 组件必须提供亮/暗、默认/错误/禁用预览；涉及表单的组件必须在最大 Dynamic Type 下验证。
- 不引入第三方 UI 组件库作为 `ios-v0.0.1` 依赖；保持原生 SwiftUI 与系统行为一致。后续确有复杂组件需求时再单独评估。
- 系统图标统一使用 SF Symbols；品牌图标/Logo 作为 Asset Catalog 资源维护，不为每个操作自造 SVG。
- `ios/App/Assets.xcassets/AppIcon.appiconset` 已补充 1024×1024 正式图标（纯白背景、无透明通道、Logo 约 70% 画布，系统负责裁切圆角）；替换图标时保持无透明、sRGB 与安全边距，图标、启动页和品牌资产不得含敏感信息。

## 12. 视觉验收清单

提交 UI 变更前核对：

- [ ] 使用 `DesignSystem` 语义令牌，无散落 hex/Color 常量。
- [ ] 亮色、暗色和默认/最大 Dynamic Type 预览通过；无截断、溢出和键盘遮挡。
- [ ] 所有可点击区域 ≥ 44×44pt；图标按钮有可访问名称。
- [ ] 加载、提交、错误、空态、禁用状态完整；提交中防重复点击。
- [ ] 错误文案可读、可被 VoiceOver 感知；不展示内部错误码与堆栈。
- [ ] 登录/改密表单标签、键盘类型、密码自动填充与提交行为符合第 6、7 节。
- [ ] 无 WebView、无桌面表格/抽屉布局、无第三方 UI 库硬依赖。
- [ ] 页面只组合 `DesignSystem` 与系统控件，不把业务逻辑写入组件。
- [ ] 新增/修改的 UI 文档与 `docs/文档索引.md` 同步。

## 13. 参考来源

以下资源用于编写本规范时的原则核对，不自动安装为 Agent Skill 或项目依赖：

- [Apple Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/)
- [Apple Design Resources](https://developer.apple.com/design/resources/)
- [Liquid Glass 官方总览](https://developer.apple.com/documentation/technologyoverviews/liquid-glass)
- [Adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass)
- [HIG Materials](https://developer.apple.com/design/human-interface-guidelines/materials)
- [SF Symbols](https://developer.apple.com/sf-symbols/)
- [wshobson/agents: mobile-ios-design](https://github.com/wshobson/agents/blob/main/plugins/ui-design/skills/mobile-ios-design/SKILL.md)（MIT；HIG/SwiftUI 基础规则参考）
- [OpenDesign mobile-ios-design](https://open-design.ai/zh/skills/mobile-ios-design/)（上述 Skill 的目录页）
- [ivan-magda/mobile-design-skills](https://github.com/ivan-magda/mobile-design-skills)（MIT；iOS 26 设计原则与反模式参考）
- [dpearson2699/swift-ios-skills](https://github.com/dpearson2699/swift-ios-skills)（PolyForm Perimeter 1.0.0；仅作 SwiftUI 主题参考，版本需另行核对）

优先顺序：Apple 官方 HIG/Liquid Glass > 本项目规范 > 开源 Skill 参考。外部 Skill 的版本、许可证与 API 假设不构成本项目必须遵循的契约。
