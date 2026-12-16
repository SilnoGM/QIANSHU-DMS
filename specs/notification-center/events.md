# 通知中心首批事件规格

> 2026-11-25：千树小助理渠道已物理退役；`ASSISTANT_ACCOUNT_OFFLINE` 及本文中标注小助理渠道的事件内容均为历史记录，不再触发。当前事件基线见 [企业微信渠道](./wecom.md) 与迁移 `20261125100000_wecom_full_event_baseline`。

## 文档信息

| 项目 | 内容 |
| --- | --- |
| 文档状态 | 采购、开票、到仓三个事件已实现；对账事件保留为后续候选 |
| 关联文档 | [落地设计](./design.md)、[接口契约](./api.md)、[数据模型](./data-model.md) |
| 适用范围 | 已实现采购审核、开票审核、货件到仓；阶段 2 候选事件只列触发方向 |
| 最后更新 | 2026-11-06 |

## 1. 通用规则

- 事件在**业务事务内**调用 `SystemNotificationService.publish(command, { transaction })`；业务回滚时通知一起回滚。
- 发布位置统一放在业务状态变更与审计写入之后、事务提交之前。
- `publish()` 不抛业务异常：模板缺失、变量缺失、收件人为空只落失败/跳过记录，不阻断业务。
- 每个事件必须有唯一 `dedupeKey`；重复触发返回原通知，不重复发送。
- 已实现事件允许金额与客户名称；1:1 只发给 `verifiedAt` 非空的绑定，群只发给 `internalOnly = true` 的目标。
- 文案中的 `{{变量}}` 对应模板白名单；金额与客户名称标记 `sensitive`。
- 附件来源必须使用事件契约声明的业务语义键；模板 `mediaPolicy.sources` 为空时发送该事件全部来源，非空时只发送选中的来源。单条通知最多 3 张图片，站内渠道不携带附件。
- 未标注来源的历史调用在模板选择来源后会被 `SOURCE_NOT_SELECTED` 拦截；因此接入新事件时必须同时传 `sourceKey`。

### 1.1 已接入的附件来源

| 事件 | 来源键 | 发布时可用性 |
| --- | --- | --- |
| `SALES_RECEIPT_REVIEW_PENDING` / `APPROVED` / `REJECTED` | `salesReceipt.voucher` | 凭证在同一事务内先激活 |
| `SALES_ORDER_SUBMITTED` | `salesOrder.issuanceVoucher` | 出单凭证在创建事务内先激活并关联 |
| `PURCHASE_REVIEW_APPROVED` | `purchase.orderImage` | 审核图片先归档为采购单凭证 |
| `FUND_WITHDRAWAL_APPROVED` | `fundWithdrawal.paymentProof` | 审批时上传付款截图后再发布 |
| `INVOICE_REQUEST_ISSUED` / `SETTLED` | `invoice.document` | 上传发票照片即发布；结算沿用同一张 |
| `PACKAGING_COST_PAID` | `packaging.paymentVoucher` / `packaging.packagingImage` / `packaging.quotationImage` | 付款凭证、包装图片、报价图片 |
| `ADVERTISING_RECHARGE_PAYMENT_PENDING` | `advertising.qr` | 申请时上传的收款二维码 |
| `ADVERTISING_RECHARGE_PAID` | `advertising.qr` / `advertising.proof` | 二维码与付款截图（可只发付款截图） |
| `ADVERTISING_RECHARGE_REJECTED` / `VOIDED` | `advertising.qr` / `advertising.proof` | 取当前存在的来源，空值不传 |
| `SHIPMENT_SIGNED` | `salesOrder.deliveryReceipt` | 签收前置要求签收单存在 |
| `PURCHASE_ORDER_COMPLETED` | `purchase.paymentVoucher` / `purchase.deliveryReceipt` | 取当前有效的付款凭证与签收单 |
| `PURCHASE_PAYABLE_PAID` | `purchase.paymentVoucher` | 本次付款上传的凭证，在同一事务内先激活并归档后发布 |

