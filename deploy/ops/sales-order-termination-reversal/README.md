# 销售单「撤销终止」生产执行清单

适用版本：包含提交 `92c52516` / `463a4cf5` / `e5dcf05c`（迁移 `20261209100000_sales_order_termination_reversal_enums`、`20261209101000_sales_order_termination_reversal_schema`）的版本。

本目录只包含操作说明与只读 SQL，不会被应用自动执行。

## 背景

三张 0 元销售单被误终止，货件被释放进寄仓；业务本意是取消订单。目标不是删数据，而是按受控流程收口：

> **撤销终止 → 误建采购链纠正 → 取消销售单**

| 销售单 | 货件 | 采购单 | 采购付款 | 寄仓成本 |
|---|---|---|---|---|
| SO/20261201-01068 | PKG/20261201-01111 | PO/20261201-01078 | 1,220.50（FUND/20261201-01698） | 1,220.50（退还 FUND/20261208-01875） |
| SO/20261201-01047 | PKG/20261201-01122 | PO/20261201-01089 | 无 | 0.00 |
| SO/20261201-01043 | PKG/20261201-01126 | PO/20261201-01093 | 389.00（FUND/20261201-01695） | 389.00（退还 FUND/20261208-01876） |

终态：销售单 `CANCELLED`、采购单/货件 `CANCELLED`、采购付款已作废并有资金反向、应付关闭、寄仓记录 `VOIDED`、寄仓成本退还被冲正、资金/审计/编号账本全部保留。

## 前置条件

1. 包含本功能的版本已部署，部署顺序为 **migration → server → web**；`prisma migrate status` 无待执行项。
2. 权限 `sales-orders:reverse-termination` 已存在且仅授予 `system_admin`；操作人具备 `system_admin`，取消步骤需要 `sales-orders:update`。
3. 已完成生产数据库备份并验证可恢复；维护窗口、操作人、复核人、财务对接人已确定。
4. 财务已确认重复付款的供应商退款安排；系统内的付款作废只做内部冲正，不代替线下退款。
5. 三票下游仍然干净：无柜次明细、无对账结算、无海快行/结算、无包装费、无寄仓认领/移仓。执行前用 `00-preflight.sql` 复核。
6. 明确中间态：Step 1 后销售单会回到 `CONFIRMED + PENDING`，采购单仍为 `PAID`；必须在同一维护窗口内完成 Step 2/3，不能长期停留。

## 执行方式

优先使用 Web 界面（自动带 CSRF/Session 与按钮权限校验），不建议直接手写 curl。三张单建议按金额从小到大执行，先用 0 成本单验证流程：

1. `SO/20261201-01047`（0 成本，无付款）
2. `SO/20261201-01043`（389.00）
3. `SO/20261201-01068`（1,220.50）

### Step 0：执行前只读检查

在数据库容器中执行 `00-preflight.sql`（只读）：

```bash
ssh <生产服务器SSH用户>@<生产服务器>
sudo -n docker exec -i qianshu-dms-db-1 sh -lc \
  'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -A -t -f -' \
  < deploy/ops/sales-order-termination-reversal/00-preflight.sql
```

要求全部满足：

- 三张销售单 `TERMINATED`；
- 寄仓记录 `IN_STORAGE`、归属 `STORAGE_POOL + ACTIVE`；
- 成本事件为 `RELEASE`，且对应资金批次未被冲正；
- 采购付款未作废、应付未关闭；
- 下游计数全为 0；
- 销售单无有效收款/处理中收款。

任意一项不符：停止，不要执行。

### Step 1：撤销终止

Web 路径：`运营 → 销售订单（全部）→ 状态筛选「已终止」→ 搜索销售单号 → 操作菜单「撤销终止」`。

弹窗内核对：

- 「前置检查通过」，阻断项为空；
- 寄仓记录数量、货件编号、成本合计正确；
- 输入销售单号（必须完全一致）；
- 原因填写：`重复补录，作废重复采购链`。

确认后预期：

- 销售单变为 `CONFIRMED / PENDING`；
- 对应寄仓记录变为 `VOIDED`；
- 生成 `RELEASE_REVERSAL` 成本事件与 `SHIPMENT_STORAGE.RELEASE_VOID` 资金反向批次；
- 归属事件恢复为 `SALES_ORDER ACTIVE`；
- 审计出现 `SALES_ORDER_TERMINATION_REVERSED`、`SHIPMENT_STORAGE_VOIDED`。

