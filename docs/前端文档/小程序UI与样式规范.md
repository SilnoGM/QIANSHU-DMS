# 小程序 UI 与样式规范

## 1. 文档状态与适用范围

- 状态：已定稿，2026-11-25 第二版，替代此前的 iOS 原生风规范。
- 适用范围：`mp/`（微信小程序），不影响 `web/` 的 Web 设计规范。
- 源码基线：`f142938c`（`feat/mp-auth`）。
- 视觉方向：**现代企业 SaaS**。参考飞书手机端的信息层级与分组方式，组件形态参考 Ant Design Mobile / TDesign，主色使用品牌绿 `#008236`，整体气质清爽现代。
- 与 Web 规范的关系：两端共享业务语义、状态命名、日期/金额口径和无障碍底线；不强行共享具体色值与组件类名。

本文是小程序设计与实现的唯一真相源。组件 Props、Token 名和检查规则发生冲突时，以本文与 `mp/src/styles/tokens.wxss` 为准；页面不得自行发明第二套颜色、字号或间距。

## 2. 设计方向

### 2.1 关键词

清爽、专业、克制、清晰、效率。

### 2.2 参考与取舍

- **飞书手机端**：页面留白、卡片外分组标题、96rpx 行高、内缩分隔线、克制的品牌色。
- **Ant Design Mobile / TDesign**：表单、标签、按钮和交互反馈的成熟做法；TDesign 只承担图标与少量原子组件。
- **现有 Web DMS**：业务语义、状态文案、日期与金额格式；不照搬桌面色板与信息密度。

### 2.3 反目标

以下方向明确不再使用：

- iOS 系统蓝作为主交互色、iOS 大标题、17px 正文、纯黑深色模式。
- 毛玻璃、悬浮胶囊导航、渐变、大面积品牌色、营销式插画。
- 彩色大图标、每个模块不同颜色的“彩虹卡片”。
- 页面切换滑入滑出、列表大规模入场动画、持续闪烁的效果。
- 同一页面叠加多层卡片、卡片内再套卡片。

### 2.4 设计原则

1. **内容优先**：信息层级、可读性和操作效率优先于装饰。
2. **一层卡片**：页面白底，模块用白卡片 + 细边框 + 极轻阴影区分；卡片内部不再套卡片。
3. **绿色克制**：品牌绿只用于主按钮、选中态、可点文字、图标块和成功状态；标题与正文使用中性色。
4. **中性色承载信息**：文字、分隔线、边框、背景全部使用中性色阶，靠字重与字号建立层级。
5. **状态完整**：加载、空、错误、无权限、提交中分别有稳定样式，状态不能只靠颜色区分。
6. **Token 唯一**：颜色、字号、间距、圆角、动效时长的数值只出现在 Token 文件，页面与组件消费变量。
7. **动效服务反馈**：动效只用于确认操作、表达层级变化或过渡加载，不做无意义的持续动画。

## 3. 设计 Token

### 3.1 真相源

| 文件 | 职责 |
| --- | --- |
| `mp/src/styles/tokens.wxss` | 颜色、字号、字重、行高、间距、圆角、边框、阴影、动效变量；浅色与深色两套值 |
| `mp/src/app.wxss` | 引入 Token；页面基础背景、文字色；全局排版语义类 `ui-text-*` |
| `mp/src/theme.json` | 原生导航栏、窗口背景、tabBar 的浅/深色值（供 `app.json` 用 `@变量` 引用） |
| `mp/src/app.json` | `darkmode: true`、`@变量` 引用、全局 UI 组件与 TDesign 图标组件注册 |

页面与组件 WXSS 只允许出现 `var(--...)`，不得写十六进制、`rgb/rgba` 或 `font-size: <n>rpx`。CI 规则见第 13 节。

### 3.2 颜色

#### 浅色

| Token | 值 | 用途 |
| --- | --- | --- |
| `--color-bg` | `#ffffff` | 页面背景 |
| `--color-surface` | `#ffffff` | 卡片、分组、输入框 |
| `--color-surface-subtle` | `#f7f8fa` | 按压态、输入框底、弱填充 |
| `--color-surface-elevated` | `#ffffff` | 弹层、底部 Sheet |
| `--color-text-primary` | `#1f2329` | 标题、正文、关键值 |
| `--color-text-secondary` | `#646a73` | 说明、副标题、右侧值 |
| `--color-text-tertiary` | `#6f7780` | 占位、时间、辅助符号 |
| `--color-text-disabled` | `#bbbfc4` | 禁用文字 |
| `--color-border` | `#e5e6eb` | 卡片边框、输入框边框 |
| `--color-separator` | `#dee0e3` | 行分隔线 |
| `--color-primary` | `#008236` | 主按钮、链接、选中态、图标 |
| `--color-primary-active` | `#006b2c` | 主按钮按下、链接按下 |
| `--color-primary-soft` | `#f0f9f3` | 图标块底色、浅色标签底 |
| `--color-primary-soft-strong` | `#dcf0e3` | 选中底、浅绿强调块 |
| `--color-on-primary` | `#ffffff` | 主按钮文字 |
| `--color-success` | `#008236` | 成功、已完成 |
| `--color-success-soft` | `#f0f9f3` | 成功标签底 |
| `--color-warning` | `#b45309` | 待处理、警告文字 |
| `--color-warning-soft` | `#fff4e5` | 警告标签底、提示条底 |
| `--color-danger` | `#d92d20` | 删除、错误、失败 |
| `--color-danger-active` | `#b42318` | 危险按钮按下 |
| `--color-danger-soft` | `#fef3f2` | 危险标签底、错误提示底 |
| `--color-on-danger` | `#ffffff` | 危险按钮文字 |
| `--color-info` | `#646a73` | 中性信息文字 |
| `--color-info-soft` | `#f2f3f5` | 中性标签底 |
| `--color-skeleton` | `#f2f3f5` | 骨架屏基础块 |
| `--color-skeleton-highlight` | `#e9ebef` | 骨架屏呼吸高亮 |
| `--color-overlay` | `rgba(15, 23, 42, 0.45)` | 弹层遮罩 |
| `--color-tab-inactive` | `#646a73` | 底栏未选中 |
| `--color-tabbar-bg` | `#ffffff` | 底栏背景 |
| `--color-tabbar-border` | `#e5e6eb` | 底栏顶部分割线 |
| `--color-focus` | `rgba(0, 130, 54, 0.24)` | 输入框聚焦外环 |

