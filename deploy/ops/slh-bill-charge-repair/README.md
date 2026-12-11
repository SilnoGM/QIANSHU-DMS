# 顺联航账单费用明细修复（2026-12-11）

本目录只包含操作文件，不会被应用自动执行。

## 背景与口径

生产账单存在 12 行「备注费用拆解与票面列不一致」，结算时会被
`SLH_RECON_ALLOCATION_BREAKDOWN_MISMATCH` 拦截。业务口径已确认：

- 附加费为空/0 时，备注里的 `重货费100` 按**不收费**处理，删除对应的 CNY 100 费用行；
- `CBILL/202612-01` 第 4 行的 `换电池2800台币` 按**不收费**处理，删除该 TWD 2800 费用行；
- 两行解析器误判只改费用行币种，票面列和账单汇总都不动。

所有改动只落在派生表 `slh_bill_line_charges`，**不修改** `slh_bill_lines`、
`slh_bills`、`reported_*`、`source_data` 或原件，因此不会产生「账单自报 vs 明细累加」
差异，也不需要停用账单/明细的不可变触发器。

## 修复清单

| 账单 | 行 | 动作 |
|---|---|---|
| CBILL/202612-06 | 25、26、28 | 删除 `HEAVY_CARGO / CNY / 100.00` |
| CBILL/202612-26 | 8、9、10、11、13 | 删除 `HEAVY_CARGO / CNY / 100.00` |
| CBILL/202612-29 | 14 | 删除 `HEAVY_CARGO / CNY / 100.00` |
| CBILL/202612-01 | 4 | 删除 `HEAVY_CARGO / CNY / 100.00`、`OTHER / TWD / 2800.00` |
| CBILL/202612-14 | 3 | `REMOTE_AREA / 2000.00` 币种 CNY → TWD |
| CBILL/202612-31 | 6 | `WAITING / 1000.00` 币种 CNY → TWD |

合计 13 条动作：11 条删除、2 条改币种。12 行当前都未核对、未入账。

## 已知限制

`CBILL/202612-01` 第 4 行目前没有关联柜次，0729柜里也没有 `H-072930` 唛头；
同账单第 1–4 行都不在任何批次里。费用修复后，该行仍无法结算，需要先修正装柜/匹配数据
或确认该账单行的真实来源。

## 文件

| 文件 | 用途 |
|---|---|
| `00-preflight.sql` | 只读预检：确认 13 条动作各自命中唯一费用行，且目标行未核对、未入账 |
| `05-backup.sql` | 把目标费用行导出为 CSV，供人工回滚 |
| `10-apply.sql` | 单事务执行：断言 → 删除/改币种 → 一致性校验 → 提交 |
| `20-verify.sql` | 修复后只读验证：受影响账单应为 0 行不一致 |

## 执行顺序

1. 完成生产数据库备份，并确认可恢复。
2. 在 db 容器内执行预检：

   ```bash
   sudo docker compose -f /srv/qianshu-dms/docker-compose.yml exec -T db \
     psql -U <DB_USER> -d <DB_NAME> -v ON_ERROR_STOP=1 \
     -f - < 00-preflight.sql | tee slh-charge-repair-preflight.log
   ```

   预检必须输出 13 行目标费用行；任何断言失败都会直接报错退出。

3. 导出回滚文件：

   ```bash
   sudo docker compose -f /srv/qianshu-dms/docker-compose.yml exec -T db \
     psql -U <DB_USER> -d <DB_NAME> -v ON_ERROR_STOP=1 \
     -f - < 05-backup.sql > slh-charge-repair-backup.csv
   ```

   确认 CSV 行数为 13 且包含 `id`、`currency_code` 等列后再继续。

4. 执行修复：

   ```bash
   sudo docker compose -f /srv/qianshu-dms/docker-compose.yml exec -T db \
     psql -U <DB_USER> -d <DB_NAME> -v ON_ERROR_STOP=1 \
     -f - < 10-apply.sql | tee slh-charge-repair-apply.log
   ```

   看到 `COMMIT` 才表示已写入；任何断言失败都会整体回滚，触发器也随之恢复。

5. 验证：

   ```bash
   sudo docker compose -f /srv/qianshu-dms/docker-compose.yml exec -T db \
     psql -U <DB_USER> -d <DB_NAME> -v ON_ERROR_STOP=1 \
     -f - < 20-verify.sql | tee slh-charge-repair-verify.log
   ```

   验证查询应返回 0 行不一致；如果仍有行，停止后续结算并人工核对。

6. 回到系统，在现有批次确认剩余行核对。`CBILL/202612-29` 第 14 行按票面结算金额为
   3,767.98 CNY；`CBILL/202612-01` 第 4 行需先解决匹配问题。

## 回滚

优先使用执行前的数据库备份恢复。若只需回滚本次费用行，可用 `05-backup.sql`
导出的 CSV 人工恢复：删除的 11 行按原 `id`、`line_id`、`charge_type`、
`currency_code`、`amount`、`source_remark_text`、`created_at` 重新插入；两条改币种的行
改回 CNY。恢复同样需要临时停用 `slh_bill_line_charges_immutable_trigger`，
并在同一事务内完成。

## 安全说明

- 不要在生产直接执行未经预检的 SQL；
- 不要把 CSV 或日志提交到仓库；
- 本次不涉及 `sales_orders`、`fund_posting_batches`、`sales_order_payments`。
