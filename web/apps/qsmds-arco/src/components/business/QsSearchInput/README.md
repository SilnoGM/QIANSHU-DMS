# QsSearchInput

业务列表与弹窗共用的搜索输入框。组件只负责输入草稿、关键词规范化、提交/清空和
可选的防抖，不请求 API，也不理解具体业务字段。

## 契约

| 属性 | 说明 |
|---|---|
| `v-model` | 受控搜索词；`search` 发出时写回规范化结果 |
| `placeholder` | 输入框占位文本 |
| `showButton` | 是否显示“查询”按钮，默认 `true` |
| `buttonLabel` | 查询按钮文案，默认 `查询` |
| `debounce` | 输入后自动提交的防抖毫秒数，默认 `0`；大于 0 时无需再开 `submitOnInput`，只在 Enter/按钮/清空时提交 |
| `submitOnInput` | 逐键过滤页面使用；开启后每次输入都触发 `search` |
| `inputClass` | 输入框自身宽度/高度类；默认吃满父容器，列表工具栏可传 `sm-max-w-80` |
| `loading` | 在输入框尾部显示加载图标 |
| `maxlength` | 最大输入长度，默认 `128` |
| `ariaLabel` | 输入框可访问名称，默认取 `placeholder` |

事件：

- `search(keyword)`：提交、清空或防抖结束时触发，值已经过
  `normalizeSearchKeyword`（NFKC + 空白折叠 + trim）。
- `clear`：用户点击清除按钮后触发。

## 使用方式

提交式（默认，列表查询）：

```vue
<QsSearchInput v-model="keyword" placeholder="搜索订单号或客户" @search="reload" />
```

防抖式（选择器远程搜索）：

```vue
<QsSearchInput v-model="keyword" :debounce="300" :show-button="false" @search="reload" />
```

逐键过滤（本地数据）：

```vue
<QsSearchInput v-model="keyword" submit-on-input :show-button="false" />
```

## 边界

- 组件不监听 API，也不自行重置分页；分页与请求由页面在 `search` 中处理。
- 受控值从外部回写时只同步草稿，不会再次发出 `search`，避免重复请求。
- 简繁转换只在服务端数据库搜索与 `@/utils/search-keyword` 的内存匹配中发生；
  输入框本身只做通用规范化。