#### 深色（跟随系统，深灰而非纯黑）

| Token | 值 |
| --- | --- |
| `--color-bg` | `#121212` |
| `--color-surface` | `#1c1c1e` |
| `--color-surface-subtle` | `#242426` |
| `--color-surface-elevated` | `#2c2c2e` |
| `--color-text-primary` | `#f5f5f7` |
| `--color-text-secondary` | `#a1a1a6` |
| `--color-text-tertiary` | `#6e6e73` |
| `--color-text-disabled` | `#48484a` |
| `--color-border` | `#3a3a3c` |
| `--color-separator` | `#2c2c2e` |
| `--color-primary` | `#4ade80` |
| `--color-primary-active` | `#22c55e` |
| `--color-primary-soft` | `#173a24` |
| `--color-primary-soft-strong` | `#1f4d2e` |
| `--color-on-primary` | `#062b16` |
| `--color-success` | `#4ade80` |
| `--color-success-soft` | `#173a24` |
| `--color-warning` | `#fbbf24` |
| `--color-warning-soft` | `#3a2e14` |
| `--color-danger` | `#ff6b6b` |
| `--color-danger-active` | `#e85555` |
| `--color-danger-soft` | `#3a1f1f` |
| `--color-on-danger` | `#1a0505` |
| `--color-info` | `#a1a1a6` |
| `--color-info-soft` | `#2c2c2e` |
| `--color-skeleton` | `#2c2c2e` |
| `--color-skeleton-highlight` | `#3a3a3c` |
| `--color-overlay` | `rgba(0, 0, 0, 0.6)` |
| `--color-tab-inactive` | `#8e8e93` |
| `--color-tabbar-bg` | `#1c1c1e` |
| `--color-tabbar-border` | `#2c2c2e` |
| `--color-focus` | `rgba(74, 222, 128, 0.32)` |

深色阴影：

- `--shadow-card: 0 2rpx 8rpx rgba(0, 0, 0, 0.32)`
- `--shadow-sheet: 0 -8rpx 40rpx rgba(0, 0, 0, 0.5)`

#### 使用规则

- 品牌绿只用于：主按钮、可点文字/链接、选中态、图标块、成功状态。
- 标题、正文、金额、说明一律使用中性色；禁止用绿色标题、绿色正文。
- 深色主按钮是亮绿底 + 深绿黑字（`--color-on-primary`），不得用白字，避免对比度不足。
- 成功、警告、失败只用于业务状态，不用于普通信息强调。
- 文字与背景对比度至少 4.5:1；禁用态可降低对比，但仍需可辨认。
- 状态标签必须同时有文字，不能只靠红/绿点区分。

### 3.3 字体与排版

字体家族：

```css
-apple-system, BlinkMacSystemFont, "PingFang SC", "Hiragino Sans GB",
"Microsoft YaHei", sans-serif
```

不引入第三方字体文件，保证首屏稳定和渲染一致。金额、数量、日期时间使用 `font-variant-numeric: tabular-nums;`。

| 语义类 / Token | 字号 | 字重 | 用途 |
| --- | --- | --- | --- |
| `--font-size-metric` / `.ui-metric` | `56rpx`（28px） | 600 | 首页/详情大数字 |
| `--font-size-page-title` / `.ui-page-title` | `40rpx`（20px） | 600 | 页面内大标题、登录品牌名 |
| `--font-size-card-title` / `.ui-card-title` | `32rpx`（16px） | 600 | 卡片标题、弹层标题 |
| `--font-size-headline` / `.ui-headline` | `30rpx`（15px） | 600 | 行标题、关键字段、强调值 |
| `--font-size-body` / `.ui-body` | `30rpx`（15px） | 400 | 正文、行值、输入框、按钮 |
| `--font-size-subhead` / `.ui-subhead` | `26rpx`（13px） | 400 | 副标题、说明、右侧值 |
| `--font-size-footnote` / `.ui-footnote` | `24rpx`（12px） | 400 | 时间、来源、次要元信息 |
| `--font-size-caption` / `.ui-caption` | `22rpx`（11px） | 400 | 标签、角标、最小辅助文字 |