明确不接入附件：`PURCHASE_REVIEW_PENDING`（审核图片尚未生成）、`PURCHASE_REVIEW_REJECTED`（驳回不归档图片）、`SALES_ORDER_COMPLETED`（避免与签收通知重复带同一张签收单）、销售单终止/采购取消（终态，低价值）、`SALES_RECEIPT_CANCELLED`（取消通知纯文本，避免重复展示凭证）、`PURCHASE_PAYABLE_PENDING` 与 `PACKAGING_COST_PAYMENT_PENDING`（跨多单汇总摘要，没有单一来源）、`SLH_RECONCILIATION_COMPLETED`（账单原件是 XLSX，不属于图片）、运输/寄仓/看机/代理/资金调整/小助理离线等无媒体事件。
- 实际首批事件为采购审核、开票审核、货件到仓；`SLH_RECONCILIATION_COMPLETED` 章节保留为后续候选，当前没有业务发布点。
- 站内模板通过 `20261108110000_notification_inbox_business_links` 接收业务标识变量：采购/到仓使用 `orderId`，开票使用 `invoiceRequestId`；详情链接分别打开采购、开票记录和到仓货件页面。

## 2. `PURCHASE_REVIEW_PENDING`

### 2.1 触发点

| 项目 | 内容 |
| --- | --- |
| 文件 | `server/src/modules/purchase-orders/purchase-order-command.service.ts` |
| 方法 | `PurchaseOrderCommandService.create()` |
| 位置 | 创建采购单、写入明细/货件、写 `PURCHASE_ORDER_CREATED` 审计之后，事务提交之前 |
| 状态依据 | 采购单以 `orderStatus = 'PENDING_REVIEW'` 创建 |
| 事务 | 该方法使用 `Serializable` 事务，`publish` 必须传同一个 `transaction` |

注意：

- 创建是幂等接口；重复请求会走已存在订单的恢复分支，不会重复创建订单。`publish` 的 `dedupeKey` 再兜一层。
- 如果一次业务动作产生多张采购单，每张单各发一条；聚合留到阶段 2 的摘要能力。

### 2.2 收件人

| 项目 | 内容 |
| --- | --- |
| 渠道 | `ASSISTANT` |
| 目标模式 | `COMMAND_TARGET` |
| 命令目标 | `{ kind: 'PERMISSION', permissionCode: 'purchase-orders:review' }` |
| 1:1 条件 | 绑定 `status = 'ACTIVE'` 且 `verifiedAt` 非空 |
| 未绑定 | 该收件人落 `SKIPPED`，原因 `NOT_BOUND`；阶段 1 没有群兜底 |

风险提示：如果审核人尚未绑定，采购审核提醒会全部跳过。上线前必须先完成审核人的管理员绑定与测试消息确认。

### 2.3 变量

| 变量 | 来源 | 敏感 | 说明 |
| --- | --- | --- | --- |
| `orderNo` | `issuance.number` | 否 | 采购单号 |
| `orderId` | `created.id` | 否 | 采购单 UUID，用于站内详情链接 |
| `vendorName` | 采购单的供货方字段：自定义名称或字典值解析后的显示名 | 否 | 模板变量名固定为 `vendorName`，不直接暴露内部字段名 |
| `totalAmount` | `command.purchaseTotalAmount` | 是 | 采购总额 |
| `currencyCode` | `command.currencyCode` | 否 | 币种 |
| `lineCount` | `effective.lines.length` | 否 | 明细行数 |
| `partCount` | `persistedParts.length` | 否 | 货件数 |
| `customerName` | 关联销售单的客户名称；仅 `salesLinked` 时有值 | 是 | 需要额外查询，查不到时渲染为空并记录 warning |

金额格式化：模板层只做字符串拼接，格式化由发布前的变量准备完成，例如 `1,234.56`；不要在校验层做本地化。

### 2.4 文案（阶段 1，纯文本）

```text
【千树小助理】采购单 {{orderNo}} 待审核
客户：{{customerName}}
金额：{{currencyCode}} {{totalAmount}}
明细：{{lineCount}} 行 / {{partCount}} 个货件
请进入千树 DMS 处理。
```

### 2.5 策略

| 项目 | 值 |
| --- | --- |
| `templateKey` | `purchase.review.pending` |
| 业务域 | 采购 |
| 优先级 | `HIGH`（突破静默时段） |
| 站外 TTL | 24 小时 |
| `dedupeKey` | `purchase-review:{purchaseOrderId}` |
| `source` | `{ type: 'PURCHASE_ORDER', id: purchaseOrderId }` |
| 渠道 | `ASSISTANT`；`IN_APP` 阶段 3 再启用 |

