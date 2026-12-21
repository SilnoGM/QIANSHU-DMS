import type { ShipmentStorageClaimContainerChangeDto } from './shipment-storage.dto'

interface RecipientGroup {
  readonly containerBatchId: string
  readonly containerBatchName: string
  readonly lines: readonly string[]
  readonly marks: string[]
  firstLine: number
}

interface CodGroup {
  readonly containerBatchId: string
  readonly containerBatchName: string
  readonly lines: readonly string[]
  readonly cancel: boolean
  readonly marks: string[]
  firstLine: number
}

const ADDRESS_COUNTRY_PREFIX = /^(?:中国台湾|中國台灣)\s*/u

/**
 * 去掉地址快照开头的国家名，只处理第一级；与 Web 端复制文案保持同一口径。
 * 地址恰好只有国家名时按业务口径只去掉「中国」，保留「台湾」。
 */
function stripAddressCountryPrefix(address: string | null | undefined): string {
  const value = address?.trim() ?? ''
  if (value === '') {
    return ''
  }
  const stripped = value.replace(ADDRESS_COUNTRY_PREFIX, '')
  return stripped === '' ? value.replace(/^(?:中国|中國)(?=台湾|台灣)/u, '') : stripped
}

function formatCodAmount(value: string | null): string {
  // 与海运柜次页、调货复制文案保持一致：去掉无意义的全零小数，不引入千分位。
  return value === null ? '无代收' : `NT$ ${value.replace(/\.0+$/u, '')}`
}

function recipientChangeLines(change: ShipmentStorageClaimContainerChangeDto): string[] {
  return [
    change.beforeRecipientName !== change.afterRecipientName
      ? `客户姓名改为：${change.afterRecipientName}`
      : null,
    change.beforeRecipientPhone !== change.afterRecipientPhone
      ? `客户电话改为：${change.afterRecipientPhone}`
      : null,
    change.beforeRecipientAddress !== change.afterRecipientAddress
      ? `收件地址改为：${stripAddressCountryPrefix(change.afterRecipientAddress)}`
      : null,
  ].filter((value): value is string => value !== null)
}

function codChangeLines(change: ShipmentStorageClaimContainerChangeDto): {
  cancel: boolean
  lines: string[]
} {
  if (change.afterCodAmountTwd === null) {
    return {
      cancel: true,
      lines: [`原代收：${formatCodAmount(change.beforeCodAmountTwd)}，取消代收`],
    }
  }
  return {
    cancel: false,
    lines: [
      `原代收：${formatCodAmount(change.beforeCodAmountTwd)}`,
      `新代收改为：${formatCodAmount(change.afterCodAmountTwd)}`,
    ],
  }
}

function addMark(group: { marks: string[] }, mark: string): void {
  // 同一唛头可能被重复行引用；文案按唛头去重，避免出现“J-1、J-1”。
  if (!group.marks.includes(mark)) {
    group.marks.push(mark)
  }
}

function groupKey(batchId: string, lines: readonly string[]): string {
  return `${batchId}\u0000${JSON.stringify(lines)}`
}

function recipientBlock(group: RecipientGroup): string {
  return [
    '‼️【收件人信息修改】',
    `柜次：${group.containerBatchName}`,
    `唛头：${group.marks.join('、')}`,
    '',
    ...group.lines,
  ].join('\n')
}

function codBlock(group: CodGroup): string {
  return [
    group.cancel ? '‼️【代收款取消】' : '‼️【代收款修改】',
    `柜次：${group.containerBatchName}`,
    `唛头：${group.marks.join('、')}`,
    '',
    ...group.lines,
  ].join('\n')
}

/**
 * 把调货申请里的装柜修改快照拼成通知用多行文本块。
 *
 * 模板渲染器只做 `{{变量}}` 纯替换，没有条件与循环，因此收件人、代收货款、
 * 多柜次与合并唛头的判断必须在服务端完成。口径与 Web 端调货复制文案保持逐字一致；
 * Web 与 Server 分属独立依赖域不能共享源码，修改任何一侧都必须同步另一侧与测试。
 * 只读取申请快照中的 before/after 字段，因此审批通过时仍能准确描述修改前值。
 * 没有实际变化时返回空字符串，由通知模板的可选变量承载；函数本身不抛异常。
 */
export function buildClaimContainerCopyText(
  changes: readonly ShipmentStorageClaimContainerChangeDto[],
): string {
  const ordered = [...changes].sort((left, right) => left.lineNumber - right.lineNumber)
  const recipientGroups = new Map<string, RecipientGroup>()
  const codGroups = new Map<string, CodGroup>()

  for (const change of ordered) {
    const mark = change.oceanShippingMarkText?.trim() || '—'
    if (change.recipientChanged) {
      const lines = recipientChangeLines(change)
      if (lines.length > 0) {
        const key = groupKey(change.containerBatchId, lines)
        const group = recipientGroups.get(key) ?? {
          containerBatchId: change.containerBatchId,
          containerBatchName: change.containerBatchName,
          firstLine: change.lineNumber,
          lines,
          marks: [],
        }
        group.firstLine = Math.min(group.firstLine, change.lineNumber)
        addMark(group, mark)
        recipientGroups.set(key, group)
      }
    }
    if (change.codChanged) {
      const cod = codChangeLines(change)
      const key = groupKey(change.containerBatchId, cod.lines)
      const group = codGroups.get(key) ?? {
        cancel: cod.cancel,
        containerBatchId: change.containerBatchId,
        containerBatchName: change.containerBatchName,
        firstLine: change.lineNumber,
        lines: cod.lines,
        marks: [],
      }
      group.firstLine = Math.min(group.firstLine, change.lineNumber)
      addMark(group, mark)
      codGroups.set(key, group)
    }
  }

  const blocks = [
    ...[...recipientGroups.values()].map(group => ({
      firstLine: group.firstLine,
      kind: 'recipient' as const,
      text: recipientBlock(group),
    })),
    ...[...codGroups.values()].map(group => ({
      firstLine: group.firstLine,
      kind: 'cod' as const,
      text: codBlock(group),
    })),
  ].sort((left, right) => (
    left.firstLine - right.firstLine
    || (left.kind === right.kind ? 0 : left.kind === 'recipient' ? -1 : 1)
  ))

  return blocks.map(block => block.text).join('\n\n')
}
