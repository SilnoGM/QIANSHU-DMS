# 小程序 UI 与样式规范

## 1. 文档状态与适用范围

- 状态：已定稿，2026-11-25 起新页面与改造页面按本文执行。
- 适用范围：`mp/`（微信小程序），不影响 `web/` 的现有 Web 设计规范。
- 源码基线：`919c8106`（`feat/mp-auth`）。
- 视觉基调：**iOS 原生风**。主交互色使用 iOS 系统蓝，品牌绿仅作品牌点缀；浅色为主，深色跟随微信系统设置。
- 与 Web 规范的关系：Web 端使用 Green 主色、Noto 字体与 Fa/Qs 组件；小程序为原生 iOS 风，不强行复用 Web 的色板与组件类名。两端共享的是业务语义、日期/金额口径与无障碍底线。

本文是设计与实现的唯一真相源。组件 Props、Token 名和检查规则发生冲突时，以本文与 `mp/src/styles/tokens.wxss` 为准；页面不得自行发明第三套颜色或字号。

## 2. 设计原则

1. **内容优先**：列表、表单和详情先保证信息层级与可读性，不做营销式大标题、装饰渐变或持续动画。
2. **原生感**：页面结构、导航、弹窗与反馈优先使用微信/iOS 原生能力；自定义只用于品牌露出和导航胶囊。
3. **系统色表达交互**：按钮、开关、链接、选中态统一使用 iOS 系统蓝；红色只表示危险/错误，橙色只表示警告，绿色只表示成功或品牌。
4. **状态明确**：加载、空、错误、无权限、提交中分别有稳定样式；状态不能只靠颜色区分。
5. **可维护**：颜色、字号、间距、圆角、动效时长的数值只出现在 Token 文件；页面与组件消费变量。
6. **克制的动效**：只做 120–240ms 的反馈型动画；页面切换不做滑入/滑出。

## 3. 设计 Token

### 3.1 真相源

| 文件 | 职责 |
| --- | --- |
| `mp/src/styles/tokens.wxss` | 颜色、字号、字重、行高、间距、圆角、阴影、动效变量；浅色与深色两套值 |
| `mp/src/app.wxss` | 引入 Token；页面基础背景、文字色；全局排版语义类 `ui-text-*` |
| `mp/src/theme.json` | 原生导航栏、窗口背景、tabBar 的浅/深色值（供 app.json 用 `@变量` 引用） |
| `mp/src/app.json` | `darkmode: true` 与 `@变量` 引用；全局组件注册 |

页面与组件 WXSS 只允许出现 `var(--...)`，不得写十六进制、`rgb/rgba` 或 `font-size: <n>rpx`。CI 规则见第 11 节。

### 3.2 颜色

浅色：

| Token | 值 | 用途 |
| --- | --- | --- |
| `--color-bg` | `#f2f2f7` | 页面/分组背景 |
| `--color-surface` | `#ffffff` | 列表分组、卡片、输入框 |
| `--color-surface-elevated` | `#ffffff` | 浮层、弹层 |
| `--color-text-primary` | `#000000` | 标题、正文、关键值 |
| `--color-text-secondary` | `rgba(60, 60, 67, 0.6)` | 说明、副标题、表单占位 |
| `--color-text-tertiary` | `rgba(60, 60, 67, 0.3)` | 占位、禁用、辅助符号 |
| `--color-separator` | `rgba(60, 60, 67, 0.29)` | 行分隔线 |
| `--color-primary` | `#007aff` | 主按钮、链接、选中态、开关 |
| `--color-primary-soft` | `rgba(0, 122, 255, 0.12)` | 次按钮底、选中色块、浅色标签 |
| `--color-on-primary` | `#ffffff` | 主按钮/危险按钮文字 |
| `--color-danger` | `#ff3b30` | 删除、错误、失败 |
| `--color-danger-soft` | `rgba(255, 59, 48, 0.12)` | 危险操作浅底 |
| `--color-success` | `#34c759` | 成功、已完成 |
| `--color-warning` | `#ff9500` | 警告、待处理 |
| `--color-warning-soft` | `rgba(255, 149, 0, 0.12)` | 警告条底色 |
| `--color-brand` | `#008236` | 仅品牌露出：登录页标题、品牌标识、品牌插画 |
| `--color-fill` | `rgba(120, 120, 128, 0.12)` | 输入框底、骨架屏、弱填充 |
| `--color-fill-strong` | `rgba(120, 120, 128, 0.20)` | 按压态、强填充 |
| `--color-tab-inactive` | `#8e8e93` | 底部导航未选中图标/文字 |
| `--color-tabbar-bg` | `rgba(255, 255, 255, 0.86)` | 悬浮导航胶囊底色 |
| `--color-tabbar-border` | `rgba(255, 255, 255, 0.65)` | 悬浮导航描边 |