记录本次结果：`reversalId`、反向资金批次号、销售单新版本。

> 如果 Step 1 失败：事务整体回滚，不应有部分状态。重新执行 `00-preflight.sql`，确认无变化后再重试或停止。

### Step 2：误建采购链纠正

Web 路径：打开该销售单详情 → 「误建采购链纠正」。

核对：

- 销售单 `CONFIRMED + PENDING`；
- 阻断项为空（撤销终止产生的 `VOIDED` 寄仓记录不再阻断）；
- 采购单、待反冲付款金额正确（本单分别为 0、389.00、1,220.50）；
- 输入销售单号，原因：`重复补录，作废重复采购链`。

确认后预期：

- 采购付款作废并生成 `PURCHASE_PAYMENT.VOID` 反向资金批次；
- 采购单/货件 `CANCELLED`，发货/到仓事实清空；
- 应付 `closed_at` 非空；
- 销售单仍为 `CONFIRMED + PENDING`。

> 如果 Step 2 失败：**不要**跳过纠正直接取消销售单。销售单会停在 `CONFIRMED + PENDING`、采购单仍有效付款；修正阻断后重试纠正。仍失败则停止并升级，不要手工改表。

### Step 3：取消销售单

Web 路径：销售单详情/列表 → 「取消订单」，原因：`重复补录，作废重复采购链`。

预期：销售单 `CANCELLED`，状态历史保留 `TERMINATED → CONFIRMED → CANCELLED` 与履约 `WAREHOUSE_ARRIVED → PENDING`。

> 如果 Step 3 失败：此时已无有效采购单、无收款、未签收；按错误提示处理后重试取消即可。

## 执行后验证

执行 `20-verify.sql`（只读），逐单核对：

- 销售单 `CANCELLED`；
- 采购单/货件 `CANCELLED`，`shipped_at/warehouse_received_at/loaded_at/delivered_at` 均为空；
- 采购付款 `voided_at` 非空且 `fund_reversal_batch_id` 非空；
- 应付 `closed_at` 非空；
- 寄仓记录 `VOIDED`，撤销关联记录存在；
- 成本事件成对 `RELEASE` + `RELEASE_REVERSAL`；
- 资金批次净额 0（原 BUSINESS 与 REVERSAL 金额相加为 0）；
- 审计包含四个关键事件；
- 三票不再出现在 `IN_STORAGE`，销售单无有效采购单/收款。

最后人工核对：

- 「寄仓中」列表不再出现三票；
- 销售订单列表三张单为「已取消」；
- 采购单列表三张单为「已取消」，付款记录显示已作废；
- 财务确认供应商退款与内部反向批次对账，**线下退款不要重复作为新收入入账**。

## 中止与恢复

- **禁止**通过 SQL 直接 `UPDATE` 业务状态、删除货件/付款/资金/审计记录，或 `DISABLE TRIGGER` 绕过约束。
- Step 1 后若发现问题，不要继续；保留现场，重新跑预检 SQL，按实际状态决定重试纠正或取消。
- 数据库备份只作为最后恢复手段；本流程设计为向前重试，不需要回滚脚本。
- 若三票中任意一票出现柜次/对账/海快/包装费/认领/移仓，立即停止该票，交由财务/采运先处理下游，不要强行执行。

## 权限与账务口径

- 撤销终止与纠正：`system_admin`；取消销售单：`sales-orders:update`。
- 付款作废：内部生成 `PURCHASE_PAYMENT.VOID` 反向批次；供应商退款线下完成。
- 寄仓成本冲正：内部生成 `SHIPMENT_STORAGE.RELEASE_VOID` 反向批次；与付款反向合计净额 0。
- 审计、资金、编号账本只追加，不删除。

## 执行记录

| 销售单 | 操作人 | Step 1 时间/reversalId | Step 2 时间/纠正结果 | Step 3 时间 | 复核人 | 备注 |
|---|---|---|---|---|---|---|
| SO/20261201-01047 |  |  |  |  |  | 0 成本 |
| SO/20261201-01043 |  |  |  |  |  | 389.00 |
| SO/20261201-01068 |  |  |  |  |  | 1,220.50 |