| Token | 值 | 用途 |
| --- | --- | --- |
| `--line-height-tight` | `1.25` | 标题、单行行标题 |
| `--line-height-normal` | `1.5` | 正文、说明 |
| `--font-weight-regular` | `400` | 正文 |
| `--font-weight-medium` | `500` | 按钮、分组标题、强调值 |
| `--font-weight-semibold` | `600` | 页面标题、卡片标题、行标题 |

规则：

- 正文基准为 `30rpx`（15px），不得再使用 17px 正文或 14px 以下正文。
- 列表单行标题可省略号；详情页、金额、单号等关键业务值必须完整换行，不截断。
- 中文不使用额外字距；英文与数字不单独放大。
- 大数字只在真正需要强调时使用 `--font-size-metric`，同一页面最多一处。

### 3.4 间距、尺寸与圆角

| Token | 值 | 用途 |
| --- | --- | --- |
| `--space-1` | `8rpx` | 图标与文字、行内小间距 |
| `--space-2` | `12rpx` | 标签内边距、紧凑间距 |
| `--space-3` | `16rpx` | 组件内部间距 |
| `--space-4` | `24rpx` | 卡片间距、次级区块间距 |
| `--space-5` | `32rpx` | 页面左右边距、卡片内边距 |
| `--space-6` | `40rpx` | 分组/区块之间 |
| `--space-7` | `48rpx` | 页面首尾大间距 |
| `--space-8` | `64rpx` | 登录页等大留白 |
| `--space-9` | `96rpx` | 登录页顶部品牌留白 |
| `--page-padding-x` | `32rpx` | 页面左右边距 |
| `--card-gap` | `24rpx` | 卡片之间 |
| `--section-gap` | `40rpx` | 分组之间 |
| `--section-title-gap` | `12rpx` | 分组标题与卡片之间 |
| `--cell-height` | `96rpx` | 列表行最小高度 |
| `--touch-min` | `88rpx` | 任何可点击元素的最小命中区域 |
| `--tabbar-height` | `108rpx` | 底栏内容高度（不含安全区） |
| `--tabbar-reserved-height` | `128rpx` | tab 页为底栏预留的高度（不含安全区） |
| `--radius-card` | `24rpx`（12px） | 卡片、分组 |
| `--radius-button` | `20rpx`（10px） | 按钮 |
| `--radius-input` | `16rpx`（8px） | 输入框、选择器 |
| `--radius-tag` | `8rpx`（4px） | 状态标签 |
| `--radius-sheet` | `32rpx`（16px） | 底部弹层 |
| `--radius-pill` | `999rpx` | 头像、圆点、胶囊 |
| `--border-width` | `1rpx` | 卡片、输入框、分隔线 |
| `--shadow-card` | `0 2rpx 8rpx rgba(31, 35, 41, 0.04)` | 白卡片极轻阴影 |
| `--shadow-sheet` | `0 -8rpx 40rpx rgba(31, 35, 41, 0.12)` | 底部弹层 |

规则：

- 页面统一左右 `32rpx`，由 `ui-page-shell` 负责，页面不再自己写边距。
- 卡片之间 `24rpx`，分组之间 `40rpx`；同一分组内不重复留大间距。
- 列表行高至少 `96rpx`；图标块 `64rpx`；底部导航内容区 `108rpx`。
- 卡片只使用 `--shadow-card` 极轻阴影，禁止更重的投影。
- 分隔线从内容起点缩进 `32rpx`，最后一行不显示分隔线。

### 3.5 动效

| Token | 值 | 用途 |
| --- | --- | --- |
| `--duration-instant` | `80ms` | 按压反馈 |
| `--duration-fast` | `120ms` | 颜色、透明度变化 |
| `--duration-base` | `200ms` | 底栏短横线、按钮状态 |
| `--duration-slow` | `240ms` | 弹层进出 |
| `--duration-page` | `180ms` | 页面内容首次挂载 |
| `--easing-standard` | `cubic-bezier(0.2, 0, 0, 1)` | 默认缓出 |
| `--easing-emphasized` | `cubic-bezier(0.2, 0.8, 0.2, 1)` | 底栏、弹层 |

规则：

- 页面路由切换不做滑入、滑出、缩放或淡入淡出。
- 页面内容首次挂载允许 `180ms` 淡入 + 上移 `4rpx`；同一页面实例只执行一次，tab 来回切换不重复。
- 快捷入口网格首次挂载允许每项间隔 `40ms` 的轻微淡入，最多 4 项；普通列表不做逐项入场。
- 底栏选中短横线 `200ms` 展开/收起；图标与文字颜色 `120ms` 过渡。
- 卡片/列表行按压：背景变为 `--color-surface-subtle`，`80–120ms`；不做缩放。
- 按钮按压：主按钮背景变 `--color-primary-active`；不使用透明度骤降。
- 骨架屏使用 `1.6s` 呼吸透明度，不做扫光。
- 支持 `prefers-reduced-motion: reduce` 时关闭所有非必要动画，保留状态切换结果。

## 4. 图标

### 4.1 图标体系

统一使用 TDesign MiniProgram 图标组件 `t-icon`，线性风格，不混用 emoji、PNG 图标或第三套图标。