深色（`prefers-color-scheme: dark`）：

| Token | 值 |
| --- | --- |
| `--color-bg` | `#000000` |
| `--color-surface` | `#1c1c1e` |
| `--color-surface-elevated` | `#2c2c2e` |
| `--color-text-primary` | `#ffffff` |
| `--color-text-secondary` | `rgba(235, 235, 245, 0.6)` |
| `--color-text-tertiary` | `rgba(235, 235, 245, 0.3)` |
| `--color-separator` | `rgba(84, 84, 88, 0.65)` |
| `--color-primary` | `#0a84ff` |
| `--color-primary-soft` | `rgba(10, 132, 255, 0.18)` |
| `--color-on-primary` | `#ffffff` |
| `--color-danger` | `#ff453a` |
| `--color-danger-soft` | `rgba(255, 69, 58, 0.18)` |
| `--color-success` | `#30d158` |
| `--color-warning` | `#ff9f0a` |
| `--color-warning-soft` | `rgba(255, 159, 10, 0.18)` |
| `--color-brand` | `#30d158` |
| `--color-fill` | `rgba(120, 120, 128, 0.36)` |
| `--color-fill-strong` | `rgba(120, 120, 128, 0.48)` |
| `--color-tab-inactive` | `#8e8e93` |
| `--color-tabbar-bg` | `rgba(28, 28, 30, 0.88)` |
| `--color-tabbar-border` | `rgba(84, 84, 88, 0.6)` |

颜色使用规则：

- 品牌绿不做按钮、链接、开关、选中态；需要强调交互时一律用系统蓝。
- 成功/失败/警告只用于业务状态，不用于普通信息强调。
- 文字与背景对比度至少 4.5:1；禁用态可降低对比，但必须仍可辨认。
- 状态标签必须同时有文字，不能只靠红/绿点区分。

### 3.3 字体与排版

字体家族：`-apple-system, "SF Pro Text", "PingFang SC", "Helvetica Neue", sans-serif`。不引入第三方字体文件。

| 语义类 / Token | 字号 | 字重 | 用途 |
| --- | --- | --- | --- |
| `--font-size-large-title` / `.ui-large-title` | `56rpx`（28pt） | 700 | 页面大标题、登录页品牌标题 |
| `--font-size-title` / `.ui-title` | `40rpx`（20pt） | 600 | 页面标题、卡片主标题 |
| `--font-size-headline` / `.ui-headline` | `34rpx`（17pt） | 600 | 行标题、分组标题、关键字段 |
| `--font-size-body` / `.ui-body` | `34rpx`（17pt） | 400 | 正文、单元格、输入框、按钮 |
| `--font-size-subhead` / `.ui-subhead` | `30rpx`（15pt） | 400 | 副标题、说明、表单辅助 |
| `--font-size-footnote` / `.ui-footnote` | `26rpx`（13pt） | 400 | 时间、来源、次要元信息 |
| `--font-size-caption` / `.ui-caption` | `22rpx`（11pt） | 400 | 标签、角标、最小辅助文字 |
| `--line-height-tight` | `1.2` | — | 大标题、单行标题 |
| `--line-height-normal` | `1.45` | — | 正文、说明 |
| `--font-weight-regular` | `400` | — | 正文 |
| `--font-weight-medium` | `500` | — | 强调值、按钮 |
| `--font-weight-semibold` | `600` | — | 标题、行标题 |
| `--font-weight-bold` | `700` | — | 大标题 |

规则：

- 正文默认 34rpx；不得再使用 28rpx 正文。
- 金额、数量、日期时间使用等宽数字：`font-variant-numeric: tabular-nums;`，字体仍为系统字体。
- 纯英文/数字不额外加大字号或字距。
- 长文本自动换行，不使用 `text-overflow` 截断关键业务值；列表单行标题可省略号，详情必须完整。

### 3.4 间距、尺寸与圆角

