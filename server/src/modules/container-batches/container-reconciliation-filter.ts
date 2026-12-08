import type { Prisma } from '../../generated/prisma/client'
import { ContainerReconciliationFilterDto } from './container-batch.dto'

/**
 * 装柜明细行「已对账」的唯一定义处（口径：批次完成才算）。
 *
 * 装柜行没有对账字段，锚点是批次成员行：该行被某个对账批次匹配、成员已核对，
 * 且所属批次已经完成。完成前强制全部成员核对，所以 `reconciledAt` 条件在完成批次里
 * 必然成立；这里仍显式保留，防止历史或异常数据把未核对的行算成已对账。
 * 列表统计、三态筛选与明细行颜色都从这里取，避免三处口径漂移。
 */
export const CONTAINER_RECONCILED_MEMBER_WHERE = {
  reconciledAt: { not: null },
  batch: { completedAt: { not: null } },
} satisfies Prisma.SlhReconciliationBatchLineWhereInput

/**
 * 对账三态按装柜明细行汇总，与绑定统计同一结构：
 * - FULL = 至少一行明细，且不存在「没有任何已核对且批次已完成成员行」的明细；
 * - PARTIAL = 已对账与未对账行同时存在；
 * - NONE = 没有任何已对账行，空柜并入 NONE，保证三态互斥且并集为全部柜次。
 */
export function reconciliationConditions(state: ContainerReconciliationFilterDto): Prisma.ContainerBatchWhereInput[] {
  if (state === ContainerReconciliationFilterDto.FULL) {
    return [
      { items: { some: {} } },
      { items: { none: { reconciliationBatchLines: { none: CONTAINER_RECONCILED_MEMBER_WHERE } } } },
    ]
  }
  if (state === ContainerReconciliationFilterDto.PARTIAL) {
    return [
      { items: { some: { reconciliationBatchLines: { some: CONTAINER_RECONCILED_MEMBER_WHERE } } } },
      { items: { some: { reconciliationBatchLines: { none: CONTAINER_RECONCILED_MEMBER_WHERE } } } },
    ]
  }
  if (state === ContainerReconciliationFilterDto.NONE) {
    return [{ items: { none: { reconciliationBatchLines: { some: CONTAINER_RECONCILED_MEMBER_WHERE } } } }]
  }
  return []
}

/** 在既有条件上叠加对账状态；`ALL` 不加条件，供计数在基准条件上逐个状态叠加。 */
export function withContainerReconciliationFilter(
  where: Prisma.ContainerBatchWhereInput,
  state: ContainerReconciliationFilterDto,
): Prisma.ContainerBatchWhereInput {
  const conditions = reconciliationConditions(state)
  if (conditions.length === 0) {
    return where
  }
  const existing = where.AND === undefined ? [] : Array.isArray(where.AND) ? where.AND : [where.AND]
  return { ...where, AND: [...existing, ...conditions] }
}