- `app.json` 全局注册：`"t-icon": "tdesign-miniprogram/icon/icon"`。
- 图标通过 `name` 指定，颜色通过父级 `color` 或 `t-icon` 的 `color` 属性继承。
- 尺寸使用 `size` 传入字符串：`size="40rpx"`。
- 纯装饰图标设置 `aria-hidden="true"`；可点击图标必须由外层按钮/单元格提供可读文案。

### 4.2 尺寸

| 场景 | 尺寸 |
| --- | --- |
| 单元格右侧箭头 | `32rpx` |
| 单元格左侧图标 | `36rpx`（放在 `64rpx` 浅绿图标块中） |
| 快捷入口图标 | `40rpx`（放在 `64rpx` 浅绿图标块中） |
| 底栏图标 | `44rpx` |
| 空状态/错误状态图标 | `64rpx` |
| 按钮内图标 | `32rpx` |

### 4.3 图标语义映射

| 场景 | 图标名 |
| --- | --- |
| 业务 tab | `view-module` |
| 待办 tab | `task` |
| 我的 tab | `user` |
| 开票 | `bill` |
| 采购 | `cart` |
| 销售 | `chart-bar` |
| 财务 | `wallet` |
| 个人信息 | `user-circle` |
| 微信绑定 | `chat` |
| 账号安全 | `lock-on` |
| 关于与帮助 | `info-circle` |
| 退出登录 | `poweroff` |
| 右侧箭头 | `chevron-right` |
| 空状态 | `file` 或 `task` |
| 错误 | `error-circle` |
| 成功 | `check-circle` |
| 时间 | `time` |
| 手机号 | `mobile` |
| 邮箱 | `mail` |
| 公司/组织 | `building` |

新增图标必须从 TDesign 已有图标中选择；不得为了某个页面引入新的图标库。

### 4.4 图标字体加载约束

TDesign 图标依赖其 `@font-face` 远程字体（`https://tdesign.gtimg.com/icon/...`）。

- 开发者工具本地预览需要关闭合法域名校验，或把 `tdesign.gtimg.com` 加入 downloadFile 合法域名。
- 正式环境必须在微信公众平台把 `tdesign.gtimg.com` 加入 **downloadFile 合法域名**，否则图标会显示为空白。
- 若后续不允许依赖第三方 CDN，再把字体文件自托管到 `dms.qianshu.ltd` 并用 `wx.loadFontFace` 加载；在完成迁移前，不得混用 PNG 图标作为长期方案。

## 5. 布局与导航

### 5.1 导航栏

- 顶部使用**微信原生导航栏**；页面标题通过 `navigationBarTitleText` 指定，不画自定义返回按钮或自定义导航栏。
- 浅色：导航栏白底、黑字；深色：导航栏 `#121212` 底、白字。
- 页面内不再重复原生导航栏标题。业务首页不写“你好，张三”，也不放待办摘要；标题由原生导航栏承担，页面内容直接进入“常用功能”。

### 5.2 底部导航

- 形态：**标准白底底栏**，不使用悬浮胶囊、毛玻璃或选中背景块。
- 结构：3 个等宽项，业务 / 待办 / 我的；图标在上、文字在下。
- 高度：内容区 `108rpx` + 安全区；白底，顶部 `1rpx` 分割线，无阴影。
- 未选中：图标 `#646a73`，文字 `22rpx`、500。
- 选中：图标与文字变品牌绿 `#008236`，文字 600，图标下方出现 `6rpx × 32rpx` 的绿色短横线；短横线以 `200ms` 展开。
- 深色：底栏 `#1c1c1e`，顶部线 `#2c2c2e`，未选中 `#8e8e93`，选中 `#4ade80`。
- 自定义 tabBar 挂在页面之外，无法继承 `page` 上的 CSS 变量；其字面值保留在 `custom-tab-bar/index.wxss` 与 `custom-tab-bar/index.ts`，修改 Token 时必须同步。该目录是样式检查的已知例外。
- tab 页底部为底栏预留 `128rpx + env(safe-area-inset-bottom)`；二级页不预留。

### 5.3 页面骨架

所有页面根节点使用 `ui-page-shell`。页面模板：

- **列表/设置页**：`PageShell` + 若干“卡片外分组标题 + `ui-group`”。
- **内容/详情页**：`PageShell` + `ui-card`，卡片内不再套卡片。
- **登录/认证页**：白底 + 品牌标识 + 表单卡 + 主按钮，不使用 PageShell 的状态切换。
- **占位页**：`PageShell` + `ui-status-view mode="placeholder"`。
- **tab 页**：传 `tabPage`，底部预留底栏高度；二级页不传。

### 5.4 分组标题

- 分组标题放在卡片**外面**，位于卡片上方左侧。
- 字号 `26rpx`，字重 500，颜色 `--color-text-secondary`，左边距与卡片内边距对齐（`32rpx`）。
- 分组标题与卡片间距 `12rpx`，与上一分组间距 `40rpx`。
- 卡片内部不再重复分组标题；内容卡（如待办卡）自己的标题使用 `--font-size-card-title`。

### 5.5 页面背景与卡片