| Token | 值 | 用途 |
| --- | --- | --- |
| `--space-1` | `8rpx` | 图标与文字、行内小间距 |
| `--space-2` | `16rpx` | 组件内部小间距 |
| `--space-3` | `24rpx` | 卡片内次级间距 |
| `--space-4` | `32rpx` | 页面左右边距、卡片内边距、分组标题缩进 |
| `--space-5` | `48rpx` | 分组之间、区块之间 |
| `--space-6` | `64rpx` | 页面首尾大间距 |
| `--page-padding-x` | `32rpx` | 页面左右边距 |
| `--section-gap` | `48rpx` | 分组/区块间距 |
| `--cell-height` | `88rpx` | 列表行最小高度（44pt） |
| `--touch-min` | `88rpx` | 任何可点击元素的最小命中区域 |
| `--radius-card` | `20rpx` | 分组、卡片、按钮 |
| `--radius-sheet` | `28rpx` | 底部弹层 |
| `--radius-pill` | `999rpx` | 胶囊标签、tab 选中块 |
| `--border-width` | `1rpx` | 分隔线、描边 |
| `--shadow-sheet` | `0 -8rpx 40rpx rgba(0, 0, 0, 0.12)` | 底部弹层 |
| `--shadow-tabbar` | `0 12rpx 36rpx rgba(15, 23, 42, 0.10)` | 悬浮导航胶囊（深色单独给值） |

规则：

- 页面统一左右 32rpx，底部为悬浮导航预留 200rpx（含安全区）。
- 列表分组使用圆角容器；分组之间 48rpx；组内行高至少 88rpx。
- 卡片不使用阴影，只靠背景色与圆角区分；仅悬浮导航、弹层使用阴影。
- 分隔线从内容起点缩进 32rpx，最后一行不显示分隔线。

### 3.5 动效

| Token | 值 | 用途 |
| --- | --- | --- |
| `--duration-fast` | `120ms` | 按压、选中反馈 |
| `--duration-base` | `220ms` | tab 选中块滑动、弹层进出 |
| `--duration-slow` | `300ms` | 仅切页前的色块收尾等待 |
| `--easing-standard` | `cubic-bezier(0.22, 0.61, 0.36, 1)` | 默认缓出 |

规则：

- 页面切换不做滑入/滑出、淡入淡出或缩放。
- 列表不做入场动画；骨架屏静态显示，不做 shimmer。
- 按压反馈：`hover-class` 透明度 0.6 或背景变 `--color-fill-strong`，持续 120ms。
- 支持 `prefers-reduced-motion: reduce` 时关闭非必要过渡（tab 色块保留位置切换但去掉过渡）。

## 4. 页面结构与导航

- 顶部使用**微信原生导航栏**；页面标题通过 `navigationBarTitleText` 指定，不画自定义返回按钮。
- 窗口背景、导航栏、tabBar 的浅/深色由 `theme.json` + `app.json` 的 `@变量` 控制。
- 底部为自定义悬浮分段胶囊导航：业务 / 待办 / 我的；选中色为系统蓝，浅色底块 `--color-primary-soft`，毛玻璃 + 弥散阴影。
- 页面模板：
  - **列表/设置页**：`PageShell` + 若干 `Group` + `Cell`。
  - **详情/仪表页**：`PageShell` + `Card` +（可选）`Group`。
  - **登录/认证页**：品牌标题 + 表单分组 + 主按钮，不使用 PageShell 的状态切换。
  - **占位页**：`PageShell` + `StatusView mode="placeholder"`。
- 禁止在页面内再写一套页面级左右边距、背景色或安全区处理；统一交给 `PageShell` 或页面根 Token。tab 页传 `tabPage` 保留悬浮导航留白，二级页不传。

### 4.1 示例：我的（个人资料主页）

- 个人卡片：真实头像（Bearer 下载 + 本地缓存，失败/无头像回退姓名首字）+ 姓名。
- 账号分组：个人信息、微信绑定（右侧「已绑定 N 个」）、账号安全。
- 其他分组：关于与帮助。
- 底部：退出登录（danger-text 文字按钮）。
- 二级页：`my-profile`（个人信息）、`bindings`（微信绑定）、`security`（账号安全）、`about`（关于与帮助）；均为只读展示，不在此阶段提供编辑或改密。

## 5. 基础组件

所有组件位于 `mp/src/components/ui/`，在 `app.json` 全局注册，前缀 `ui-`。

### 5.1 `ui-page-shell`

页面容器与状态切换。

| 属性 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `loading` | Boolean | false | 显示加载态（静态骨架屏） |
| `error` | String | '' | 显示错误态与重试按钮 |
| `empty` | Boolean | false | 显示空态 |
| `emptyTitle` | String | '暂无内容' | 空态标题 |
| `emptyDescription` | String | '' | 空态说明 |
| `retryText` | String | '重试' | 错误态按钮文案 |
| `placeholder` | Boolean | false | 显示「建设中」占位态 |
| `tabPage` | Boolean | false | 是否为 tab 页；true 时底部预留 200rpx + 安全区 |