## 3. `SLH_RECONCILIATION_COMPLETED`

### 3.1 触发点

| 项目 | 内容 |
| --- | --- |
| 文件 | `server/src/modules/slh-reconciliation-batches/slh-reconciliation-batch.service.ts` |
| 方法 | `SlhReconciliationBatchService.complete()` |
| 位置 | 批次 `completedAt` 更新、销售履约推进、`SLH_RECONCILIATION_BATCH_COMPLETED` 审计之后，事务提交之前 |
| 事务 | 该方法使用交互式事务；`publish` 必须传同一个 `transaction` |

注意：

- `complete()` 有多条拒绝分支（未核对完、代收超收等），只有成功更新批次并写审计后才发布。
- 批次完成后不能再次完成，`dedupeKey` 是第二层保护。

### 3.2 收件人

| 项目 | 内容 |
| --- | --- |
| 渠道 | `ASSISTANT` |
| 目标模式 | `GROUP` |
| 目标 | 群目标 key `finance` |
| 群要求 | `internalOnly = true`、`enabled = true`；群成员均为有权查看金额的内部员工 |
| 群不可用 | 落 `SKIPPED`，原因 `TARGET_DISABLED` 或 `NO_RECIPIENT`；阶段 1 没有 1:1 兜底 |

### 3.3 变量

| 变量 | 来源 | 敏感 | 说明 |
| --- | --- | --- | --- |
| `batchNo` | `batch.batchNo` | 否 | 对账批次号 |
| `slhBillNo` | `batch.bill.slhBillNo` | 否 | 账单号 |
| `memberCount` | `batch.members.length` | 否 | 明细行数 |
| `reconciledMemberCount` | 已核对成员数 | 否 | 完成时等于 `memberCount` |
| `settlementTotalCny` | `settlements` 的 `settlementAmountCny` 求和 | 是 | 结算金额合计，CNY |
| `fundPostingCount` | `postingBatchIds.length` | 否 | 资金入账批次数 |

金额合计在事务内由已加载的 `settlements` 计算，不额外查询；没有结算记录时渲染为 `0.00`。

### 3.4 文案（阶段 1，纯文本）

```text
【千树小助理】顺联航对账批次 {{batchNo}} 已完成
账单：{{slhBillNo}}
明细：{{reconciledMemberCount}}/{{memberCount}} 行
结算金额：¥{{settlementTotalCny}}
资金批次：{{fundPostingCount}} 笔
请进入千树 DMS 查看。
```

### 3.5 策略

| 项目 | 值 |
| --- | --- |
| `templateKey` | `slh.reconciliation.completed` |
| 业务域 | 对账 |
| 优先级 | `NORMAL` |
| 站外 TTL | 8 小时 |
| `dedupeKey` | `slh-reconciliation-completed:{batchId}` |
| `source` | `{ type: 'SLH_RECONCILIATION_BATCH', id: batchId }` |
| 渠道 | `ASSISTANT`；`IN_APP` 阶段 3 再启用 |

## 4. `SHIPMENT_ARRIVED`

### 4.1 触发点

| 项目 | 内容 |
| --- | --- |
| 文件 | `server/src/modules/purchase-orders/warehouse-receipts/purchase-order-warehouse-receipt.service.ts` |
| 方法 | `PurchaseOrderWarehouseReceiptService.applyReceiptInTransaction()` |
| 位置 | 货件 `warehouseReceivedAt` 更新、采购单履约状态更新、`PURCHASE_SHIPMENT_WAREHOUSE_RECEIVED` 审计之后，事务提交之前 |
| 覆盖入口 | 单采购单入仓与销售级批量入仓都复用该方法；发布一次即可覆盖两个入口 |
| 事务 | 调用方已开启事务；`publish` 必须传同一个 `transaction` |

注意：

- 一次入仓可能选多个货件；一条通知按「一次入仓动作 + 一张采购单」发送，`partNumbers` 列出本次到仓的货件。
- 销售级批量入仓可能涉及多张采购单；每张采购单各发一条，阶段 2 再做聚合。
- 同一批货件不能重复入仓；不同批次到仓会产生新的 `dedupeKey`，属于新的到仓事件。