- 页面背景纯白 `#ffffff`。
- 卡片：白底、`24rpx` 圆角、`1rpx` 边框 `#e5e6eb`、`--shadow-card` 极轻阴影。
- 卡片间距 `24rpx`，不堆叠超过 3 个同级卡片。
- 卡片内边距 `32rpx`；分组卡片内的单元格横向内边距也是 `32rpx`。

## 6. 基础组件

所有组件位于 `mp/src/components/ui/`，在 `app.json` 全局注册，前缀 `ui-`。组件只消费 Token，不写死颜色和字号。

### 6.1 `ui-page-shell`

页面容器与状态切换。

| 属性 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `loading` | Boolean | false | 显示骨架屏 |
| `error` | String | '' | 显示错误态与重试按钮 |
| `empty` | Boolean | false | 显示空态 |
| `emptyTitle` | String | '暂无内容' | 空态标题 |
| `emptyDescription` | String | '' | 空态说明 |
| `retryText` | String | '重试' | 错误态按钮文案 |
| `placeholder` | Boolean | false | 显示“建设中”占位态 |
| `tabPage` | Boolean | false | 是否为 tab 页；true 时底部预留 `128rpx + 安全区` |

事件：`retry`。插槽：`default`、`header`。

规则：页面根节点不再自行设置背景、左右边距和底部安全区；PageShell 统一处理 `32rpx` 左右边距、`40rpx` 区块间距和 tab 页底部留白。

### 6.2 `ui-group` + `ui-cell`

卡片式分组列表。

`ui-group` 属性：

| 属性 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `title` | String | '' | 卡片外分组标题 |
| `footer` | String | '' | 分组底部说明（也可用 footer 插槽） |

插槽：`default`、`footer`。

`ui-cell` 属性：

| 属性 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `title` | String | '' | 左侧主标题 |
| `value` | String | '' | 右侧值 |
| `note` | String | '' | 标题下方说明 |
| `icon` | String | '' | TDesign 图标名；传入后在左侧渲染浅绿图标块 |
| `arrow` | Boolean | false | 显示右侧箭头 |
| `disabled` | Boolean | false | 禁用 |
| `hover` | Boolean | true | 是否显示按压态 |
| `divider` | Boolean | true | 是否显示底部分隔线；分组最后一行传 false |
| `showIcon` | Boolean | false | 是否渲染左侧图标插槽（自定义图标时使用） |

插槽：`icon`（自定义图标）、`right`（覆盖右侧内容）。事件：`tap`。

规则：

- 行高最小 `96rpx`，上下内边距 `16rpx`。
- 标题 `30rpx` 常规，右侧值 `26rpx` 次要色，说明 `24rpx` 次要色。
- 图标块 `64rpx` 方形、`16rpx` 圆角、`--color-primary-soft` 底、内部图标 `36rpx` 品牌绿。
- 分隔线左侧缩进 `32rpx`，右侧到卡片边缘；最后一行不画。
- 右侧值右对齐，最多占 60% 宽；关键业务值换行，不截断。
- 按压态背景 `--color-surface-subtle`，`120ms`。

### 6.3 `ui-card`

内容卡片。

| 属性 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `title` | String | '' | 卡片标题 |
| `subtitle` | String | '' | 卡片副标题 |
| `padding` | Boolean | true | 是否使用默认 `32rpx` 内边距 |

插槽：`header`、`default`、`footer`。

规则：白底、`24rpx` 圆角、`1rpx` 边框、`--shadow-card`；卡片间距 `24rpx`；卡片内不再嵌套卡片。

### 6.4 `ui-button`

| 属性 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `variant` | `primary \| secondary \| danger \| danger-text \| text` | `primary` | 按钮层级 |
| `size` | `large \| medium` | `large` | 高度 96rpx / 88rpx |
| `block` | Boolean | false | 通栏 |
| `loading` | Boolean | false | 加载中，禁止重复点击 |
| `disabled` | Boolean | false | 禁用 |

事件：`tap`。

规则：

- 主按钮：品牌绿实心、白字、`20rpx` 圆角、`96rpx` 高；深色为亮绿底 + 深绿黑字。
- 次按钮：白底、`1rpx` 品牌绿边框、品牌绿文字。
- 危险按钮：红色实心，仅用于删除、解绑、作废。
- 文字按钮：无边框无底色，品牌绿文字；危险文字按钮用红色。
- 同屏最多一个主按钮；按钮文字 2–4 个汉字，动词开头。
- 按下态：主按钮背景变 `--color-primary-active`；禁用态透明度 0.45。

### 6.5 `ui-status-view`

| 属性 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `mode` | `empty \| error \| loading \| placeholder` | `empty` | 状态类型 |
| `title` | String | 按 mode 取默认 | 标题 |
| `description` | String | '' | 说明 |
| `actionText` | String | '' | 操作按钮文案（空则不显示） |
| `skeletonRows` | Number | 3 | loading 模式骨架行数 |

事件：`action`。

规则：

- 空/错误/占位：居中 `64rpx` 线性图标 + `30rpx` 标题 + `24rpx` 说明 + 可选按钮；不画插画。
- 错误：图标 `error-circle`，标题“加载失败”，说明面向用户，必须提供“重试”或“返回”。
- 空：图标根据场景选择 `file` / `task`，标题说明“为什么空 + 下一步能做什么”，不写“暂无数据”了事。
- 加载：骨架屏卡片，`1.6s` 呼吸透明度；不显示转圈。
- 占位：图标 `app`，标题“功能建设中”，说明后续版本开放。