事件：`retry`。插槽：`default`（正常内容）、`header`（可选固定头部）。

规则：页面根节点不再自行设置背景、左右边距和底部安全区；PageShell 统一处理 32rpx 左右边距、48rpx 区块间距与 200rpx 底部留白。

### 5.2 `ui-group` + `ui-cell`

iOS 分组列表。

`ui-group` 属性：`title`（分组标题）、`inset`（Boolean，默认 true）。插槽：`default`、`footer`。

`ui-cell` 属性：

| 属性 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `title` | String | '' | 左侧主标题 |
| `value` | String | '' | 右侧值 |
| `note` | String | '' | 标题下方说明 |
| `arrow` | Boolean | false | 显示右侧箭头 |
| `disabled` | Boolean | false | 禁用 |
| `hover` | Boolean | true | 是否显示按压态 |
| `divider` | Boolean | true | 是否显示底部分隔线；分组最后一行传 false |
| `showIcon` | Boolean | false | 是否渲染左侧图标插槽 |

插槽：`icon`（左侧图标）、`right`（覆盖右侧内容）。事件：`tap`。

规则：一个 Group 内最后一行不画分隔线；行高不足 88rpx 时以 88rpx 为准；右侧值右对齐，超长时换行而不是截断业务值。

### 5.3 `ui-card`

详情/仪表卡片。

属性：`title`、`subtitle`、`inset`（Boolean，默认 true）。插槽：`header`、`default`、`footer`。

规则：卡片白底/深色 surface、圆角 `--radius-card`、内边距 32rpx、无阴影；同一页面不堆叠超过 3 个同级卡片。

### 5.4 `ui-button`

| 属性 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `variant` | `primary \| secondary \| danger \| danger-text \| text` | `primary` | 按钮层级 |
| `size` | `large \| medium` | `large` | 高度 96rpx / 88rpx |
| `block` | Boolean | false | 通栏 |
| `loading` | Boolean | false | 加载中，禁止重复点击 |
| `disabled` | Boolean | false | 禁用 |

事件：`tap`。规则：主按钮蓝底白字、圆角 20rpx；危险按钮仅用于删除/作废；同屏最多一个主按钮；按钮文字 2–4 个汉字。

### 5.5 `ui-status-view`

| 属性 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `mode` | `empty \| error \| loading \| placeholder` | `empty` | 状态类型 |
| `title` | String | 按 mode 取默认 | 标题 |
| `description` | String | '' | 说明 |
| `actionText` | String | '' | 操作按钮文案（空则不显示） |
| `skeletonRows` | Number | 3 | loading 模式骨架行数 |

事件：`action`。规则：空/错误/占位使用居中图标 + 标题 + 说明 + 按钮；loading 使用静态骨架屏；错误必须提供可执行动作（重试或返回）。

## 6. 表单规范

- 短字段（工号、姓名、金额、日期、开关）使用**左标签右值**：标签宽 180rpx，右对齐；值区左对齐。
- 长文本、备注、地址使用**顶部标签整行**。
- 必填标记：标题后紧跟红色 `*`，并在提交失败时给出字段级错误。
- 错误文案显示在字段下方，使用 `--font-size-footnote`、`--color-danger`；不弹 Toast 代替字段错误。
- 输入框高度至少 88rpx，键盘类型按语义选择：金额 `digit`、数量 `number`、电话 `phone`。
- 提交按钮固定在表单分组之后，不悬浮遮挡字段；提交中禁用并显示 loading。
- 日期与时间使用 `picker`，不要手输自由文本。

## 7. 数据格式与文案

### 7.1 日期时间

统一按 `Asia/Shanghai`：

- 列表：`今天 14:30`、`昨天 14:30`、`11-25 14:30`（同年）、`2025-11-25 14:30`（跨年）。
- 详情/审计：固定 `2026-11-25 14:30`。
- 只有日期：`2026-11-25`。

### 7.2 金额与数字

- 金额两位小数、千分位，币种前置：`TWD 1,234.00`、`MYR 1,234.00`。
- 列表金额可省略小数位仅在整额且空间不足时使用，详情必须完整。
- 数量使用 `tabular-nums`；百分比保留一位小数。
- 汇总金额必须标注范围（本期/本页/全部），不写模糊的「合计」。

### 7.3 文案

- 按钮：2–4 个汉字，动词开头（`绑定并进入`、`保存`、`重试`）。
- 空态：说明「为什么空 + 下一步能做什么」，不写「暂无数据」四个字了事。
- 错误：面向用户，不出现错误码、SQL、URL、堆栈；错误码只进日志。
- 人称与语气：简洁、客观、内部工具口吻；不用感叹号与营销词。