### 4.2 收件人

| 项目 | 内容 |
| --- | --- |
| 渠道 | `ASSISTANT` |
| 目标模式 | `GROUP` |
| 目标 | 群目标 key `operations` |
| 群要求 | `internalOnly = true`、`enabled = true` |
| 群不可用 | 落 `SKIPPED`；阶段 1 没有 1:1 兜底 |

### 4.3 变量

| 变量 | 来源 | 敏感 | 说明 |
| --- | --- | --- | --- |
| `orderNo` | `WarehouseOrder.orderNo` | 否 | 采购单号 |
| `orderId` | `order.id` | 否 | 采购单 UUID，用于站内详情链接 |
| `partNumbers` | 本次 `partIds` 对应货件的 `partNumber`，按数字升序格式化为 `01、02` | 否 | 到仓货件 |
| `receivedPartCount` | `partIds.length` | 否 | 本次到仓件数 |
| `receivedAt` | `input.receivedAt ?? recordedAt`，按 `Asia/Shanghai` 格式化 | 否 | 到仓时间 |
| `customerName` | 关联销售单的客户名称；查不到时为空 | 是 | 需要额外查询 |

### 4.4 文案（阶段 1，纯文本）

```text
【千树小助理】采购单 {{orderNo}} 货件到仓
货件：{{partNumbers}}
到仓时间：{{receivedAt}}
客户：{{customerName}}
请进入千树 DMS 处理。
```

### 4.5 策略

| 项目 | 值 |
| --- | --- |
| `templateKey` | `shipment.arrived` |
| 业务域 | 货件运输 |
| 优先级 | `NORMAL` |
| 站外 TTL | 8 小时 |
| `dedupeKey` | `shipment-arrived:{purchaseOrderId}:{sortedPartIds.join(',')}` |
| `source` | `{ type: 'PURCHASE_SHIPMENT', id: purchaseOrderId }` |
| 渠道 | `ASSISTANT`；`IN_APP` 阶段 3 再启用 |

## 5. 阶段 2 候选事件

以下只列触发方向，具体触发点与文案在阶段 2 前补齐。

| 事件 | 业务域 | 触发方向 | 默认目标 | 备注 |
| --- | --- | --- | --- | --- |
| `FUND_WITHDRAWAL_REVIEW_PENDING` | 财务 | 提现申请提交/进入待审 | 权限 `fund-withdrawals:review`，1:1 | 资金类，`HIGH` |
| `INVOICE_REQUEST_REVIEW_PENDING` | 发票 | 开票申请提交/进入待审 | 权限 `invoice-requests:review`，1:1 | 开票时效 |
| `PACKAGING_COST_PAYMENT_PENDING` | 财务 | 包装成本进入待付款 | 权限 `packaging-costs:pay`，1:1 | 建议按日汇总，避免逐单 |
| `PURCHASE_PAYABLE_PENDING` | 财务 | 采购单存在未付清的定金/尾款 | 财务付款权限，1:1 | 待付款提醒，不依赖到期日；每日扫描需要 CLI + systemd timer，`dedupeKey` 带日期 |
| `PURCHASE_PAYABLE_PAID` | 采购 | 财务记录采购付款成功（单笔或批量逐笔） | 采购单创建人，1:1 | 付款成功即发；`dedupeKey` 按付款记录 ID；迁移预建渠道，需管理员配置内容 |

业务域统一为销售、采购、货件运输、财务、发票、对账、运营、系统八个域；`PURCHASE_PAYABLE_PENDING` 与包装、提现统一归财务域。其余阶段 2 业务域与模板域一一对应。

### 5.1 已接入扩展事件

2026-11-10 起，以下事件已登记并接入业务发布点：