### 6.6 `ui-tag`

状态标签。

| 属性 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `variant` | `success \| warning \| danger \| info \| neutral` | `info` | 语义 |
| `text` | String | '' | 标签文字 |
| `dot` | Boolean | false | 是否显示左侧圆点 |

规则：

- 浅底深字、`8rpx` 圆角、高度 `40rpx`、内边距 `0 12rpx`、字号 `22rpx`。
- `success` 用浅绿底绿字；`warning` 用浅橙底深橙字；`danger` 用浅红底红字；`info/neutral` 用浅灰底灰字。
- 不使用描边标签，不使用纯色实心标签（除非是计数角标）。
- 状态必须带文字，不能只显示圆点。

### 6.7 `ui-shortcut`

业务首页快捷入口卡。

| 属性 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `icon` | String | '' | TDesign 图标名 |
| `title` | String | '' | 入口名称 |
| `description` | String | '' | 一行说明 |
| `route` | String | '' | 目标路由（点击时通过 tap 事件回传） |

规则：

- 两列网格，列间距 `24rpx`，卡片内边距 `28rpx`。
- 左侧 `64rpx` 浅绿图标块，右侧名称 `30rpx` 500 + 说明 `24rpx` 次要色。
- 卡片高度约 `168rpx`，内容垂直居中；整卡可点，按压态浅灰。
- 不使用彩色底、渐变或大插画。

### 6.8 `ui-avatar`

| 属性 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `src` | String | '' | 头像本地缓存路径 |
| `name` | String | '' | 姓名，用于首字回退 |
| `size` | Number | 72 | 尺寸（px），我的页 72，列表 48 |

规则：

- 圆形；有图时 `aspectFill`；无图或加载失败时显示姓名首字，浅绿底 + 品牌绿文字。
- 头像不加边框、不加阴影；深色下浅绿底使用 `--color-primary-soft`。

### 6.9 `ui-segmented`

轻量分段筛选，用于待办页。

| 属性 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `items` | Array | [] | `{ label, value }` |
| `value` | String | '' | 当前值 |

事件：`change`。

规则：

- 无背景轨道；三项等宽，文字 `26rpx`。
- 选中项品牌绿、600，底部 `4rpx` 绿色横线；未选中 `--color-text-secondary`。
- 高度 `80rpx`，与下方列表间距 `16rpx`。
- 不使用胶囊背景或滑块。

## 7. 页面规范

### 7.1 登录页 `pages/login`

- 白底，原生导航栏不显示标题（`navigationBarTitleText` 为空），不放大面积品牌色。
- 顶部留白 `96rpx`；品牌标识 `96rpx` 方形圆角图标 + 应用名 `40rpx` 600 + 副标题 `26rpx` 次要色，居中。
- 表单放在白卡片中：卡片 `24rpx` 圆角、细边框、轻阴影、`32rpx` 内边距。
- 字段标签在上，输入框在下；输入框高 `88rpx`、`--color-surface-subtle` 底、`16rpx` 圆角、聚焦时品牌绿边框 + 外环。
- 主按钮“登录”通栏 `96rpx`；微信一键登录为文字按钮，位于主按钮下方 `24rpx`。
- 错误信息显示在字段下方，`24rpx` 红色文字；不用 Toast 代替字段错误。
- 底部放隐私协议/用户协议说明，`22rpx` 三级文字；链接用品牌绿。

### 7.2 业务页 `pages/business`

- 原生导航标题“业务”。
- 页面内不再重复“业务”大标题，也不显示问候语和待办数字。
- 顶部第一个分组标题“常用功能”，下面是 2×2 快捷入口网格：开票、采购、销售、财务。
- 每个入口包含图标、名称、一行说明：开票“申请与记录”、采购“采购单与进度”、销售“销售订单”、财务“收付款与账单”。
- 网格下方可放一张“当前版本”说明卡，用于首阶段提示业务功能后续开放；业务功能上线后删除。
- 页面加载使用 `PageShell` 骨架屏；接口失败显示错误态与重试。

### 7.3 待办页 `pages/todos`

- 原生导航标题“待办”。
- 顶部吸顶 `ui-segmented`：全部 / 待处理 / 已完成；下方白色卡片列表。
- 待办卡：第一行类型标题 `32rpx` 600 + 右侧 `ui-tag`；第二行单号 `26rpx` 次要色；第三行时间/来源 `24rpx` 三级文字。
- 卡片间距 `24rpx`，整卡可点，按压浅灰。
- 首阶段没有待办接口：三个筛选都展示空态，标题“暂无待办”，说明“新的待办会出现在这里”；不展示假数据。
- 空态使用 `task` 图标；加载使用骨架屏；错误提供重试。

### 7.4 我的页 `pages/profile`

- 原生导航标题“我的”。
- 顶部不使用卡片：`72px` 圆形头像 + 姓名 `40rpx` 600 + 工号/部门 `26rpx` 次要色；右侧不放箭头。
- 头像下方 `32rpx` 间距，接第一个分组“账号”。
- “账号”分组：个人信息、微信绑定（右侧“已绑定 N 个”）、账号安全；每行左侧 `64rpx` 浅绿图标块。
- “其他”分组：关于与帮助。
- 底部居中“退出登录”危险文字按钮，距最后一组 `48rpx`。
- 页面加载时头像走本地缓存；无头像回退姓名首字。

