# 千树 DMS iOS 界面设计规范

| 项目 | 说明 |
| --- | --- |
| 状态 | 当前有效；2026-12-24 起按外部 DESIGN.md 视觉语言改写 |
| 适用范围 | `ios/App`、`ios/Packages/DesignSystem`、iOS 业务页面与预览/验收 |
| 相关文档 | [iOS 架构](./iOS架构.md)、[iOS 开发规范](./iOS开发规范.md)、[iOS 发版与部署](./iOS发版与部署.md)、[UI 设计规范与页面开发指南](../前端文档/UI设计规范.md) |
| 视觉首要参考 | [Design System Inspiration of Apple — iOS 26 Liquid Glass](https://stringers.io/brands/md/apple.md)（第三方视觉参考卡，不是 Apple 官方文档）；[4 屏参考图](https://stringers.io/brands/refs-zh/apple.jpg) 仅用于比例与密度校准 |
| 平台基线 | Apple Human Interface Guidelines、Liquid Glass 官方文档；iOS 26 |

## 1. 定位与原则

千树 DMS iOS 是面向内部业务人员的原生工具应用，不是 Web 管理端的等比缩小版，也不是面向消费者的展示型 App。

### 1.1 准则优先级

1. **外部 DESIGN.md 的视觉语言**：色彩角色、玻璃材质、同心几何、字体层级、密度与反模式；发生视觉冲突时以它为准。
2. **本规范的业务与工程规则**：状态、错误处理、权限、登录/改密、安全、无障碍与工程边界。
3. **Apple HIG / iOS 平台能力**：系统控件行为、键盘、手势、无障碍；不改动外部视觉，只补外部文档未覆盖的实现约束。
4. **4 屏参考图**：只校准比例与视觉密度，不作为品牌、图标、文案或业务素材来源。

### 1.2 核心原则

- **两层不混合**：内容层（列表、卡片、表单、文本、图表）使用接近不透明的白色表面；控制层（顶部圆按钮、返回圆、分段胶囊、浮空主操作、输入浮层、Tab Bar）使用 Liquid Glass。内容卡片、列表行永远不做玻璃。
- **空气背景**：所有页面统一使用低对比 air mesh 背景，不使用纯白页面或平灰页面；登录、改密、个人中心、空态、加载、错误页同样适用。
- **内容滚入玻璃层**：内容持续滚动到顶栏与 Tab Bar 下方，由系统滚动边缘与玻璃折射建立深度。
- **数据是主角**：大号、等宽、半粗数字承载核心数据；用字重、墨色与钛灰建立层级，品牌绿与 Web 语义色承担品牌识别与状态语义。
- **克制且明确**：每屏最多一个品牌绿主操作；危险操作用 Web 危险红；状态、加载、提交、空态、错误、禁用必须同时有文字与视觉反馈，不依赖颜色或动画。
- **移动端重排**：不复用 Web 的表格、抽屉、菜单树与高密度工具栏；按单手操作与纵向阅读重排信息。

### 1.3 品牌与合规边界

- 品牌绿 `#008236`（暗色 `#30D158`）用于主操作、选中态、链接、头像、图标与成功标签；不用于大面积页面背景或长段落正文。
- 状态标签对齐 Web `status-tag-tone`：品牌绿（成功）、琥珀（警示）、Web 危险红（失败/作废）、天蓝（信息）与中性；颜色只用于小面积表达。
- 只借鉴外部文档的设计语言与系统能力；不使用 Apple 商标、Logo、产品截图、Apple Design Resources 素材。
- 不复制参考图中的船只品牌、图标、航线、文案或业务内容；不把 “Apple-inspired” 等表述用于 App 界面或 App Store 文案。
- 外部文档是第三方资料，本项目规范为自有改写，不整段复制其正文。

## 2. 平台基线（iOS 26）

| 项目 | 约束 |
| --- | --- |
| 最低系统 | iOS 26；构建使用 Xcode 26.6、iOS 26.5 SDK |
| 设备 | 仅 iPhone、仅竖屏；不支持 iPad 布局与横屏 |
| 语言 | 仅 zh-Hans；不创建 zh-Hant 本地化 |
| 技术 | SwiftUI；最低部署目标与工程配置见 `ios/project.yml`、`ios/Config/Shared.xcconfig` |
| 外观 | 亮色为 1:1 视觉基准，暗色按同一视觉语言派生；跟随系统，不做应用内强制亮色开关 |
| 来源边界 | 只通过 HTTP 与 `ios/Contract/openapi.json` 契约协作；不引用 `server/`、`web/` 源码 |

### 2.1 Liquid Glass 与系统材料

- 使用 iOS 26 Liquid Glass 系统能力；不手绘玻璃渐变、不叠加自定义阴影或边框模拟玻璃。
- 玻璃只用于控制层，且每屏覆盖率 **≤ 15%**，始终位于边缘（顶部、底部、角落或短暂浮层）。
- 相邻玻璃控件放入同一个 `GlassEffectContainer(spacing: 8–12)`，共享光照与形变；所有可点击玻璃加 `.interactive()`。
- 分段胶囊的选中项使用实心品牌绿胶囊，不嵌套第二层玻璃；内容卡片、列表行、表单主体使用不透明表面。
- 主要页面采用自定义玻璃顶栏：左侧仅显示大标题，**不显示标题上方的小字**（日期、环境等 caption 一律移除），右侧 44pt 玻璃圆按钮；压栈页左侧玻璃返回圆；无顶栏背景与硬分割线，滚动边缘使用 `.scrollEdgeEffectStyle(.soft, for: .top)`。
- 原生 `TabView`、Sheet、Alert、confirmationDialog、键盘与安全区域行为保持系统实现，不手写假系统弹窗。
- 尊重 Reduce Transparency、Reduce Motion、Increase Contrast：关闭透明时玻璃退回不透明表面（`tile` 或 `brand`），关闭动态效果时移除自定义动画。

### 2.2 触控与反馈

- 所有可点击控件最小 44×44pt；相邻操作至少 8pt 间距；玻璃圆按钮视觉直径 44pt。
- 主要操作使用 `QsPrimaryButton`（品牌绿胶囊，54pt）；危险操作使用 `QsDestructiveButton`（Web 危险红胶囊，52pt）；次要操作为 regular glass 胶囊或品牌绿文本链接；不使用 hover 作为唯一反馈。
- 触感反馈克制：提交成功、错误、确认操作可按需使用轻触感；不连续震动。
- 转场使用系统导航动画与短时淡入/位移；开启 Reduce Motion 时移除自定义动画。

### 2.3 API 验证要求

以下 iOS 26 API 在写入实现前必须在当前 Xcode 26.6 / iOS 26.5 SDK 与最低 iOS 26.0 目标下编译及模拟器验证：`MeshGradient`、`GlassEffectContainer`、`.glassEffect(_:in:)`、`.buttonStyle(.glass / .glassProminent)`、`.scrollEdgeEffectStyle(_:for:)`、`.safeAreaBar(edge:)`、`ConcentricRectangle`。若 API 签名或可用性不符，采用最接近的系统等效实现并同步更新本规范。

## 3. 色彩与外观

所有颜色统一由 `ios/Packages/DesignSystem` 暴露的语义令牌提供；业务 View 不得直接写 `Color(hex:)`、`UIColor(...)` 或散落色值。

### 3.1 色彩令牌

| Token | 亮色 | 暗色 | 用途与约束 |
| --- | --- | --- | --- |
| `air` | `#F3F4F6` | `#0E0F12` | 所有页面空气底；不是纯白，不是平灰 |
| `airIce` | `#E4ECF4` | `#101923` | air mesh 冷色控制点 |
| `airSilver` | `#F1EEEA` | `#171614` | air mesh 暖侧控制点 |
| `airMint` | `#E3F0EA` | `#0F1B16` | air mesh 低角控制点 |
| `surface` | `#FFFFFF @ 0.90` | `#1C1C1E @ 0.90` | 内容卡片与分组卡表面（0.86–0.94 范围） |
| `tile` | `#F4F4F6` | `#2C2C2E` | 卡片内嵌块、图标槽、输入框、图表井 |
| `ink` | `#111114` | `#F5F5F7` | 标题、数字、正文、图表主线 |
| `titanium` | `#63636A` | `#A1A1A8` | 次级文字、说明、未选中标签 |
| `titanium2` | `#9C9CA3` | `#7E7E86` | 禁用态、装饰性弱图标（不承载正常字号关键信息） |
| `titanium2Text` | `#6E6E75` | `#8A8A92` | 正常字号时间戳、占位符等弱元信息（空气底与卡片上 ≥ 4.5:1） |
| `hair` | `#111114 @ 0.07` | `#FFFFFF @ 0.08` | 卡片内 0.5pt 分割线、输入框默认描边 |
| `rimStart` / `rimEnd` | `#FFFFFF @ 0.90 → 0.20` | `#FFFFFF @ 0.16 → 0.04` | 内容卡片顶部轮廓光渐变描边 |
| `cardShadow` | 黑色 5% | 黑色 5% | 卡片阴影：radius 18、y 8；只允许一层 |
| `brand` | `#008236` | `#30D158` | 品牌绿：主按钮、选中态、链接、头像、图标、图表正向末点与成功标签 |
| `onBrand` | 白色 | `#000000` | 品牌绿填充上的文字/图标 |
| `brandWash` | `brand @ 0.10` | `brand @ 0.16` | 绿色标签底色与图表底部渐变 |
| `brandBorder` | `brand @ 0.35` | `brand @ 0.35` | 绿色标签描边 |
| `destructive` | `#E7000B` | `#FF6467` | Web 危险红：错误、危险、失败/作废标签（对齐 Web `--destructive`） |
| `destructiveWash` | `#E7000B @ 0.10` | `#FF6467 @ 0.10` | 危险标签底色、错误 Banner 底色 |
| `destructiveBorder` | `#E7000B @ 0.35` | `#FF6467 @ 0.35` | 危险标签/错误 Banner 描边 |
| `destructiveButtonFill` | `#E7000B` | `#FF6467 @ 0.60` | 危险按钮实心填充（对齐 Web `bg-destructive` / `dark:bg-destructive/60`） |
| `onDestructive` | 白色 | 白色 | 危险按钮上的前景 |
| `warning` | `#B75000` | `#FFD236` | Web 琥珀警示文字（amber-700 / dark:amber-300） |
| `warningFill` | `#F99C00` | `#F99C00` | Web 琥珀填充（amber-500）：标签底/描边与实心环境胶囊 |
| `warningWash` / `warningBorder` | `#F99C00 @ 0.10 / 0.35` | 同亮色 | 警示标签底色/描边 |
| `onWarningFill` | `#111114` | `#111114` | 琥珀实心胶囊上的深色前景 |
| `info` | `#0069A4` | `#77D4FF` | Web 天蓝信息文字（sky-700 / dark:sky-300） |
| `infoFill` | `#00A5EF` | `#00A5EF` | Web 天蓝填充（sky-500）：标签底/描边与实心环境胶囊 |
| `infoWash` / `infoBorder` | `#00A5EF @ 0.10 / 0.35` | 同亮色 | 信息标签底色/描边 |
| `onInfoFill` | `#111114` | `#111114` | 天蓝实心胶囊上的深色前景 |

约束：

- 正常字号文字对比度 ≥ 4.5:1，大号文字与 UI 图形边界 ≥ 3:1；亮暗两套都要检查。`titanium2` 仅用于禁用/装饰；`titanium2Text` 用于正常字号弱元信息；品牌绿/危险红/琥珀/天蓝标签文字在内容卡表面上满足 4.5:1。
- 状态不能只靠颜色表达，必须同时提供文字、图标或语义标签。
- 状态标签统一使用 `QsStatusTag` 五档（success / warning / danger / info / neutral），对齐 Web 的 `border-*/35 + bg-*/10 + text-*` 组合；环境徽章：开发=warning、测试=info、生产=success。

### 3.2 色彩比例与 air mesh

| 层级 | 占比 |
| --- | --- |
| air mesh（air / airIce / airSilver / airMint） | 30–40% |
| 内容表面（白卡、内嵌 tile） | 35–45% |
| ink + titanium 文字与线条 | 12–18% |
| 内容图像/品牌图标 | 5–10% |
| 品牌绿与 Web 语义色（按钮、选中态、标签） | 5–15% |
| 玻璃覆盖率 | ≤ 15% |

- 所有页面背景统一为 `AirBackground`：`MeshGradient(width: 3, height: 3)`，冷色在上、`air` 居中、`airSilver` 与 `airMint` 在底部两角；控制点 ΔL ≤ 6。
- 不使用纯 `#FFFFFF` 页面底，不使用系统平灰分组背景，不使用品牌色弧形/装饰渐变/插画背景；品牌绿不铺大面积背景。
- 登录、改密、个人中心、空态、加载、错误页与 Sheet 内容都使用 air mesh；系统 Sheet/Alert 外壳保持系统材质。
- 卡片表面使用 `surface`，顶部轮廓光 `rimStart → rimEnd` 0.5–1pt 渐变描边，阴影 `cardShadow`（radius 18、y 8）；最多一层阴影。

### 3.3 玻璃配方

| 配方 | SwiftUI | 使用位置 |
| --- | --- | --- |
| Regular glass | `.glassEffect(.regular.interactive(), in: .circle/.capsule)` | 顶部圆按钮、返回圆、分段轨道、次要操作、Tab Bar（系统绘制） |
| 品牌绿主操作 | 实心 `AppColor.brand` 胶囊 + `AppColor.onBrand` 标签（亮色白字 / 暗色黑字） | 每屏唯一主操作（登录、改密保存、空态重试、完成） |
| Web 危险红操作 | 实心 `AppColor.destructiveButtonFill` 胶囊 + `AppColor.onDestructive` 白字 | 退出全部登录等危险动作 |
| Clear glass | `.glassEffect(.clear.interactive(), in: .circle)` | 仅用于真实图片之上的圆形控件，必须加暗化层；不用于 air 背景 |
| 滚动边缘 | `.scrollEdgeEffectStyle(.soft, for: .top)` + `.safeAreaBar(edge: .top)` | 顶部玻璃栏与滚动内容交界 |

### 3.4 色彩禁用项

- 禁止 `#0071E3` / `#007AFF` 及任何蓝色填充、蓝色图表、蓝色选中态；`info` 天蓝仅用于小面积信息标签文字/描边/浅底，不用于主操作、选中态、图表主色与大面积背景。
- 主操作品牌绿胶囊与危险操作 Web 红胶囊为受控实心填充；其它区域禁止大面积饱和填充与全宽实心矩形按钮；禁止在控件或卡片上叠加渐变（air mesh 与图表面积渐变除外）。
- 禁止纯 `#000000` 文字、纯 `#FFFFFF` 页面底；品牌绿用于主操作、选中态、链接、头像、图标与成功标签，不铺大面积页面背景；危险红只用于错误/危险与失败标签；琥珀只用于警示；天蓝只用于信息标签。
- 禁止内容卡玻璃化、列表行玻璃化、玻璃叠玻璃、给玻璃添加自定义阴影/边框。

## 4. 字体与排版

### 4.1 字体选择

- 使用 iOS 系统字体：拉丁与数字为 SF Pro，中文自动回退 PingFang SC；数据场景使用等宽数字；不内嵌自定义字体。
- 不使用 rounded 字体承载中文；Hero 数字可用 rounded 仅限纯拉丁/数字且 ≥ 44pt。
- 不使用 Noto Sans SC / Noto Sans Mono 本地字体；品牌一致性通过 BrandMark、排版与留白实现。

### 4.2 排版层级

默认档视觉对齐外部规范；实现使用 Dynamic Type 相对缩放，不写死绝对字号（Hero 数字使用 `@ScaledMetric` 并设上限）。

| 角色 | 外部规格 | SwiftUI 映射 | 用途 |
| --- | --- | --- | --- |
| Hero 数字 | 56–64 semibold、tracking −1.5、等宽 | `QsHeroNumber`：相对 `largeTitle` 缩放 60pt，上限 72pt，`.monospacedDigit()` | 看板/详情核心数字 |
| 页面大标题 | 32–34 bold、拉丁 −0.6、中文 0 | `.largeTitle.weight(.bold)` | 页面标题；标题上方不放置任何小字/caption |
| 空态/Ask 标题 | 34 bold、line spacing 4、左对齐 | `.largeTitle.weight(.bold)` 或 `.title2.weight(.semibold)`（空态卡内） | 空态/引导 |
| 分区标题 | 20–22 semibold | `.title3.weight(.semibold)` | 看板分区、列表组标题 |
| Feed 数字 | 26–28 semibold、−0.5 | `.title2.weight(.semibold).monospacedDigit()` | 卡片关键数值 |
| 卡片标题 | 17 semibold | `.headline` | 卡片/行主标题；个人资料姓名 |
| 正文 | 15–16 regular、行距 2–3 | `.callout`（密集列表）/ `.body`（表单） | 正文、输入内容、说明 |
| 次级说明 | 12–13 medium、titanium | `.footnote` / `.subheadline` | 辅助信息、来源、日期 |
| 元信息/标签 | 12–13 medium | `.caption` / `.footnote` | 最小默认字号 12pt，不缩小到 10pt |
| 按钮文字 | 17 semibold | `.headline.weight(.semibold)`；次按钮 `.medium()` | 玻璃胶囊按钮 |
| 数据/单号 | 等宽数字 | `AppTypography.data` / `dataMonospaced` / `captionData` | 金额、单号、日期、数量 |

约束：

- 所有文字使用语义文本样式；除 `QsHeroNumber` 等受控展示角色外禁止写死 `.system(size:)`；布局放大使用 `@ScaledMetric`。
- 支持 Dynamic Type 从默认到辅助功能最大字号；大字号下页面可滚动，字段标签、按钮文字、Hero 数字不截断或重叠。
- 中文正文正常使用系统字体；仅单号、金额、日期等数据使用等宽数字/等宽字体。
- 页面与压栈页标题上方一律不放置日期、环境或说明性小字；环境信息使用 `EnvironmentBadge`，日期/数据放在内容区或标签中。
- CJK 规则：中文不设字距、不斜体；汉字与拉丁/数字之间保留半角空格（`11 月 25 日`、`修图 App`）；中文使用全角标点；正文行宽约 22 个汉字，说明文字可限 2 行。
- 密码、用户名输入保持系统默认大小写与自动纠错关闭；密码字段使用安全输入。
- 文字颜色使用 ink / titanium / titanium2Text，以及品牌绿/危险红/琥珀/天蓝标签文字；非关键弱信息才允许 titanium2。

## 5. 布局、圆角、间距与触控

### 5.1 同心圆角

| 元素 | 圆角 | 规则 |
| --- | --- | --- |
| 浮空胶囊（主操作、分段、Chip） | `Capsule` | 距屏幕边缘 16–20pt |
| 内容卡片（列表卡、表单卡、分组卡） | `AppRadius.card = 26`，`.continuous` | 全部页面统一 |
| 数据 Hero 卡 | `AppRadius.cardHero = 28`，`.continuous` | 看板/详情主数据卡 |
| 内嵌 tile（14pt padding） | `AppRadius.innerTile = 12` | 满足 `inner = outer − inset` |
| 内嵌 tile（10pt padding） | `AppRadius.innerTileLarge = 16` | 同上 |
| 设置行图标槽（32pt） | `AppRadius.iconWell = 9` | tile 填充、ink 图形 15pt |
| 玻璃圆按钮 | `Circle`，44pt | 图标 17pt medium ink |
| 小控件/输入框/按钮（表单内） | `AppRadius.small = 8` / `control = 12` | 表单输入内嵌 tile 使用 12pt |

- 所有卡片与内嵌块使用 `.continuous` 连续圆角；禁止普通圆弧圆角。
- 内圆角 = 外圆角 − 内边距；嵌套块优先使用 `ConcentricRectangle` 或显式计算。

### 5.2 间距与密度

| Token | 值 | 用途 |
| --- | --- | --- |
| `spacing.xs` | 4pt | 图标与文字紧邻 |
| `spacing.sm` | 8pt | 标签与控件、列表行内间距 |
| `spacing.md` | 12pt | 常规控件间间距、卡片间距 |
| `spacing.lg` | 16pt | 页面边距、字段组间距 |
| `spacing.xl` | 24pt | 页面主要分区间距 |
| `spacing.xxl` | 32pt | 大区块间距、登录品牌区呼吸空间 |
| `cardPaddingCompact` | 14pt | 列表/Feed 卡内边距 |
| `cardPaddingHero` | 20pt | 数据 Hero/普通表单卡内边距 |
| `cardPaddingForm` | 28pt | 登录/改密等表单卡内边距（增加垂直呼吸感） |
| `cardGap` | 12pt | 卡片之间 |
| `sectionGap` | 28pt | 分区之间（28–32pt） |
| 页面水平边距 | 16pt（自由文本 20pt） | 所有 iPhone 页面 |
| 主操作高度 | 54pt | 品牌绿胶囊 |
| 危险操作高度 | 52pt | Web 危险红胶囊 |
| 分段胶囊高度 | 40pt | 玻璃轨道 + ink 选中胶囊 |
| 输入框高度 | 50pt | 表单字段 |
| 设置行高度 | 56pt | 分组列表行 |
| 紧凑/触控最小 | 44pt | 图标按钮、可点击行 |

- 以 8pt 为基础网格；页面内边距使用 `safeAreaPadding` / 显式 padding，不硬编码状态栏、刘海或 Home Indicator 高度。
- 内容密度目标：看板/列表页 60–70% 内容、15–25% 留白、玻璃 ≤ 15%；Feed/看板首屏至少露出 3 张完整卡片，下一张继续滚入玻璃 Tab Bar 下方。
- 表单页面纵向单列；字段标签在上、输入框在下、错误文字紧跟字段下方；不做复杂多列表单。
- 长内容使用 `ScrollView`；顶部使用玻璃顶栏 + soft 滚动边缘；底部主操作可放在 `safeAreaInset(edge: .bottom)` 的浮空胶囊中，内容可滚动到其下方。
- 键盘弹出时保证当前输入框可见；支持点击空白/键盘 Done 收起；主按钮与错误提示不得被键盘遮挡。
- **全页面隐藏滚动条**：所有 `ScrollView`、横向筛选/工具栏、`TextEditor` 与 `UITextView` 统一隐藏滚动指示器（SwiftUI `.scrollIndicators(.hidden)`、UIKit `showsVerticalScrollIndicator = false` / `showsHorizontalScrollIndicator = false`）；页面任何方向都不得出现滚动条，新页面与新增滚动容器必须遵守。

### 5.3 触控与手势

- 点击区域最小 44×44pt；图标按钮通过 `contentShape` 扩大命中区，不使用小于 44pt 的裸图标。
- 关键操作必须有可见控件；不依赖长按、双击、滑动删除等隐藏手势。
- 使用系统返回手势与导航栈；自定义玻璃返回圆必须同时保留可用的滑动返回与 VoiceOver 返回动作。
- 主操作位于拇指易达区域（底部浮空胶囊或内容卡底部）。

## 6. 基础组件规范

组件归属 `ios/Packages/DesignSystem`，只负责视觉、交互状态与无障碍，不包含网络、会话或业务规则。业务页面通过组合组件完成布局。

### 6.1 组件清单

| 组件 | 必需能力 | 状态要求 |
| --- | --- | --- |
| `QsTextField` | 标签、可选标签/前置图标、占位、输入内容、辅助说明、错误文字、键盘类型、提交键、焦点管理 | 默认/聚焦/禁用/错误/只读；内嵌 tile 12pt |
| `QsSearchField` | 搜索输入框：放大镜前置图标、占位、清空按钮、可注入焦点绑定；白色 `surface` 胶囊表面与 hairline / 聚焦品牌绿描边（不复用表单字段的 tile 内嵌表面） | 默认/聚焦/有内容/大字号 |
| `QsSecureField` | 安全输入、可选标签/前置图标、显示/隐藏密码切换、`textContentType`、密码自动填充 | 默认/聚焦/禁用/错误/可见切换 |
| `QsPrimaryButton` | 品牌绿胶囊 54pt、文字、可选前置/尾部图标、加载态；未加载的禁用态为中性浅灰底 + 钛灰文字，不再半透明绿 | 默认/按下/加载/禁用；加载时禁止重复提交；每屏最多一个 |
| `QsSecondaryButton` | regular glass 胶囊、文字、可选图标 | 默认/按下/禁用 |
| `QsDestructiveButton` | Web 危险红胶囊 52pt、白色文字、可选图标 | 默认/确认弹窗/禁用 |
| `QsGlassIconButton` | 44pt 玻璃圆按钮、SF Symbol、可访问名称、禁用态 | 默认/按下/禁用/Reduce Transparency 回退 |
| `QsGlassCapsuleButton` | 可复用的品牌绿/regular glass/Web 危险红胶囊基础 | 默认/按下/加载/禁用 |
| `QsSegmentedTabs` | 统一分段/标签切换：40pt 胶囊轨道 + hairline 描边（无玻璃）；`style: .brand`（默认，surface 轨道 + 品牌绿实心选中胶囊）或 `.light`（浅灰轨道 + 白色浮起选中胶囊 + 品牌绿文字，贴近原生分段控件）；选中胶囊弹簧滑动（与底部导航一致）；`layout: .equalWidth` 等分（2–3 项）/ `.scrollable` 内容宽度横向滚动并自动滚到选中项（4 项及以上）；支持禁用与 Reduce Motion | 选中/未选中/禁用/大字号/双布局/双风格 |
| `QsFlowLayout` | 自动换行流式布局（Flex-Wrap）：按可用宽度从左到右排列子视图、超出换行并左对齐，行列间距共用 spacing；用于筛选项等宽度不一的胶囊标签，避免横向滚动截断 | 单行/多行/不同宽度/大字号 |
| `QsSheetHeader` | 抽屉固定头部：标题 + 可选副标题 + 右侧关闭玻璃圆，水平 16pt / 上下 12pt，不绘制分割线；位于 `QsSheetGrabber` 下方且固定在滚动内容之外 | 所有带标题的 `.sheet` 抽屉统一使用 |
| `QsSheetFooter` / `QsSheetFooterBar` | 抽屉固定底部操作栏：`QsSheetFooterBar` 提供渐隐底背景容器（无分割线）；`QsSheetFooter` 为 35% 左 + 65% 右双按钮布局（可改 leadingFraction，如筛选 1/3）；统一吸底间距与安全区 | 所有带吸底操作栏的 `.sheet` 抽屉统一使用 |
| `QsSheetFooterBackdrop` | 抽屉吸底操作栏背景：`air` 色纵向柔和渐隐（顶部透明→0.94→0.96）并延伸覆盖底部安全区；替代 `surface` 白底避免与 air 网格形成矩形色块 | 筛选/别名等带吸底操作栏的 Sheet 统一使用 |
| `QsSheetGrabber` | 统一抽屉顶部指示条：36×5pt 胶囊（`titanium2 @ 0.45`）、距 Sheet 顶边 12pt、水平居中、不随内容滚动、不参与命中与朗读；配合 `.presentationDragIndicator(.hidden)` 使用，占位总高 `occupiedHeight = 17pt` | 所有 `.sheet` 抽屉统一使用 |
| `QsGridMenuItem` | 常用区方形入口块：1:1 白色 `surface` 圆角卡片（16pt、rim 轮廓光 + 紧凑轻阴影 radius 8 / y 3）+ 居中品牌绿 SF Symbol（20pt regular）+ 13pt 标题（间距 8pt，最多 2 行，允许 0.85 缩放）；整块 ≥ 44pt 命中 | 默认/按下/两行标题/大字号 |
| `QsStatusTag` | Web 五档状态标签（success / warning / danger / info / neutral） | 小面积状态标签；不用于主操作与大面积背景 |
| `QsContentCard` | 26pt 内容卡容器；`QsContentCardModifier` 供页面使用 | 普通/Hero 28pt/内边距 14 或 20 |
| `QsEntryCard` | 分组入口卡：左侧 40pt tile 图标槽（品牌绿 SF Symbol）、右侧 17pt 单行标题（最小缩放 0.85，两列可容纳 7 个汉字）+ 13pt 单行副标题（≤5 个汉字）；整卡 ≥ 44pt | 默认/按下/单行标题/大字号 |
| `QsInnerTile` | 12/16pt 同心内嵌块、tile 填充 | 普通/大内边距 |
| `QsStatTile` | 小 caption + 数值/单位，内嵌 tile | 默认/大字号 |
| `QsHeroNumber` | 56–64pt 等宽相对缩放数字 + caption/单位 | 默认/最大 Dynamic Type 上限 |
| `QsSparkline` | ink 1.6–2pt 曲线、面积 ink 0.08→brand 0、品牌绿末点与光晕、3 条 hairline | 有数据/空数据 |
| `QsGlassOrb` | 64pt regular glass 圆 + ink 图标/进度 | 静态装饰/加载/空态回退 |
| `QsInlineError` | 字段级错误 | 单行/多行/可朗读 |
| `QsErrorBanner` | 表单级错误（网络/429/503/401） | 可关闭/可重试/带图标与文字 |
| `QsLoadingView` | 启动恢复会话或页面加载 | 玻璃圆进度 + 明确文案，避免空白页 |
| `QsEmptyState` | 玻璃圆图标、标题、说明、可选主操作 | 仅空数据时使用，不替代错误态 |
| `QsSettingsRow` | 标题、副标题、值、32pt/9pt 图标槽（tile 底、品牌绿图标）、右箭头/操作 | 默认/禁用/可点击 |
| `QsConfirmationDialog` | 危险确认 | 使用系统 Alert/ConfirmationDialog，不手写假系统弹窗 |

### 6.2 表单与输入规则

- 所有输入框必须有可见标签或可访问标签；占位符不能替代标签。
- 字段标签不放图标，图标只保留在输入框内（前置图标与密码显隐），避免与标签图标重复；标签与输入框间距 12pt，字段之间 24pt。
- 输入框视觉为 12pt 内嵌 tile（`tile` 填充、hair 描边）；聚焦时 1.5pt 品牌绿描边，错误时 1.5pt Web 危险红描边；禁用透明度 0.55。
- 用户名：`.textContentType(.username)`、关闭自动大写/自动纠错、`submitLabel(.next)`。
- 密码：`.textContentType(.password)`（登录）或 `.newPassword`（改密）；安全输入默认隐藏，显示/隐藏按钮带可访问名称。
- 字段校验错误放在字段下方；提交时优先聚焦第一个错误字段；错误不因用户修改而闪烁消失，应在重新校验后更新。
- 提交中禁用输入与按钮，显示进度；失败后保留已输入内容（密码按安全策略可保留或清空，需在实现中一致）。
- 不在客户端重复实现服务端密码复杂度规则；展示服务端返回的 `PASSWORD_POLICY_VIOLATION` / `PASSWORD_MUST_DIFFER` 文案，前端只做必要空值与确认密码一致性校验。

### 6.3 按钮与弹窗

- 每屏最多一个 `QsPrimaryButton`（品牌绿胶囊）；危险操作使用 `QsDestructiveButton`（Web 危险红胶囊，二次确认）；取消/次要操作使用 `QsSecondaryButton`（regular glass）或品牌绿文本链接/系统 `.cancel`。
- 加载态按钮显示进度指示，禁用重复点击；不要先关闭页面再提示失败。
- 退出全部登录、危险/不可逆动作必须二次确认，使用系统 `confirmationDialog` 或 `alert`；确认文案明确说明影响范围。
- 普通信息提示使用行内 Banner 或系统 Alert，不引入自定义 HUD 和层层嵌套弹窗。
- regular glass 按钮不添加自定义阴影、边框或背景色；开启 Reduce Transparency 时自动退回 `tile` 不透明表面；品牌绿/危险红实心胶囊不使用渐变。
- 抽屉吸底操作栏背景统一使用 `QsSheetFooterBackdrop`（`air` 色纵向柔和渐隐 + 顶部分割线，延伸到底部安全区），不使用 `surface` 白底平铺，避免在 `AirBackground` 网格上出现白色矩形块与硬接缝。

### 6.4 卡片与数据组件

- 内容卡片：`surface` 表面、26pt（Hero 28pt）连续圆角、rim 渐变描边、单层 `cardShadow`；卡片内部 padding 14pt（列表/Feed）、20pt（Hero/普通表单）、28pt（登录/改密表单卡）。
- 内嵌块：`tile` 填充，12/16pt 连续圆角；用于统计块、图标槽、图表井、输入框，不与外层卡片同为玻璃。
- 图表：曲线 ink 1.6–2pt、圆头圆角、Catmull-Rom 平滑；面积渐变 ink 0.08 → brand 0；末点 6pt 品牌绿圆 + 14pt 品牌绿 @ 0.18 光晕；仅 3 条水平 hairline，无纵向网格与轴线；轴说明 11pt titanium2Text。
- 多序列业务图表使用 ink 明度层次与 Web 语义色（品牌绿/危险红/琥珀/天蓝小面积），不使用彩虹色板；天蓝不用于主序列。
- Liquid Glass 必须套在真实内容视图或 `Color.clear` 上；不要对未填充的空 Shape（如 `Capsule()`）直接使用 `.glassEffect`，空 Shape 的默认黑色前景会把玻璃轨道整体染深（普通玻璃控件均按此实现；`QsSegmentedTabs` 轨道已改为 surface 无阴影轨道，不使用玻璃）。

### 6.5 抽屉（Sheet）顶部指示条

- 所有 `.sheet` 抽屉统一关闭系统 grabber（`.presentationDragIndicator(.hidden)`），并在抽屉固定顶部放置 `QsSheetGrabber()`；禁止再使用 `.presentationDragIndicator(.visible)` 或页面各自绘制不同尺寸/位置的横条。原因：系统 grabber 贴顶约 5–6pt 且偏移不可调，统一自绘以保证全 App 一致。
- `QsSheetGrabber` 规格：36×5pt 胶囊、`titanium2 @ 0.45` 填充，距 Sheet 顶边 `QsSheetGrabber.topSpacing = 12pt`，水平居中、固定不随滚动内容移动；不参与命中测试（下滑关闭仍由系统 Sheet 提供），不参与无障碍朗读。
- 指示条下方内容与指示条保持 `AppSpacing.md = 12pt` 间距，使正文从 Sheet 顶边约 29pt 开始；原来 24pt 顶部留白的抽屉改为「指示条区域（17pt）+ 12pt」。
- 列表/表单型抽屉（筛选、别名编辑、业务搜索、评论输入等）把指示条放在固定顶部区，不放进 `ScrollView`；自适应高度 detent 计算需叠加 `QsSheetGrabber.occupiedHeight`（17pt）。
- 抽屉呈现动效：`QsSheetGrabber` 内部使用 `KeyframeAnimator`，抽屉呈现后延迟 300ms（待系统 Sheet 上滑动效基本落定）播放一次三阶段关键帧：0–140ms 拉伸（scaleX 1→1.75、scaleY 1→0.90，easeOut）→ 140–260ms 回缩（scaleX →0.78、scaleY →1.10，easeInOut）→ 260–620ms 弹回正常（Spring response 0.36 / dampingRatio 0.64 回到 1×1）。仅 `scaleEffect` 缩放内部胶囊，不改变布局占位、`occupiedHeight` 与 detent；筛选条件变更/键盘/滚动等状态刷新不重播，关闭再打开会重新播放；开启 Reduce Motion 时跳过动画保持静态。
- 抽屉固定头部与底部操作栏统一使用 `QsSheetHeader` 与 `QsSheetFooter` / `QsSheetFooterBar`，**顶部与底部都不绘制分割线**：头部位于 `QsSheetGrabber` 下方并固定于滚动内容之外（水平 16pt、上下 12pt）；底部靠 `QsSheetFooterBackdrop` 柔和渐隐与留白过渡；关闭按钮可按提交中状态禁用。产品库与看机预约的筛选、别名、详情、表单及状态操作抽屉均遵守此规范。
- 全屏页面（强制改密、月初目标弹窗）与压栈页面不使用抽屉指示条。

## 7. 页面模式

所有页面统一结构：`AirBackground` → 内容滚动区 → 玻璃控制层。内容可滚动到顶栏与 Tab Bar 下方。

### 7.1 登录页

结构：

```text
air mesh 全屏
  ├─ 品牌头部：BrandMark / 千树DMS（品牌绿大标题）/ 千树内部数据管理系统（titanium 说明）
  ├─ 登录内容卡（26pt surface 卡，28pt 内边距，外边距 20pt）
  │   ├─ 欢迎登录标题与简短说明
  │   ├─ 用户名输入（12pt 内嵌 tile，前置 person 图标）
  │   ├─ 密码安全输入（12pt 内嵌 tile，前置 lock 与显隐切换）
  │   ├─ 记住账号复选框 + 忘记密码（弹窗内容保持联系管理员提示不变）
  │   ├─ 错误 Banner（服务端/网络错误时显示）
  │   └─ 品牌绿胶囊主操作「登录 →」（卡片内底部，每屏唯一主操作）
  └─ 页面底部（安全区上方）：环境胶囊（开发=琥珀 / 测试=天蓝 / 生产=品牌绿）+ 版本号 + 版权行
      版权格式：© 2023-<当前年份> Liaocheng Qianshu Culture Media Co., Ltd.（起始年 2023 固定，结束年动态读取当前年份）
```

- 品牌区与登录卡片之间保留约 64pt 顶部呼吸空间（大字号下收紧到 32pt）；背景统一 air mesh，不使用品牌弧形；品牌标题、记住账号勾选框与「忘记密码」链接使用品牌绿；登录按钮位于表单卡内，环境胶囊、版本号与版权行固定在页面最底部并避开 Home Indicator 安全区。
- 记住账号：默认勾选；登录成功后把**用户名**（不保存密码或 token）与勾选状态写入本地 `UserDefaults`，下次启动预填；取消勾选并成功登录后清除已保存用户名；登录失败不覆盖已保存值。
- 忘记密码：点击后弹出系统 Alert（标题与内容保持「联系管理员」提示不变），提示联系系统管理员重置密码或处理账号问题；不提供自助找回密码入口。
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
- 正常账号主动改密时：增加**当前密码**字段，以全屏 Sheet 呈现；顶部使用玻璃圆关闭按钮 + 标题，内容使用 air mesh；提交 `/api/mobile/auth/password/change`。
- 两种模式共用 26pt 内容卡、12pt 内嵌 tile 字段、带图标标签/前置图标与品牌绿胶囊主操作；强制模式保留紧凑品牌头部与当前账号提示。
- 密码输入使用 `.newPassword`；显示密码策略提示（长度/规则以服务端为准）；确认密码不一致在本地提示，不发起请求。
- 成功后：用响应中的新 token 替换 Keychain，更新会话与用户状态；强制模式直接进入已登录主界面（首页）；正常模式在 Sheet 内展示成功态（air mesh + 品牌绿玻璃圆勾选 + 标题说明 + 品牌绿胶囊「完成」）。
- 错误码映射：`CURRENT_PASSWORD_INVALID` 定位到当前密码并清空；`PASSWORD_MUST_DIFFER` / `PASSWORD_POLICY_VIOLATION` 定位到新密码。
- 提交中禁用输入与取消、禁止下滑关闭；提供“退出登录”次要操作（regular glass 胶囊或品牌绿文本链接），避免用户无法退出当前账号；不在改密页展示业务入口。

### 7.3 个人中心

个人中心由首页右上角椭圆玻璃入口（头像+用户名称）压栈进入；页面使用外层首页的 `NavigationStack`，不自建导航栈，不放置不可点击的占位入口：

- air mesh 背景；自定义玻璃顶栏左侧为返回玻璃圆并保留边缘右滑返回；内容区大标题「个人中心」，不显示硬分割线。
- 个人中心是首页子页面：压栈进入后隐藏底部导航栏，只能返回首页后才能切换其他底部入口。
- 资料卡（26pt）：64pt 圆形头像——优先显示 `/api/profile` 返回的真实头像图片并裁切圆形，无头像或加载失败回退品牌绿圆形首字（`onBrand`）；内容卡内不做玻璃。展示 `displayName`、`@username`、环境标签（开发=琥珀 / 测试=天蓝 / 生产=品牌绿）与权限标签（`QsStatusTag`：有权限=success 品牌绿，0 项=neutral「暂无可用权限」）；不自行判断角色，不把权限码直接当中文界面文案。
- 资料卡分隔线下展示「手机号」「邮箱」「别名」三行字段：值来自固定契约 v2.2.13 的 `GET /api/profile`（`ProfileService` 读取，不扩展服务端契约），支持文本选择；为空或加载失败时显示「未设置」占位，加载失败不阻塞基础账号信息与退出/改密。
- 「账号设置」分组卡（26pt）：合并「修改密码」与「APP版本」两行，56pt 行高、32pt/9pt 图标槽（`tile` 填充、品牌绿图标、缩进分割线）；修改密码打开正常改密 Sheet，版本只读。
- 页面最下方操作区：两个胶囊按钮纵向排列——「退出当前登录」为 regular glass 次要按钮（调用 `logout`，失败也先清理本地 token 并回登录页），「退出全部登录」为 Web 危险红胶囊（白色文字，二次确认后调用 `logout-all`，成功后清理本地 token 并回登录页；失败在当前页显示可重试 Banner）。
- 移除退出说明文字与底部「千树DMS · 仅限授权人员使用」文案。
- 401/409 时统一清理 Keychain 并回登录页，分别提示“登录已失效，请重新登录”/“登录状态已变化，请重新登录”；不保留上一个用户的业务数据。

### 7.4 启动与会话恢复

- 启动显示 air mesh 背景 + 品牌绿进度 + 明确 Loading 文案，读取 Keychain 后调用 `/api/mobile/auth/me`；无本地 token 直接显示登录页，不闪现已登录页面。
- 恢复成功：根据 `mustChangePassword` 决定进入强制改密页或已登录主界面（首页）。
- 恢复失败：401 清理会话并回到登录页；网络/503 显示 air mesh 空态/品牌绿玻璃圆图标 + 品牌绿可重试主操作，不误判为未登录而清空 token（仅 401/会话失效时清理）。
- 所有页面状态由 `AppSession` 统一驱动，不在 View 内各自维护 token。

### 7.5 主导航壳（三 Tab + 通知）

- 登录后固定五个一级 Tab，顺序为 **首页 / 业务 / 通知 / 社群 / 我的**；不在客户端按角色增删 Tab，内容可见性与能力由权限决定。
- 底部导航采用自绘 Liquid Glass 控制层（整体贴近底部安全区，避免底部留白过大）：左侧 regular glass 胶囊只保留首页 / 业务 / 社群三个 Tab（选中项为品牌绿 `brandWash` 胶囊 + 品牌绿图标/文字）；右侧是独立 64pt 圆形玻璃「通知」按钮，显示铃铛图标与未读角标（选中态为 brandWash 内圆 + 实心品牌绿图标）；页面状态由隐藏系统 Tab Bar 的原生 `TabView` 保持。选中切换使用 `matchedGeometryEffect` 胶囊滑动 + 弹簧动画，图标线框/实心交叉淡入，通知圆按钮缩放淡入，模拟原生 Liquid Glass 切换反馈。
- 底部图标使用项目定制 `TabIcon*` 24×24 矢量模板资源（线框/实心各 4 个，1.9pt 圆头描边，整体 1.08 视觉缩放）：首页房屋、业务公文包、社群双气泡、通知铃铛；未选中线框、选中实心品牌绿；不再保留 SF Symbols 备选。
- 每个底部入口持有独立 `NavigationStack`；首页是默认落点；个人中心不占底部导航，由首页自定义玻璃顶栏右侧的椭圆玻璃入口（头像+用户名，头像优先真实图片并回退品牌绿首字；宽度按实际文字占宽、最长不超过 5 个汉字宽度）压栈进入。社群详情与发布/编辑页面同样是社群 Tab 的压栈子页面，进入后隐藏底部主导航，返回社群列表后恢复。
- 通知 Tab 的未读角标由共享 `NotificationBadgeStore` 提供，接口接入前未读数为 0 时不显示角标；退出登录需重置。
- 页面采用自定义玻璃顶栏：仅大标题 + 右侧真实入口（首页为头像+用户名椭圆玻璃入口，个人中心为返回玻璃圆），不显示标题上方小字；内容滚入底部玻璃栏下方；不为了对齐参考图添加无功能的搜索/铃铛等假按钮。
- 当前首页已接入公告、业绩目标、出单日历、业绩排行榜四个纵向区块，顶栏保留自定义玻璃顶栏（标题 + 右上角个人中心椭圆入口）；业务页已接入业务目录与通用空页面（见 7.7）；通知仍使用玻璃圆空态（标题 + 说明）；社群已接入 Web 社群板块的普通用户完整流程（见 7.6）。个人中心由首页右上角椭圆入口压栈进入；不放置模拟数据或不可点击的假入口。

### 7.6 社群页面

社群 Tab 使用独立 `NavigationStack`，根页面为信息流，帖子详情与发布/编辑为压栈子页面；压栈后隐藏底部三 Tab + 通知导航，返回列表后恢复，保留当前筛选、已加载数据与滚动位置。首期只做普通用户完整流程，不做 `community:manage` 管理端与分享复制链接（管理端保留在 Web）。

**信息流**

- 顶栏：大标题「社群」+ 右侧 regular glass 胶囊「发帖」；不保留 Web 的「最新分享」小字。
- 顶部区域：标题栏与筛选条固定在列表上方（VStack 分区，不叠在滚动内容上），列表从筛选条下方独立滚动，滚动时内容不会透过顶栏或筛选条产生重影；顶栏与筛选条直接使用页面 air mesh 背景，不追加额外材质覆盖。筛选条横向滚动 chip，顺序为 全部 / 精选帖子 / 行业资讯 / 经验分享 / 使用技巧 / 闲杂吐槽；选中态使用 `brandWash` + `brandBorder` + 品牌绿文字，精选选中态使用 `warning` 琥珀色 + 星标图标；底部保留 0.5pt hairline 分隔。
- 卡片：独立 26pt `QsContentCard`（14pt 内边距、卡片间距 12pt）。顶部 32pt 头像 + 作者名 + 相对时间 + 「我的」标签（本人帖子右侧另有更多菜单：编辑/删除）；标题保持 ink 色；摘要最多 2 行；底部左侧依次为精选标签（琥珀星标 + `QsStatusTag("精选", .warning)`，位于分类标签左边）与分类标签、右侧点赞与评论数。分类标签语义色：行业资讯 `.info`、经验分享 `.success`、使用技巧 `.warning`、闲杂吐槽 `.neutral`。
- 交互：卡片主内容与评论按钮进入详情；点赞为独立 44pt 命中控件，乐观更新失败回滚并提示；本人帖子删除需二次确认。列表不展示图片缩略图，正文图片仅在详情与编辑页加载。
- 底部间距与懒加载：信息流触底懒加载下一页，加载中在列表底部显示「加载更多…」，全部加载完成后在最后一项下方居中显示「已经加载全部帖子～」；列表底部保留克制留白（不额外堆叠大块底部间距），滚动到底时结束提示贴近悬浮底部导航上方。
- 状态：20 条/页触底加载、下拉刷新、加载骨架、按筛选语境区分的空态（还没有帖子 / 还没有精选帖子 / 这个分类还没有贴文，并提供发布主操作）、首屏错误重试与分页错误 Banner。

**帖子详情**

- 顶栏为玻璃返回圆；本人帖子右侧显示玻璃圆 `ellipsis` 菜单（编辑/删除）。底部安全区为浮空玻璃操作条：左侧「写评论…」胶囊（打开评论半屏 Sheet），右侧点赞胶囊（品牌绿表示已赞与计数）。
- 文章卡：精选/分类/我的标签、页面标题、36pt 作者头像与发布时间（已编辑追加「· 已编辑」）、分割线、原生富文本正文、分割线、阅读数与评论数。
- 正文使用原生富文本渲染（禁止 WebView），兼容服务端白名单：段落、加粗、斜体、删除线、H2/H3、有序/无序列表、引用、链接与正文图片；链接只允许 http/https；图片只识别 UUID 资产并走 Bearer 鉴权加载，支持点击全屏查看（深色背景、捏合缩放、玻璃圆关闭）。`contentHtml` 为空或无法解析时回退纯文本 `content`。
- 评论：标题「评论 N」+ `QsSegmentedTabs(layout: .equalWidth)` 按时间/按热度；根评论 36pt 头像、回复 28pt 头像；根评论下回复缩进并带 2pt 竖向连线，深度 ≥ 3 拍平；根评论展示置顶/我的标签；操作包含回复（深度 < 5）、置顶/取消置顶（仅根评论且贴文作者或 `community:manage`）、删除（本人或 `community:manage`）；删除评论需确认并提示连带删除全部回复。评论输入 Sheet 支持 1000 字计数、回复上下文、发布中禁用、失败保留输入。

**发布/编辑**

- 顶栏返回玻璃圆；内容大标题「发布帖子」/「编辑帖子」；无未保存修改直接返回，有修改弹出「放弃编辑？」确认。
- 表单卡：2×2 分类 chip（行业资讯/经验分享/使用技巧/闲杂吐槽）、标题输入框（120 字上限 + 计数）、原生富文本编辑区（`UITextView` 封装在 tile 容器内，高度约 300pt；工具栏横向滚动：加粗、斜体、删除线、H2、H3、正文、无序列表、有序列表、引用、链接、图片）。
- 链接按钮仅在有选区时可用，只接受 http/https，空内容移除链接；图片通过 `PhotosPicker` 选择，JPEG/PNG/WebP 原样上传，HEIC/其他格式本地转码 JPEG 并压缩至 ≤ 5 MiB，最多 10 张；上传中显示进度并禁用提交。
- 编辑页从服务端 `contentHtml` 回填并保留原有格式、列表与图片；列表前导标记用附件绘制，不写入正文。提交时同时发送由 HTML 提取的 `content` 与 `contentHtml`，最终以服务端净化结果为准；正文 5000 字按 Unicode scalar 计数。
- 底部固定品牌绿胶囊主操作「发布帖子」/「保存修改」；创建成功进入新帖详情，编辑成功返回详情并刷新。

**权限、错误与安全**

- 所有读取只要求登录；发布、评论、点赞只要求登录；编辑/删除帖子仅作者本人；管理端接口不接入 iOS。401 统一清理会话并回到登录页；404/409/422 使用明确错误文案并保留用户输入；页面不展示 token、请求体或服务端堆栈。
- 正文图片与作者头像均使用 Bearer 鉴权，响应 `private, no-store`；客户端只做会话级内存缓存、合并并发请求，退出登录/切换账号/会话失效时清空；外部头像地址回退首字头像。
- 契约沿用固定 `v2.2.13` 的 `community` tag，不需要服务端改动；生成客户端的写操作统一携带契约要求的 `X-Qianshu-CSRF: 1` 请求头（Bearer 请求本身无 Cookie 来源校验语义）。

### 7.7 业务页面（目录骨架与空页面）

业务 Tab 使用独立 `NavigationStack`，根页面为业务目录，首批入口统一进入通用空页面；压栈进入模块页后隐藏底部导航，返回目录恢复当前工作台与滚动位置。

**业务目录**

- 顶栏为玻璃大标题「业务」+ 右侧固定宽度（120pt，不随内容伸缩）的 regular glass 搜索胶囊（放大镜 + 「业务搜索」，44pt 命中区）；滚动内容依次为常用方形区块横向滚动行、吸顶工作台 Tabs、分组入口卡。吸顶 Tabs 的背景不使用 `ultraThinMaterial` 矩形材质带，改为 `AppColor.air` 纵向柔和渐隐（上下渐隐、中间遮挡），避免灰色层与硬边。页面使用 air mesh 背景；常用区不保留外层卡片与「常用」标题，直接单行横向滚动展示最多 8 个方形小区块 `QsGridMenuItem`（1:1 白色 surface 圆角卡片、rim 与紧凑轻阴影 radius 8 / y 3，内置 20pt regular 品牌绿 SF Symbol + 13pt 标题、图标文字间距 8pt；方块 80pt 并随字号缩放，普通字号一屏约露出 4 个及下一项边缘提示可滚动），直接放在页面 air mesh 背景上。常用方块使用 ≤5 字短标题（如「顺联航海快对账」→「顺海快对账」）保持单行，完整标题继续用于入口卡、搜索与无障碍朗读。分组不使用外层浅色容器：分组标题直接显示在页面上，下方为两列白色 `QsEntryCard`（左侧 40pt tile 图标槽 + 品牌绿 SF Symbol，右侧 17pt 单行标题 + 13pt 单行副标题，卡片水平内边距 8pt、间距 12pt；标题最小缩放 0.85，两列可横向容纳 7 个汉字）。入口图标沿用当前品牌绿单色，不做多色区分；副标题为静态业务说明文案（不含假统计数字），后续可由真实数据替换。
- 常用业务：最多 8 个（单行横向滚动方形区块；不足 8 个按实际可见数量显示，无可用入口时不显示该区域）；按本机打开次数降序、同次数按最近打开降序、再按目录展示顺序；无历史记录时按目录默认权重补满；只展示当前有权限的入口。记录按用户 ID 存本地 `UserDefaults`（`business.usage.v1.<userId>`），不跨设备同步、不随退出登录清除；不显示次数、不提供管理入口。
- 工作台 Tabs：固定顺序为 运营 / 报表 / 财务 / 采运 / 管理 / 系统，与 Web 六个工作台对应；需要工作台准入码且至少有一个可见入口才显示；统一使用 `QsSegmentedTabs`：2–3 项以 `layout: .equalWidth` 等分，4 项及以上以 `layout: .scrollable` 按内容宽度横向滚动（40pt surface 胶囊轨道 + hairline 描边、无阴影 + 实心品牌绿选中胶囊，选中项自动滚到轨道中心）；选中胶囊使用 `matchedGeometryEffect` 以底部导航同款弹簧（response 0.32 / damping 0.82）在选项间滑动，并由组件内 `.animation(_:value: selection)` 隐式驱动（绑定由异步 Model 更新时也会滑动，见评论区排序）；Reduce Motion 时直接切换且不做滚动动画；只有 1 个工作台时不显示 Tabs。首页排行榜轻量周期 Tab 的下划线也采用同款滑动指示器。报表不含「个人首页」（由首页 Tab 承担）。
- 分组卡片：普通字号 2 列，较大字号（xxLarge）及以上降为 1 列；分组标题直接放在页面背景上（17pt semibold，titanium），不使用外层浅色容器，白色入口卡紧跟标题下方；所有分组（包含只有一个入口的分组，如财务「发票管理 > 开票审批」、采运「优集渠道 > 优集海快」）都显示分组标题；一级直接页面（如运营「产品库」「看机预约」）直接放无标题的入口卡区。分组与一级直接页面按 Web 菜单的顶级顺序交错排列，连续的一级直接页面合并为一张无标题卡；组内顺序同样与 Web 一致。权限过滤与 Web `meta.auth` any-of 一致，叶子未声明业务权限码时继承工作台准入码；过滤后只剩一个入口的分组仍保留组标题。副标题强制单行，文案控制在 5 个汉字以内，避免换行或截断。
- 点击入口：由业务模型统一记录一次打开次数并把 Tabs 切到入口所属工作台，再压栈进入空页面；点击不会重复计数模块内部跳转。
- 业务搜索：点击顶栏搜索胶囊弹出 large detent Sheet，顶部 `QsSearchField("业务搜索")` 自动聚焦 + 「取消」按钮；实时本地搜索当前账号可见入口（匹配标题、副标题、工作台短名/全名与分组名称，不区分大小写，忽略首尾空格；空关键字显示搜索提示，无结果展示空态）。结果以白色卡片列表展示（图标 + 标题 + 「工作台 · 分组 · 副标题」单行上下文 + 右箭头），用于区分同名入口；点击结果关闭弹窗、记录一次打开并压栈进入对应空页面。搜索不发网络请求，不暴露无权限入口。

**空页面**

- 自定义玻璃返回圆 + 边缘右滑返回；居中 `QsEmptyState` 展示入口图标、入口名称、工作台/分组路径与「该业务页面将在后续版本接入」。
- 不放置假操作按钮或模拟数据；后续按业务域将对应入口替换为真实业务页面，目录 ID 保持稳定以支持通知深链与常用记录。

### 7.8 产品库页面

运营工作台「产品库」为首个接入真实业务页面的入口（权限 `products:read`；图片读取需 `product-media:read`；个人别名维护需 `product-aliases:manage`）。

**列表页**

- 顶栏玻璃返回圆 + 右侧筛选玻璃圆按钮（已选筛选项角标）；内容标题「产品库」+ 右对齐「共 N 个产品」；下方白色胶囊 `QsSearchField`「搜索产品名称或编号」（输入防抖 300ms，回车立即查询）。
- 筛选 Sheet：自适应高度底部抽屉（标题固定、内容区独立滚动、操作栏吸底固定；高度按内容测量、上限 780pt）；标题「筛选产品」+「当前条件：…」+ 关闭玻璃圆；产品状态（全部/启用/停用，默认启用，`QsSegmentedTabs(layout: .equalWidth, style: .light)` 浅灰轨道 + 白色浮起选中胶囊 + 品牌绿文字）；供应商（右上角「单选」，字典目录，停用项标注「已停用」）；产品分类（`QsFlowLayout` 自动换行胶囊，未选供应商显示「供应商 · 分类」、已选供应商只显示分类名并联动过滤，右上角「共 N 个分类」）；产品头 / 型号（依赖分类，未选分类时以浅灰虚线框 + 信息图标提示「请先在上方选择一个「产品分类」以筛选产品头」，选中分类后平滑展开产品头胶囊）；底部操作栏左「重置」（占 1/3，仅重置草稿条件含关键字）右「查看 X 个产品」（占 2/3，按草稿条件防抖实时查询匹配总数展示，0 时禁用），点击应用后关闭 Sheet 并回到第 1 页。
- 列表为单列卡片（垂直三段）：顶部为 80pt 方形缩略图（`variant=thumb`，失败回退原图；无图/无图片权限时仅保留居中图标，不显示文字；右下角 12pt 绿/红启停指示灯带 2pt 白色描边，无障碍语义并入缩略图按钮）+ 名称（最多 2 行）与等宽 SKU 徽标（轻底圆角）；中部为轻量 tile 别名条：来源徽标（默认别名/自定义别名/未设置）+ 别名文案（个人别名 > 默认别名 > 使用产品名），有权限时右侧显示浅底「修改」按钮（铅笔 + 文字，视觉 32pt、命中区 44pt）；底部为三列价格 tile（台币售价/马币售价/采购成本），列间以 hairline 竖线分割；缩小币种代码并放大 17pt 等宽整数金额，整数金额省略 `.00`（非零小数保留两位），售价用 ink、采购成本用 titanium 区分，空金额显示「—」，不换算币种。
- 分页：每页 24 条，触底加载「加载更多…」/「已经加载全部产品」；下拉刷新；空态「没有匹配的产品」+「重置筛选」；首屏与分页错误显示 `QsErrorBanner`/空态重试；401 回登录页。

**详情页**

- 顶部玻璃导航：左侧返回玻璃圆 + 居中标题「产品详情」（页面向下滚动超过约 160pt 后浮现产品名称）+ 右侧更多菜单（复制产品编号；具备 `product-aliases:manage` 时另有「设置个人别名」，打开同一别名编辑 Sheet）；标题纵向居中、截断单行。产品编号徽标点击同样复制编号，图标短暂切换勾选并发送无障碍播报。
- 顶部身份/媒体卡（一体化画廊，移除独立「产品图片」卡）：通栏 1:1 方形柔和渐变画廊（左上状态胶囊、右下 `1 / N` 页码角标、左右滑动切页、点击全屏查看，图片由 `ProductMediaLogic.galleryImages` 合并去重主图与图片列表，不再重复展示主图）；画廊下方为 56pt 缩略图横向条（选中项品牌绿 2pt 描边、点击切页）+ 可点击的深色视频条目卡（圆形播放图标 + 「产品视频」标签 + 文件名；点击全屏加载播放，mp4/mov/m4v 支持，WebM 提示不支持，下载上限 64MB、临时文件退出清理）；无图或无权限显示对应占位。
- 身份标题（22pt）下方为产品编号复制徽标（等宽编号 + 复制/勾选图标）与紫色「分类：X」徽标。
- 唛头高亮块（品牌绿浅底 + 1pt 描边）：标题行「唛头名称」+ 来源胶囊（个人别名/默认别名/产品名）+ 右侧白底品牌绿描边「设置个人别名」按钮（仅 `product-aliases:manage` 显示）；下方大号别名名称、分隔线、单行双标签「唛头：…」「报表：…」带 ✓/× 状态。
- 价格资料卡：台币/马币售价并排高对比价格 tile（小号币种代码 + 20pt 等宽金额，保留两位小数）；采购成本单列虚线弱化行，右上角「隐藏成本/显示成本」眼睛开关（默认显示，仅本地内存状态，关闭页面恢复显示）；空金额显示「—」。
- 核心属性卡：产品属性以 3 列规格芯片（最多 3 列网格，标签上/数值下）展示；基础字段（分类/产品头/供应商及状态胶囊/产品状态）采用左标签右数值右对齐 + hairline 分隔；产品备注放入浅琥珀便签块。
- 审计信息卡：时钟图标 + 标题 + 旋转 chevron，整行点击就地展开/收起；展开后右对齐展示创建人/创建时间/更新人/更新时间/数据版本（Asia/Shanghai）。

**个人别名编辑 Sheet**

- 紧凑自适应高度底部抽屉（内容测量 + 底部吸底操作栏，上限 640pt；键盘唤起时内容可滚动、操作栏保持可见）；标题「设置自定义别名」+ 右上关闭玻璃圆；产品标识胶囊（状态圆点 + 产品名 + 等宽编号）；白色卡片内：标题行左侧「个人别名」、右侧 `0/36` 实时计数（接近上限最后 4 个码点转琥珀，超出转危险红）；输入框支持聚焦品牌绿描边 / 错误危险红描边与有内容时的一键清空 ×（44pt 命中）；校验规则沿用 ≤36 码点、空白折叠、禁止换行/控制字符/×；输入框下方展示「唛头将显示为」实时预览（非空显示自定义 + 归一化输入，空时回退默认 + 默认别名，无默认回退产品名 + 产品名）；已存在个人别名时在卡片内保留「清除个人别名」文字入口；卡片下方独立浅琥珀警告条（三角图标 + 「修改后会同步影响之后生成与查看的所有唛头（含历史单据）。」）；底部操作栏左 35%「取消」+ 右 65%「保存别名」，未修改/为空/校验失败/提交中禁用（浅灰中性态），有改动高亮品牌绿；失败内联错误并保留输入；保存/清除后列表与详情同步刷新。

### 7.9 看机预约页面

运营工作台与采运工作台「看机预约」共用同一页面实现（权限 `machine-viewings:read`；预约需 `machine-viewings:create`；编辑/反馈/取消/手动标记需 `machine-viewings:update`）。数据范围由服务端按 `data-scope:all` 判定（运营看/改本人，采运看全部），页面只消费接口结果。

**列表页**

- 自定义顶栏：左侧返回玻璃圆；右上角并排两个 44pt 玻璃圆图标按钮——新增预约（`plus`，无 `create` 权限隐藏）在左、筛选（`slider.horizontal.3`，已选筛选角标）在右，不随滚动消失；搜索框独占整行宽度。内容大标题「看机预约」+ 右对齐「共 N 条」。
- 搜索与筛选：白色胶囊 `QsSearchField`「搜索预约编号、客户或对接人」（防抖 300ms，回车立即查询，清空立即查询）；筛选入口在右上角玻璃圆按钮（已选筛选角标）；状态筛选位于筛选 Sheet 内。筛选 Sheet 复用自适应底部抽屉（`QsSheetGrabber` + 可滚动内容 + `QsSheetFooterBackdrop` 吸底操作栏）：预约状态胶囊（全部/待预约/已预约/已反馈/已取消，计数来自 `machine_viewings_status_counts`，不含状态自身与分页筛选；计数失败显示行内错误与重试，不阻塞筛选）、看机地点胶囊（全部/新北林口/台中龙井）、看机机型胶囊（全部/微耕机/撕碎机/焚烧炉）、预约日期起止（DatePicker，可单独清除；开始晚于结束显示行内错误）；底部左 35% 重置 + 右 65% 应用筛选；已选状态/地点/机型/日期以可移除胶囊展示在搜索行下方；筛选按钮角标计入状态筛选。
- 列表：单列卡片，每页 20 条（接口默认），触底自动加载下一页「加载更多…」/「已经加载全部预约」，下拉刷新回到第 1 页；首屏加载、空态（区分有无筛选；有筛选提供「重置筛选」文本按钮）、首屏/分页错误 `QsErrorBanner`/空态重试、401 回登录页。
- 卡片内容：顶部左侧浅灰等宽预约编号（保留一键复制/勾选反馈），右侧带微型状态圆点的状态胶囊（待预约橙 / 已预约蓝 / 已反馈绿 / 已取消灰，浅底 + 同色描边）；预约日期（ink）与时段时刻（状态同色，`M月D日 上午 10:00`，无小时仅「上午/下午」）作为第一视觉焦点；下方「看机地点」胶囊（定位图标；新北林口为天际蓝浅底/蓝描边，台中龙井为琥珀橙浅底/橙描边）与「看机机型」（淡紫底 + 立方体图标）胶囊；中部浅灰 tile 双列信息块：左列客户姓名 + 电话胶囊（有电话为可点击 `tel:` 快捷拨号、`未填电话` 弱化提示）与「预约客户」小字，右列对接人与「对接人」小字，中间 0.5pt 竖线；有反馈时展示轻量引用条（brandWash 浅底 + 绿色气泡图标 + 单行截断）；底部分隔线下方为紧凑审计栏（22pt 首字头像 + 提交人 + `MM-dd HH:mm` 短时间 + 右侧 `ellipsis` 更多菜单，44pt 命中区）。卡片主体点击进入详情。
- 行操作（按状态与 `update` 权限，菜单顺序）：待预约今天=手动标记/取消预约/编辑预约/查看详情；待预约其他日期=编辑预约/取消预约/查看详情；已预约=填写反馈/取消预约/编辑预约/查看详情；已反馈=修改反馈/查看详情；已取消=查看详情；无更新权限仅查看详情。取消为 destructive 菜单项。

**详情与状态 Sheet**

- 详情 Sheet（large detent + `QsSheetGrabber`）：标题「看机预约详情」+ 预约编号 + 关闭玻璃圆；卡片分组展示 预约信息（状态标签/完整时间/地点/机型）、客户信息（姓名/电话/对接人）、备注与照片（备注空显示「未填写备注」；照片 3 列方形网格，Bearer 读取已合成标签的展示图 `mediaAssetId`，点击全屏查看并支持捏合缩放；无照片显示「未上传照片」）、反馈信息（全文或「暂无反馈」）、提交信息（首字头像 + 名称 + 时间）；底部操作栏按状态/权限给出动作胶囊（品牌绿/危险红/中性），无更新权限仅「关闭」；详情内触发操作先收起详情再呈现下一 Sheet。
- 反馈 Sheet（自适应高度，35% 取消 + 65% 提交/保存）：反馈必填 ≤500 字，带字数统计与超限红色提示；调用 `status-transitions` 目标 `FEEDBACK_GIVEN`；已反馈状态再次提交表示修改反馈。
- 取消预约 Sheet（自适应高度，35% 取消 + 65% 危险红「确认取消预约」）：原因选填 ≤500 字（仅入审计）；提交 `CANCELLED`。
- 手动标记已预约 Sheet（仅当天待预约可进入）：打开即加载 `manual-notification-text`（标题+正文以空行连接，可选中文本），失败可重试；「复制并标记已预约」先写入剪贴板再调用 `manual-notifications`，成功后刷新列表与计数；提示「复制成功后会把预约标记为已预约；不会自动发送系统通知。」。

**预约 / 编辑预约表单**

- 使用 large detent Sheet（`QsSheetGrabber` + 关闭圆，提交中禁止关闭与下滑），底部 35% 取消 + 65%「提交预约」/「保存修改」（`QsSheetFooterBackdrop`）。
- 预约信息卡：看机地点胶囊（2 项）、看机机型胶囊（3 项）、预约时间（月/日/时段/小时四组选择 + 高亮「预约时间预览」行）；新建只发送 `appointmentMonth/Day`，年份由服务端按上海自然日推断（早于今天顺延明年）；编辑发送完整 `appointmentDate`，月/日未改保留原年份、改过才重新推断，不能早于今天且只能今年/明年；「日」选项取当年与次年该月较大天数以保留闰日。
- 客户信息卡：客户姓名（必填 ≤128）、客户电话（选填 ≤64，电话键盘）、业务对接人（必填 ≤64；新建默认取当前用户 `issuerPrefix`，提示「默认为你的别名，可以修改」；编辑回填原值）。
- 备注卡：选填 ≤100 字，多行输入 + 字数统计。
- 照片附件卡：选填最多 3 张；PhotosPicker 选图后立即本地准备（JPEG/PNG/WebP 原样；HEIC 等转 JPEG 并压缩到 10 MiB 内）并上传 `machine_viewings_upload_photo`（手工 multipart：mediaType=IMAGE 在前、file 在后、CSRF），上传中显示进度并阻止提交；每张照片可查看大图（新上传本地预览/已有展示图）、切换「可试机」开关、前移/后移、移除；编辑时回填已有照片（`sourceMediaAssetId` + 展示图）；提交 photos 全量替换，空数组表示清空。
- 校验与提交：本地校验对齐 Web（必填/长度/日期合法性/照片数量），服务端 `fieldErrors` 按字段映射回显（月/日/时段/小时归并到预约时间）；新建打开时生成 UUID `Idempotency-Key`，网络/5xx 等结果未知保留同 key 重试，明确失败换新 key；成功/失败均保留输入，成功后刷新列表与计数（新建回到第 1 页）。

**工程与接口**

- 新增 `ios/Packages/MachineViewing` 领域包（模型、上海日期与校验、动作矩阵、服务映射与单测）；App 层 `Features/Business/MachineViewing/` 含列表/筛选/表单/详情/状态操作/照片缓存与上传。
- 固定契约 v2.2.13 已包含所需接口；`NETWORKING_CONTRACT_OPERATIONS` 新增 9 个 operationId（`machine_viewings_list/status_counts/create/update/transition_status/manual_notification_text/mark_manually_notified/upload_photo/photo_content`）并重生成 Networking 子集；照片上传手工 multipart（≤10 MiB），照片展示走后端 Bearer 内存缓存 `MachineViewingPhotoStore`（退出登录清理）。

## 8. 状态、错误与反馈

### 8.1 状态模型

页面至少覆盖：

- `idle`：初始可操作；
- `loading`：首次加载或恢复会话（air mesh + 玻璃圆进度 + 文案）；
- `submitting`：表单提交中（品牌绿按钮 loading + 输入禁用）；
- `empty`：无数据（玻璃圆空态 + 标题 + 说明）；
- `error`：网络、服务端或校验失败，带可执行动作（重试/返回/修改输入）；
- `success`：清晰反馈或状态切换（品牌绿玻璃圆勾选 + 文案 + 主操作）；不依赖短暂 Toast 作为唯一结果。

### 8.2 错误展示

- 优先使用服务端 `ApiError.message` 与字段错误；不把 `code`、`requestId`、异常堆栈直接展示给业务用户。
- 字段级 `fieldErrors` 映射到对应输入框；无法归属的字段错误汇总为表单级 Banner。
- 网络超时/断网：文案说明“网络异常，请检查后重试”，提供重试；不自动无限重试。
- 401：清理会话并回登录页；403 `PASSWORD_CHANGE_REQUIRED`：进入强制改密页；409：提示状态已变化并刷新/重新登录；429：提示稍后重试；503：提示服务暂时不可用并允许重试。
- 错误 Banner 使用 Web 危险红 10% wash（`destructiveWash`）、危险红描边（`destructiveBorder`）、`destructive` 图标与重试文字，圆角 16pt；错误显示在页面内稳定位置，不使用阻塞式弹窗作为所有错误的默认形式；只有需要用户确认的系统级操作才使用 Alert/ConfirmationDialog。

## 9. 无障碍与系统设置

- **Dynamic Type**：使用语义字体与相对缩放；Hero 数字设最大上限与最小缩放因子；在默认、最大辅助字号下检查所有页面；表单可滚动，不截断关键文字。
- **VoiceOver**：输入框有标签与必填/错误提示；按钮有明确名称；图标按钮必须有 `accessibilityLabel`；玻璃圆与 Tab 选中态有正确 traits；错误出现时通过无障碍通知/可读文案及时播报。
- **点击区域**：所有可操作元素 44×44pt 以上；可点击行使用 `contentShape`。
- **对比度**：正文 ≥ 4.5:1，大字号/图形边界 ≥ 3:1；使用 `titanium2Text` 与 Web 语义色（品牌绿/危险红/琥珀/天蓝）可访问文字；不只用颜色表达状态。
- **系统辅助设置**：支持 Reduce Motion、Reduce Transparency、Increase Contrast；关闭透明时玻璃退回不透明 `tile`/`ink` 表面；关闭动态效果时移除自定义动画。
- **键盘**：支持外接键盘与系统密码自动填充；焦点顺序符合从上到下、从字段到主按钮。
- **安全**：不在界面、日志、崩溃信息、剪贴板或可访问性标签中泄露 token、密码、完整请求体；密码显示切换不改变 VoiceOver 的安全语义。
- **语言**：仅 zh-Hans；界面文案使用清晰中文业务语言，不直接展示英文权限码、状态枚举或内部错误码。

## 10. 数据展示与业务页面基线

本节为后续 `ios-v0.0.2+` 业务页面的统一约束，当前正式壳即使用这些令牌预留：

- 金额：服务端 string 转为 `Decimal`，不使用 `Double`；显示币种（TWD/MYR/CNY），金额使用等宽数字；不自行换算汇率。
- 状态：使用服务端状态值与文案语义，状态标签使用 `QsStatusTag` 并同时显示文字；`allowedActions` 驱动操作，不在客户端复制状态机；状态色只用于小面积标签/图标，不使用大面积填充。
- 单号/日期：单号使用等宽字符；日期遵循服务端业务时区 `Asia/Shanghai`；相对时间与绝对时间区分清楚。
- 长文本：标题/备注支持多行与截断提示；重要业务字段不被单行截断。
- 列表：使用 56pt 分组行或轻量内容卡；不做桌面表格；每行只保留一个主操作与必要次要入口。
- 图片/附件：使用系统照片选择/预览能力，失败态明确；不在页面展示未授权资源 URL。
- 图表：默认 ink 曲线与品牌绿正向末点；未来多序列仅扩展 ink 明度层次与 Web 语义色，不引入彩虹色板，天蓝不用于主序列。

## 11. DesignSystem 落地与代码边界

`ios/Packages/DesignSystem` 按本规范实现令牌与组件；`AppTheme.brand` 仅保留为骨架兼容入口并指向 `AppColor.brand`（仅品牌资产引用）：

```text
DesignSystem/
├── AppColor.swift        # 外部视觉令牌、亮暗适配与可访问文本变体
├── AppTypography.swift   # 语义字体角色（外部层级 + Dynamic Type）
├── AppSpacing.swift      # 间距、同心圆角、控件高度
├── Components/
│   ├── AirBackground.swift      # 3×3 MeshGradient 空气背景
│   ├── QsGlassMaterials.swift   # 玻璃圆/胶囊修饰与旋转透明回退（内部）
│   ├── QsGlassIconButton.swift  # 44pt 玻璃圆按钮
│   ├── QsGlassCapsuleButton.swift
│   ├── QsSegmentedTabs.swift
│   ├── QsContentCard.swift      # 26/28pt 内容卡、内嵌 tile 与 qsInnerTile 修饰器
│   ├── QsDataComponents.swift   # QsStatTile / QsHeroNumber / QsSparkline
│   ├── QsGlassOrb.swift         # 64pt 玻璃圆图标/加载容器
│   ├── QsStatusTag.swift        # Web 五档状态标签（success/warning/danger/info/neutral）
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
└── Previews/             # 亮/暗、大字体、玻璃、错误/禁用状态
```

约束：

- `ios/App/Components` 维护无业务模型的共用视图：`BrandMarkView`（品牌图标裁切与阴影）、`EnvironmentBadge`（开发=琥珀 / 测试=天蓝 / 生产=品牌绿的环境胶囊，subtle 使用 `QsStatusTag`，solid 使用实心语义色）、`GlassPageHeader` / `GlassBackBar`（自定义玻璃顶栏与返回圆）、`AccountAvatarView`（真实头像/首字回退，首页入口 28pt 与个人中心 64pt 共用）、`InteractivePopGestureEnabler`（隐藏系统导航栏的压栈页恢复边缘右滑返回）、`CardSurface`（委托 `QsContentCard` 的页面卡片入口）。原 `BrandBackgroundView`（品牌弧形浅底）已按本规范退场。
- `DesignSystem` 不依赖 `Networking`、`Auth`、业务模型、`SwiftUI` 之外的框架；不发起网络请求、不读取 Keychain。
- 业务 View 不得写死颜色、圆角、间距或自定义字体；只组合 `Qs` 组件与系统控件。
- 组件必须提供亮/暗、默认/错误/禁用预览；涉及表单的组件必须在最大 Dynamic Type 下验证；玻璃组件必须验证 Reduce Transparency 回退。
- 不引入第三方 UI 组件库；保持原生 SwiftUI 与系统行为一致。后续确有复杂组件需求时再单独评估。
- 系统图标统一使用 SF Symbols；底部 Tab 图标为项目定制 `TabIcon*` 矢量模板资源（`ios/App/Assets.xcassets/TabIcon*.imageset`，线框/实心成对）；品牌图标/Logo 作为 Asset Catalog 资源维护，不为每个操作自造 SVG。
- `ios/App/Assets.xcassets/AppIcon.appiconset` 保持 1024×1024 正式图标（纯白背景、无透明通道、Logo 约 70% 画布，系统负责裁切圆角）；替换图标时保持无透明、sRGB 与安全边距，图标、启动页和品牌资产不得含敏感信息。

## 12. 视觉验收清单

提交 UI 变更前核对：

- [ ] 所有页面使用 air mesh 背景；无纯白/平灰页面，无品牌弧形/装饰渐变。
- [ ] 内容卡片为 26pt（Hero 28pt）continuous 表面，非玻璃；内嵌 tile 遵循 `inner = outer − inset`。
- [ ] 玻璃只用于控制层且覆盖率 ≤ 15%；相邻玻璃同容器、可点击玻璃 `.interactive()`，未添加自定义阴影/边框。
- [ ] 主操作每屏最多一个品牌绿胶囊；危险操作使用 Web 危险红胶囊；无蓝色填充/选中（天蓝仅用于信息标签）、无其他大面积饱和大色块。
- [ ] Tab 选中态、分段选中、表单聚焦、链接、头像与图标使用品牌绿；环境/状态标签使用 Web 对齐的绿/琥珀/红/天蓝/中性五档。
- [ ] 使用 `DesignSystem` 语义令牌，无散落 hex/Color 常量。
- [ ] 亮色、暗色和默认/最大 Dynamic Type 预览通过；无截断、溢出和键盘遮挡。
- [ ] 小字号弱文本使用 `titanium2Text`，品牌绿/危险红/琥珀/天蓝标签文字在内容卡表面通过对比度检查。
- [ ] 所有可点击区域 ≥ 44×44pt；图标按钮有可访问名称；自定义玻璃返回圆保留滑动返回与 VoiceOver 返回动作。
- [ ] 加载、提交、错误、空态、禁用状态完整；提交中防重复点击。
- [ ] 错误文案可读、可被 VoiceOver 感知；不展示内部错误码与堆栈。
- [ ] 登录/改密表单标签、键盘类型、密码自动填充与提交行为符合第 6、7 节。
- [ ] 无 WebView、无桌面表格/抽屉布局、无第三方 UI 库硬依赖，无无功能假按钮或模拟数据。
- [ ] 页面只组合 `DesignSystem` 与系统控件，不把业务逻辑写入组件。
- [ ] 新增/修改的 UI 文档与 `docs/文档索引.md` 同步。

## 13. 参考来源

以下资源用于编写本规范时的原则核对，不自动安装为 Agent Skill 或项目依赖：

- [Design System Inspiration of Apple — iOS 26 Liquid Glass](https://stringers.io/brands/md/apple.md)（视觉语言参考，第三方资料，2026-12-05；品牌绿与 Web 语义色按项目 Web token 覆盖）
- Web 色彩令牌：[status-tag-tone.ts](../../web/apps/qsmds-arco/src/utils/status-tag-tone.ts)（success=primary、warning=amber、danger=destructive、info=sky、neutral）、[themes/index.ts](../../web/packages/themes/index.ts)（green primary `#008236`、destructive `#E7000B`/`#FF6467`）
- [4 屏移动端参考图](https://stringers.io/brands/refs-zh/apple.jpg)（比例与密度校准）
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

优先顺序：外部 DESIGN.md 的视觉语言 > 本规范业务/无障碍/工程规则 > Apple 官方 HIG/Liquid Glass 平台行为 > 4 屏参考图 > 开源 Skill 参考。外部资料不构成本项目必须遵循的法律或 API 契约；Apple 商标、Logo 与素材不被使用。