- 销售：`SALES_RECEIPT_REVIEW_PENDING`、`SALES_RECEIPT_APPROVED`、`SALES_RECEIPT_REJECTED`、`SALES_RECEIPT_CANCELLED`
- 采购：`PURCHASE_REVIEW_APPROVED`、`PURCHASE_REVIEW_REJECTED`、`PURCHASE_ORDER_CANCELLED`、`PURCHASE_PAYABLE_PAID`
- 货件运输：`STORAGE_CLAIM_REQUEST_PENDING`、`STORAGE_CLAIM_REQUEST_APPROVED`、`STORAGE_CLAIM_REQUEST_REJECTED`、`SHIPMENT_RELEASED_TO_STORAGE`
- 财务：`FUND_WITHDRAWAL_APPROVED`、`FUND_WITHDRAWAL_REJECTED`、`PACKAGING_COST_PAID`
- 发票：`INVOICE_REQUEST_RETURNED`、`INVOICE_REQUEST_NOTIFIED`、`INVOICE_REQUEST_ISSUED`、`INVOICE_REQUEST_SETTLED`、`INVOICE_REQUEST_CANCELLED`
- 运营：`MACHINE_VIEWING_APPOINTMENT_CREATED`、`MACHINE_VIEWING_APPOINTMENT_RESCHEDULED`、`MACHINE_VIEWING_APPOINTMENT_FEEDBACK`、`PROXY_NODE_EXPIRING`、`ADVERTISING_RECHARGE_PAYMENT_PENDING`、`ADVERTISING_RECHARGE_PAID`、`ADVERTISING_RECHARGE_REJECTED`、`ADVERTISING_RECHARGE_VOIDED`

低优先级补充事件：`SALES_ORDER_COMPLETED`、`PURCHASE_ORDER_COMPLETED`、`SHIPMENT_SIGNED`、`SALES_ORDER_TERMINATED`、`FUND_ACCOUNT_ADJUSTED`、`FUND_ACCOUNT_REVERSED`、`PROXY_NODE_EXPIRED`、`ASSISTANT_ACCOUNT_OFFLINE`。所有冲账统一通知原资金批次的个人账户本人。

扫描类事件由 `notifications:scan` 发布：静态节点在剩余 7 天/1 天提醒并补发已过期节点；采购应付和包装待付款按上海日期各发一条汇总。千树小助理默认静默时段为 `22:00–09:00`，`NORMAL` 延后，`HIGH` 保留突破语义。

## 6. 测试与验收

每个事件至少覆盖：

1. **事务回滚**：业务抛错时，`notifications`、`assistant_deliveries` 都不存在。
2. **模板缺失**：业务提交成功，通知落 `FAILED`，`failureCode = TEMPLATE_NOT_FOUND`。
3. **变量缺失**：通知落 `FAILED`，业务不回滚。
4. **收件人未绑定**：1:1 交付落 `SKIPPED`，原因 `NOT_BOUND`。
5. **群目标不可用**：群交付落 `SKIPPED`，原因 `TARGET_DISABLED`。
6. **敏感内容**：`allowSensitive = true` 时金额/客户名称进入渲染内容；`false` 时被替换为 `***`。
7. **幂等**：同一 `dedupeKey` 重复发布只产生一条通知与一组交付。
8. **阶段 1 无回调**：不依赖任何回调即可完成发送与记录。

## 7. 事件契约规则

- `eventType` 只追加，不重命名、不复用已删除的值。
- 每个事件在每个启用渠道上必须有模板与策略；缺失时该渠道跳过，不影响其他渠道。
- `NOTIFICATION_EVENT_VARIABLES` 登记事件实际会提供的变量集合；策略显式绑定模板时按它校验占位符，新增事件或调整变量必须同步更新。
- `NOTIFICATION_VARIABLE_DEFINITIONS` 维护变量中文名、说明、示例、敏感标记、最大长度和建议必填；`GET /api/notifications/events` 以 `variableDefinitions` 暴露，模板编辑器据此展示并插入变量，不再让管理员手填变量名。
- 事件中文名、模板业务域、默认模板键与是否已接入由服务端常量统一维护，管理端通过 `GET /api/notifications/events` 读取；新增事件时同步补 `NOTIFICATION_EVENT_LABELS`、`NOTIFICATION_EVENT_TEMPLATE_DOMAIN`、`NOTIFICATION_EVENT_DEFAULT_TEMPLATE_KEY` 并确认 `IMPLEMENTED_NOTIFICATION_EVENT_TYPES`。
- 文案修改走模板版本，不改 `eventType` 语义。
- 新增事件前先确认收件人、变量、敏感标记、TTL 与文案；不要先写代码再补口径。