### 7.5 个人信息 `pages/my-profile`

- 原生导航标题“个人信息”。
- 分组“基本信息”：姓名、工号、手机号、邮箱；只读展示，右侧值 `26rpx` 次要色。
- 分组“账号状态”：密码状态（“已设置”/“需修改”，需修改用 `ui-tag variant="warning"`）。
- 底部说明：“如需修改，请在公司电脑端打开 DMS「我的资料」修改。” `24rpx` 三级文字，左对齐。

### 7.6 微信绑定 `pages/bindings`

- 原生导航标题“微信绑定”。
- 顶部说明：“一个账号最多绑定 3 个微信。” `26rpx` 次要色。
- 绑定列表用 `ui-group`：
  - 当前绑定行右侧 `ui-tag variant="success" text="当前"`，不显示解绑。
  - 其他绑定行右侧“解绑”危险文字按钮。
- 每行 `note` 显示脱敏 OpenID 尾号或绑定时间。
- 解绑必须二次确认，确认按钮用危险色；解绑后刷新列表并 Toast“已解绑”。
- 底部说明：“添加微信请退出后在登录页选择「绑定已有账号」。”
- 空态：`chat` 图标 + “暂无绑定微信” + “请退出后在登录页绑定”。

### 7.7 账号安全 `pages/security`

- 原生导航标题“账号安全”。
- 分组“密码”：密码状态；右侧 `ui-tag` 表示“已设置”或“需修改”。
- 分组“最近登录”：账号最近登录时间、当前微信最近登录时间，时间为 `26rpx` 次要色。
- 分组“当前微信”：脱敏 OpenID、绑定时间。
- 底部说明：“修改密码、重置密码请在公司电脑端 DMS 操作。” `24rpx` 三级文字。

### 7.8 关于与帮助 `pages/about`

- 原生导航标题“关于与帮助”。
- 顶部品牌块：`80rpx` 品牌图标 + “千树数管系统小助理” `32rpx` 600 + 版本号 `24rpx` 三级文字；居中，下方 `40rpx` 间距。
- 分组“应用信息”：应用名称、版本号、公司名称。
- 分组“帮助”：隐私政策（点击打开微信隐私协议）、联系邮箱（点击复制）。
- 底部版权信息 `22rpx` 三级文字，居中。

### 7.9 业务占位页

开票、采购、销售、财务四个占位页：

- 原生导航标题分别为“开票”“采购”“销售”“财务”。
- 页面只放 `ui-status-view mode="placeholder"`：图标 `app`，标题“功能建设中”，说明“该功能将在后续版本开放”，可选“返回业务”文字按钮。
- 不展示假数据、假统计或不可用按钮。

## 8. 表单规范

- 字段标签在输入框上方：标签 `26rpx` 500 次要色，与输入框间距 `8rpx`。
- 输入框高 `88rpx`，`--color-surface-subtle` 底、`1rpx` 边框、`16rpx` 圆角、左右内边距 `24rpx`。
- 聚焦：边框变品牌绿，外环 `--color-focus`；错误：边框变红，下方显示 `24rpx` 红色错误文案。
- 必填标记：标签后紧跟红色 `*`；提交失败必须给字段级错误，不只弹 Toast。
- 长文本、备注、地址使用多行输入，最小高度 `160rpx`。
- 键盘类型按语义选择：金额 `digit`、数量 `number`、电话 `phone`。
- 日期与时间使用 `picker`，不手输自由文本。
- 提交按钮固定在表单之后、通栏；提交中禁用并显示 loading，禁止重复提交。
- 同一表单最多一个主按钮；取消操作用文字按钮或次按钮。

## 9. 数据格式与文案

### 9.1 日期时间

统一按 `Asia/Shanghai`：

- 列表：`今天 14:30`、`昨天 14:30`、`11-25 14:30`（同年）、`2025-11-25 14:30`（跨年）。
- 详情/审计：固定 `2026-11-25 14:30`。
- 只有日期：`2026-11-25`。

### 9.2 金额与数字

- 金额两位小数、千分位，币种前置：`TWD 1,234.00`、`MYR 1,234.00`。
- 列表金额空间不足时可省略小数位，仅限整额；详情必须完整。
- 数量使用 `tabular-nums`；百分比保留一位小数。
- 汇总金额必须标注范围（本期/本页/全部），不写模糊的“合计”。

### 9.3 文案

- 语气：简洁、专业、客观；不用感叹号、不用营销词、不用“哦/啦”等口语。
- 按钮：2–4 个汉字，动词开头（`绑定并进入`、`保存`、`重试`、`解绑`）。
- 空态：说明“为什么空 + 下一步能做什么”，不写“暂无数据”四个字了事。
- 错误：面向用户，不出现错误码、SQL、URL、堆栈；错误码只进日志。
- 加载：不写“加载中...”，用骨架屏；必须文字时写“正在加载”。

## 10. 状态与反馈