## 8. 状态与反馈

- 轻提示：`wx.showToast`（成功/失败，2s 内）；不用 Toast 承载需要阅读的错误详情。
- 确认：`wx.showModal`；删除/解绑必须二次确认，确认按钮用危险色。
- 选择：优先 `picker`/系统 actionSheet；只有复杂多选才自定义底部 Sheet。
- 提交中：按钮 loading + 禁用，页面其他可重复提交入口同步禁用。
- 加载：首屏骨架屏；分页加载底部 spinner；刷新保留现有内容并显示轻量状态。
- 空/错误：使用 `ui-status-view`；错误必须提供「重试」或「返回」。

## 9. 可访问性

- 所有可点击区域至少 88rpx × 88rpx；图标按钮必须扩大热区，不只靠图标本身。
- 文本对比度至少 4.5:1；禁用态也需可辨认。
- 状态、错误、选中不能只用颜色表达，必须同时有文字、图标或形状。
- 图片/图标提供 `aria-label` 或可读文案；纯装饰图不重复朗读。
- 不强制支持系统字体缩放；但布局不得因字号增大而裁切关键操作。

## 10. 深色模式

- `app.json` 开启 `"darkmode": true`；`theme.json` 提供导航栏、窗口、tabBar 的浅/深色值。
- 页面与组件颜色全部消费 Token；深色值在 `tokens.wxss` 的 `@media (prefers-color-scheme: dark)` 中覆盖。
- 深色背景纯黑 `#000000`，分组/卡片 `#1c1c1e`，浮层 `#2c2c2e`。
- 深色下品牌绿使用 `#30d158`；系统蓝使用 `#0a84ff`。
- 图片、插画、tab 图标需提供深色版本或选择在两种背景都可读的颜色；不得依赖 CSS 滤镜临时改色。

## 11. 落地与强制

### 11.1 检查脚本

`mp/scripts/check-styles.mjs` 随 `mp check` 运行：

- 扫描 `src/**/*.wxss`、`src/**/*.wxml`（排除 `src/miniprogram_npm`）。
- 禁止硬编码颜色：`#rgb/#rrggbb/#rrggbbaa`、`rgb(...)`、`rgba(...)`；仅 `src/styles/tokens.wxss` 允许。
- 禁止 `font-size: <数字>rpx`；必须使用 `var(--font-size-*)`。
- 已知例外：`src/custom-tab-bar/index.wxss`。自定义 tabBar 由框架挂在页面之外，无法继承 `page` 上的 CSS 变量，其字面值必须与 `tokens.wxss` 同步维护。
- 违规输出 `文件:行: 原因` 并以非 0 退出。

### 11.2 评审清单（新页面）

- [ ] 页面根使用 `ui-page-shell`，左右 32rpx、底部 200rpx 留白。
- [ ] 没有硬编码颜色、字号；全部消费 Token。
- [ ] 交互控件用系统蓝，品牌绿只出现在品牌露出处。
- [ ] 列表用 Group/Cell，详情用 Card；没有重复卡片堆叠。
- [ ] 加载/空/错误/占位四态齐全。
- [ ] 按钮变体与文案符合第 5.4、7.3 节。
- [ ] 日期、金额格式符合第 7 节。
- [ ] 触控区 ≥ 88rpx，状态不只靠颜色。
- [ ] 深色模式下背景、分隔线、文字、图标均正常。
- [ ] `pnpm -C mp check` 与开发者工具编译通过。

### 11.3 迁移状态

- 已迁移：登录页、业务页、待办页、我的页（个人资料主页）、个人信息、微信绑定、账号安全、关于与帮助、开票/采购/销售/财务占位页、底部导航。
- 后续新增页面必须直接按本文实现；不得复制旧页面样式。

## 12. 与 Web 规范的差异

| 项目 | Web (`web/apps/qsmds-arco`) | 小程序 (`mp/`) |
| --- | --- | --- |
| 主色 | Green / 主题包 | iOS 系统蓝；品牌绿仅点缀 |
| 字体 | 本地 Noto Sans SC/Mono | 系统 SF Pro / PingFang |
| 组件 | Fa / Qs | `ui-*` 基础组件 + TDesign 辅助 |
| 布局 | 桌面数据密集型 | iOS 分组列表 + 详情卡片 |
| 深浅色 | 应用主题设置 | 跟随微信系统 |
| 动效 | 桌面过渡 | 仅 120–240ms 反馈，无页面切换动画 |

两套规范共享业务语义、状态命名、日期/金额口径与无障碍底线，不共享具体色值与组件类名。