## 8. `SALES_ORDER_SUBMITTED`

新增页「确认提交订单」即触发，用于把订单信息与出单凭证推送到内部群。

| 项目 | 内容 |
| --- | --- |
| 发布位置 | `SalesOrderCommandService.create()` 的 Serializable 事务内，凭证关联与审计写入之后 |
| 事件类型 | `SALES_ORDER_SUBMITTED` |
| 默认模板键 | `sales.order.submitted` |
| 命令兜底目标 | `{ kind: 'USERS', userIds: [操作人] }`；实际发群由策略 `GROUP` 决定 |
| 幂等键 | `sales-order-submitted:${salesOrderId}` |
| 附件来源 | `salesOrder.issuanceVoucher`（出单凭证），发布时先 `activate` 后入队 |

变量：`orderNo`、`orderId`、`customerName`（敏感）、`customerFbName`、`customerLineName`、`orderDate`、`agreedTotalAmount`（敏感）、`currencyCode`、`lineCount`、`salesProducts`、`issuerName`。客户 FB/LINE 名称均为选填，未填写时发布为空字符串。

`salesProducts` 只取产品原名，不读个人别名与产品默认别名：目录行取产品当前名称，自定义行取用户填写的名称；目录行按产品聚合数量（大于 1 时 `名×数量`），自定义行独立，`+` 连接并按首次出现行号排序；不含补差价（目录行看 `exclude_from_shipping_mark`，自定义行按名称兜底）；整块超过 438 字按整项截断并以 `…` 收尾。整单产品全被排除时为空字符串，因此模板变量必须声明为非必填。

注意：

- 订单在创建事务内直接是 `CONFIRMED`，没有草稿到提交的二次状态；重复请求走创建幂等早返回，不会重复发布。
- 群目标必须 `internalOnly`，策略必须 `allowSensitive = true`，否则客户名/金额被脱敏、图片被 `SENSITIVE_BLOCKED` 拦下。
- 该事件只对「新订单」发布：创建时勾选「补发配件」的销售单（`sales_orders.is_replacement_parts = true`）在业务侧直接不调用发布，站内与企微同口径跳过，也不会留下 `notification` 记录。补发配件单仍正常派号、关联出单凭证并写审计。
- 量级上仍按「每张新订单一条」评估群消息噪声与微信风控，后续如要「金额阈值/指定业务员才发」需要另加业务条件。

## 9. `SALES_RECEIPT_CANCELLED`

订单侧在「待发群」或「待确认」阶段取消表外收款申请时触发，用于通知财务群停止处理。

| 项目 | 内容 |
| --- | --- |
| 发布位置 | `SalesReceiptService.cancel()` 事务内，状态更新与 `SALES_RECEIPT_CANCELLED` 审计之后 |
| 事件类型 | `SALES_RECEIPT_CANCELLED`（标签「收款取消」，域 `sales`） |
| 命令兜底目标 | `{ kind: 'PERMISSION', permissionCode: 'sales-receipts:review' }`；实际发群由 WECOM 渠道的 `GROUP` 目标决定 |
| 幂等键 | `sales-receipt-cancelled:${requestId}:v${version}` |
| 附件来源 | 无；纯文本通知，`NOTIFICATION_EVENT_MEDIA` 不登记该事件 |
| 迁移预建 | 仅 WECOM 群机器人渠道，`ROBOT` + `GROUP` + 空 `targetKeys` + `enabled=false` + `allowSensitive=true`；管理员需绑定内部群、补充正文并启用 |

变量：`collectionNo`、`submitterName`、`cancelledByName`（取消人）、`orderNo`、`customerName`、`amount`、`currencyCode`、`paymentType`、`paymentMethod`、`receivedAt`、`remark`、`fromStatus`（取消前状态：待发群/待确认）、`reason`（取消原因，必填）。

注意：

- 取消只推进申请状态并释放待审核额度，不生成正式收款、不改订单付款状态；通知配置缺失或群目标不可用时取消仍成功，通知落 `FAILED`。
- 待确认且已真实发群的水单消息无法撤回；取消通知只补充告知，可能晚于原水单消息送达。