- 轻提示：`wx.showToast`，成功/失败 2s 内；不用 Toast 承载需要阅读的错误详情。
- 确认：`wx.showModal`；删除、解绑必须二次确认，确认按钮用危险色。
- 选择：优先 `picker` / 系统 actionSheet；只有复杂多选才自定义底部 Sheet。
- 提交中：按钮 loading + 禁用，页面其他可重复提交入口同步禁用。
- 首屏加载：骨架屏；分页加载：底部 spinner；刷新：保留现有内容并显示轻量状态。
- 空/错误：使用 `ui-status-view`；错误必须提供“重试”或“返回”。
- 骨架屏与内容切换使用 `180ms` 淡入，不产生布局跳动。

## 11. 深色模式

- `app.json` 开启 `"darkmode": true`，`themeLocation` 指向 `theme.json`。
- `theme.json` 提供导航栏、窗口、tabBar 的浅/深色值；浅色导航白底黑字，深色导航 `#121212` 底白字。
- 页面与组件颜色全部消费 Token；深色值在 `tokens.wxss` 的 `@media (prefers-color-scheme: dark)` 中覆盖。
- 深色背景 `#121212`，卡片 `#1c1c1e`，浮层 `#2c2c2e`；不使用纯黑 `#000000`。
- 深色品牌绿使用 `#4ade80`；主按钮为亮绿底 + 深绿黑字。
- 图片、图标必须在两种背景可读；不得依赖 CSS 滤镜临时改色。
- TDesign 图标颜色通过当前文字色继承，深色下自动使用 Token 文字色。

## 12. 可访问性

- 所有可点击区域至少 `88rpx × 88rpx`；图标按钮必须扩大热区，不只靠图标本身。
- 文本对比度至少 4.5:1；禁用态也需可辨认。
- 状态、错误、选中不能只用颜色表达，必须同时有文字、图标或形状。
- 图标提供 `aria-label` 或由外层可点击元素提供可读文案；纯装饰图标不重复朗读。
- 布局不得因系统字号增大而裁切关键操作；标题与值允许换行。

## 13. 落地与强制

### 13.1 检查脚本

`mp/scripts/check-styles.mjs` 随 `mp check` 运行：

- 扫描 `src/**/*.wxss`、`src/**/*.wxml`（排除 `src/miniprogram_npm`）。
- 禁止硬编码颜色：`#rgb/#rrggbb/#rrggbbaa`、`rgb(...)`、`rgba(...)`；仅 `src/styles/tokens.wxss` 允许。
- 禁止 `font-size: <数字>rpx`；必须使用 `var(--font-size-*)`。
- 已知例外：`src/custom-tab-bar/index.wxss`。自定义 tabBar 由框架挂在页面之外，无法继承 `page` 上的 CSS 变量，其字面值必须与 `tokens.wxss` 同步维护。
- 违规输出 `文件:行: 原因` 并以非 0 退出。

### 13.2 评审清单（新页面 / 改造页面）

- [ ] 页面根使用 `ui-page-shell`，左右 `32rpx`；tab 页传 `tabPage`。
- [ ] 页面背景纯白；模块使用白卡片 + 细边框 + 极轻阴影，没有卡片套卡片。
- [ ] 分组标题在卡片外；卡片内不再重复标题。
- [ ] 没有硬编码颜色、字号；全部消费 Token。
- [ ] 品牌绿只出现在主按钮、链接、选中态、图标块和成功状态。
- [ ] 主按钮为实心绿 + 白字 + `20rpx` 圆角；同屏最多一个主按钮。
- [ ] 列表行高 ≥ `96rpx`，分隔线左缩 `32rpx`，最后一行无分隔线。
- [ ] 图标使用 TDesign `t-icon`，没有 emoji、PNG 或第三套图标。
- [ ] 加载/空/错误/占位四态齐全；加载使用骨架屏。
- [ ] 日期、金额、文案符合第 9 节。
- [ ] 触控区 ≥ `88rpx`，状态不只靠颜色。
- [ ] 深色模式下背景、卡片、边框、文字、图标均正常。
- [ ] `pnpm -C mp check` 与开发者工具编译通过。

### 13.3 迁移状态

- 本规范生效后，登录页、业务页、待办页、我的页及四个二级页、四个业务占位页、底部导航全部按本文重构。
- 旧 iOS 风格的 Token、组件样式和页面结构不得继续沿用；不得复制旧页面样式到新页面。
- 迁移顺序：Token/theme → `ui-*` 组件 → 底栏 → 页面逐个改造 → 截图验收。

## 14. 与 Web 规范的差异

| 项目 | Web (`web/apps/qsmds-arco`) | 小程序 (`mp/`) |
| --- | --- | --- |
| 主色 | Green / 主题包 | 品牌绿 `#008236` |
| 字体 | 本地 Noto Sans SC/Mono | 系统苹方/思源黑体 |
| 组件 | Fa / Qs | `ui-*` 基础组件 + TDesign 图标与少量原子组件 |
| 布局 | 桌面数据密集型 | 移动端白卡片分组、96rpx 行高 |
| 导航 | 侧边栏 + 顶部栏 | 原生导航栏 + 标准白底底栏 |
| 深浅色 | 应用主题设置 | 跟随微信系统，深灰 |
| 动效 | 桌面过渡 | 仅反馈型动效，无页面切换动画 |

两套规范共享业务语义、状态命名、日期/金额口径与无障碍底线，不共享具体色值与组件类名。
