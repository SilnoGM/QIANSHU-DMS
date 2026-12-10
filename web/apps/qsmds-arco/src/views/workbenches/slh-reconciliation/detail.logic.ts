import type { SlhBillVolumeDifference } from '../slh-bills/display.logic'
import type { SlhReconciliationBatchMemberDto } from '@/api/generated/types.gen'
import type {
  QsReconciliationLineSwitcherItem,
  QsReconciliationLineSwitcherTone,
} from '@/components/business/QsReconciliationLineSwitcher/types'
import type { QsStatusTagTone } from '@/utils/status-tag-tone'
import Decimal from 'decimal.js'
import {
  formatSlhBillAmount,
  formatSlhBillDimensions,
  formatSlhBillVolume,
  formatSlhBillWeight,
  groupSlhBillCharges,
  resolveSlhBillVolumeDifference,
} from '../slh-bills/display.logic'

/** 文案键是动态拼的，类型检查管不到；用例按同一签名断言键与参数拼接规则。 */
export type SlhReconciliationTranslate = (key: string, params?: Record<string, unknown>) => string

/**
 * 明细行五态 → 切换器语义色：等待核对琥珀、挂起红、自动/手动核对均绿、已入账中性灰。
 * 挂起由成员行上的 OPEN 问题单派生，不改变账单三态（挂起仍是未对账）；
 * 已核对再按有效结算的 origin 区分自动与手动；已入账是终态，优先于核对来源。
 */
export const SLH_RECONCILIATION_LINE_TONES: Readonly<Record<string, QsReconciliationLineSwitcherTone>> = {
  PENDING: 'warning',
  HELD: 'danger',
  AUTO_RECONCILED: 'success',
  MANUAL_RECONCILED: 'success',
  POSTED: 'neutral',
}

/** 这一行是否已挂起：存在 OPEN 问题单即视为挂起，允许完成批次时跳过。 */
export function isSlhReconciliationMemberHeld(
  member: Pick<SlhReconciliationBatchMemberDto, 'issue'>,
): boolean {
  return member.issue !== null && member.issue !== undefined
}

/**
 * 冻结成员 → 切换器项。`value` 用明细行 id（创建范围比对与核对动作都以它为准），
 * `label` 用唛头，缺唛头时与账单明细列同一口径显示占位符。
 * 状态优先反映挂起：挂起行仍可选，但完成批次时允许跳过。
 */
export function buildSlhReconciliationLineItems(
  members: readonly SlhReconciliationBatchMemberDto[],
  translate: SlhReconciliationTranslate,
): readonly QsReconciliationLineSwitcherItem[] {
  const missing = translate('slhBill.valueMissing')
  return members.map((member) => {
    const held = isSlhReconciliationMemberHeld(member)
    const reconciled = isSlhReconciliationMemberReconciled(member)
    const posted = (member.fundPostedAt ?? null) !== null
    const status = held
      ? 'HELD'
      : posted
        ? 'POSTED'
        : reconciled
          ? (member.settlementOrigin === 'AUTO' ? 'AUTO_RECONCILED' : 'MANUAL_RECONCILED')
          : 'PENDING'
    return {
      value: member.lineId,
      label: member.shippingMarkText === null
        || member.shippingMarkText === undefined
        || member.shippingMarkText.trim() === ''
        ? missing
        : member.shippingMarkText,
      status,
      statusLabel: translate(`slhReconciliation.detail.lineStatus.${status}`),
    }
  })
}

/**
 * 完成批次的多步加载器步骤：三步只是这一次单请求的叙事——服务端在同一个事务里取账户、
 * 校验规则比例并逐笔入账，前端无法观察阶段边界。因此只有最后一步携带真实请求：那一步
 * 就是这次入账本身，挂在前面会让后续步骤与事实不符。展示时长由加载器自己保证（最短 2 秒）。
 */
const SLH_RECONCILIATION_COMPLETE_STEP_KEYS = [
  'slhReconciliation.detail.completeSteps.accounts',
  'slhReconciliation.detail.completeSteps.rules',
  'slhReconciliation.detail.completeSteps.posting',
] as const

export interface SlhReconciliationCompleteStep {
  readonly text: string
  readonly action?: () => Promise<void>
}

export function buildSlhReconciliationCompleteSteps(
  translate: SlhReconciliationTranslate,
  runPosting: () => Promise<void>,
): SlhReconciliationCompleteStep[] {
  const lastIndex = SLH_RECONCILIATION_COMPLETE_STEP_KEYS.length - 1
  return SLH_RECONCILIATION_COMPLETE_STEP_KEYS.map((key, index) => (
    index === lastIndex ? { text: translate(key), action: runPosting } : { text: translate(key) }
  ))
}

/** 选中值由页面持有；成员被替换或清空时解析为 null，由页面负责校正模型值。 */
export function resolveSlhReconciliationSelectedMember(
  members: readonly SlhReconciliationBatchMemberDto[],
  selectedLineId: string | null,
): SlhReconciliationBatchMemberDto | null {
  if (selectedLineId === null) {
    return null
  }
  return members.find(member => member.lineId === selectedLineId) ?? null
}

/** 这一行是否已经核对过：账单明细行的三态就是唯一判据（批次成员与账单行同步标记）。 */
export function isSlhReconciliationMemberReconciled(
  member: SlhReconciliationBatchMemberDto,
): boolean {
  return member.reconciliationStatus === 'RECONCILED'
}

/** 金额字段额外下发的原始值：模板据此改用 AmountDisplay，空值仍走占位符。 */
export interface SlhReconciliationAmountValue {
  readonly value: string | null
  readonly currency: string
}

export interface SlhReconciliationLineField {
  readonly id: string
  /** 已翻译的字段名。 */
  readonly label: string
  /** 文本形态：列表、复制与用例统一断言它；金额行由模板改用 amount 渲染。 */
  readonly value: string
  /** 金额行才有：原始金额与币种（由 AmountDisplay 负责符号、千分位与币种精度）。 */
  readonly amount?: SlhReconciliationAmountValue
  /** 人员行才有：交给 QsPersonDisplay 渲染的显示名与头像；缺名时不下发，模板回落占位符文本。 */
  readonly person?: string
  readonly personAvatarUrl?: string | null
  /** 金额块里才有的位置标记：总额行（大号加粗）与余额行（非零时染红），其余金额行不下发。 */
  readonly emphasis?: 'total' | 'balance'
  /** 长文本字段才有：单行截断，超长时悬停给完整值（模板按需挂浮层）。 */
  readonly truncate?: true
  /** 多行值的字段（收货信息）：值按行拆开展示，`value` 仍是拼好的兜底文本。 */
  readonly lines?: readonly string[]
}

/** 订单侧单个维度的状态标签：维度名用于无障碍朗读，标签文案与色调由本模块查表给出。 */
export interface SlhReconciliationStatusTag {
  readonly dimension: string
  readonly label: string
  readonly tone: QsStatusTagTone
}

/** 账单面板顶部的身份标签：文案自洽（如「第 31 行」），色调只决定浅色底。 */
export interface SlhReconciliationIdentityTag {
  readonly text: string
  readonly tone: QsStatusTagTone
}

/** 账单面板费用块里的一行：emphasis 决定字号与颜色，tag 是该行的费别标签（如「重货费」）。 */
export interface SlhReconciliationBillAmountRow {
  readonly id: string
  readonly label: string
  readonly value: string
  readonly amount?: SlhReconciliationAmountValue
  /** total＝总额（大号加粗）；cod＝代收货款（大号加粗、蓝色，与核对焦点同源同色）；warning＝台币杂费。 */
  readonly emphasis?: 'cod' | 'total' | 'warning'
  readonly tag?: SlhReconciliationIdentityTag
}

/** 账单面板的一段：字段段（货物明细 / 收货与备注）或费用段（费用结算）。 */
export type SlhReconciliationBillSection
  = | {
    readonly id: 'cargo' | 'recipient'
    readonly label: string
    readonly fields: readonly SlhReconciliationLineField[]
  }
  | {
    readonly id: 'fees'
    readonly label: string
    /** 费用结算按币种分块：人民币一块（合计应付 + 三项费用）、台币一块（代收货款 + 杂费明细）。 */
    readonly blocks: readonly SlhReconciliationFeeBlock[]
  }

/** 费用结算里的一块：一个总额 + 可选的明细合计行 + 虚线之后的明细。 */
export interface SlhReconciliationFeeBlock {
  /** 币种分块的稳定标识；台币块是核对焦点之一，恒开流光边框。 */
  readonly id: 'cny' | 'twd'
  /** 核对焦点块：恒定开流光边框（不随值有无变化）。 */
  readonly beam?: true
  /** 块头：合计应付人民币或代收货款台币（大号）。 */
  readonly headline: SlhReconciliationBillAmountRow
  /** 明细的合计行（台币杂费合计）：排在明细之上，不参与明细列表。 */
  readonly summary?: SlhReconciliationBillAmountRow
  /** 虚线之后的明细：人民币三项费用或台币杂费逐项。 */
  readonly details: readonly SlhReconciliationBillAmountRow[]
}

/** 装柜面板里的一段：段标题 + 字段行（货物明细 / 收货与备注）。 */
export interface SlhReconciliationLoadingSection {
  readonly label: string
  readonly fields: readonly SlhReconciliationLineField[]
}

/** 装柜明细行面板：顶部信息块（入仓单号 + 匹配依据标签）＋货物明细＋代收货款块＋收货与备注。 */
export interface SlhReconciliationLoadingItemPanel {
  readonly receiptReference: SlhReconciliationLineField
  readonly tags: readonly SlhReconciliationIdentityTag[]
  readonly cargo: SlhReconciliationLoadingSection
  /** 费用详情段：目前只有代收货款块（对账焦点之一）。 */
  readonly fee: SlhReconciliationLoadingFeeSection
  readonly recipient: SlhReconciliationLoadingSection
}

/** 费用详情段：段标题 + 边框块里的金额行。 */
export interface SlhReconciliationLoadingFeeSection {
  readonly label: string
  readonly amount: SlhReconciliationBillAmountRow
  /** 核对焦点块：恒定开流光边框（不随值有无变化）。 */
  readonly beam: true
}

/** 账单明细行面板：顶部信息块（入仓单号 + 身份标签）＋三段内容（货物明细 / 费用结算 / 收货与备注）。 */
export interface SlhReconciliationBillLinePanel {
  readonly receiptReference: SlhReconciliationLineField
  readonly tags: readonly SlhReconciliationIdentityTag[]
  readonly sections: readonly SlhReconciliationBillSection[]
}

/**
 * 订单区块（销售 / 采购）：信息块（单号 + 三个维度的状态徽章）＋关键字段行＋金额块。
 * 金额块首项是总额、末项是余额，末项非零时带 balance 标记由模板染红。
 */
export interface SlhReconciliationOrderSection {
  readonly id: 'purchase' | 'sales'
  /** 已翻译的区块标题。 */
  readonly label: string
  /** 销售段对应的销售单 ID；采购段为 null。实际收款金额据此打开订单收款弹窗。 */
  readonly salesOrderId: string | null
  /** 信息块第一行：订单单号。 */
  readonly orderNo: SlhReconciliationLineField
  /** 信息块第二行：状态徽章，取值缺失的维度不出现。 */
  readonly states: readonly SlhReconciliationStatusTag[]
  /** 关键字段行：客户信息（姓名 · 电话合并）、完整地址、人员等。 */
  readonly fields: readonly SlhReconciliationLineField[]
  /** 金额块：总额 → 三项明细 → 余额。 */
  readonly amountFields: readonly SlhReconciliationLineField[]
  /** 核对焦点块：销售段的金额块恒定开流光边框（采购段不开）。 */
  readonly beam?: true
}

/**
 * 「实际已收款」金额是否可点击查看收款明细。
 *
 * 只有销售段且能定位到销售单时才可点；采购段和缺失销售单的历史行保持纯展示，
 * 避免打开一个没有订单 ID 的弹窗。
 */
export function isSlhOrderAmountClickable(
  section: SlhReconciliationOrderSection,
  fieldId: string,
): boolean {
  return section.id === 'sales'
    && fieldId === 'receivedAmount'
    && section.salesOrderId !== null
}

/**
 * 三个面板共用的格式化口径，与账单明细列同源：
 * 金额 2 位小数、材积带「材」、尺寸 `215×137×113 CM`、重量带单位、费用明细按币种分组；
 * 空值与「本行不涉及」同义，一律占位符，不回显原始 null。
 */
function createFieldFormatters(translate: SlhReconciliationTranslate) {
  const missing = translate('slhBill.valueMissing')
  const cai = translate('slhBill.unit.cai')
  const text = (value: string | null | undefined) => (
    value === null || value === undefined || value.trim() === '' ? missing : value
  )
  return {
    missing,
    text,
    amount: (value: string | null | undefined) => formatSlhBillAmount(value) ?? missing,
    /** 金额行下发给模板的原始值；缺失（本行不涉及）时返回 undefined，让模板回落到占位符文本。 */
    amountValue: (value: string | null | undefined, currency: string): SlhReconciliationAmountValue | undefined => (
      value === null || value === undefined || value.trim() === '' ? undefined : { value, currency }
    ),
    volume: (value: string | null | undefined) => {
      const formatted = formatSlhBillVolume(value)
      return formatted === null ? missing : `${formatted} ${cai}`
    },
    /** 人员行：有名字时下发 person 让模板改用 QsPersonDisplay，缺名字仍走占位符。 */
    person: (
      name: string | null | undefined,
      avatarUrl: string | null | undefined,
    ): { readonly value: string, readonly person?: string, readonly personAvatarUrl?: string | null } => {
      const displayName = text(name)
      return displayName === missing
        ? { value: displayName }
        : { value: displayName, person: displayName, personAvatarUrl: avatarUrl ?? null }
    },
    /** 收费材积在装柜行按 0.5 材步进，与其它材积字段一样带单位展示。 */
    chargeableVolume: (value: number | null | undefined) => (
      value === null || value === undefined ? missing : `${value} ${cai}`
    ),
    dimensions: (line: Pick<SlhReconciliationBatchMemberDto, 'lengthCm' | 'widthCm' | 'heightCm'>) => {
      const dimensions = formatSlhBillDimensions(line)
      return dimensions === null ? missing : `${dimensions} ${translate('slhBill.unit.cm')}`
    },
    weight: (line: Pick<SlhReconciliationBatchMemberDto, 'grossWeightKg' | 'weightUnit'>) => (
      formatSlhBillWeight(line) ?? missing
    ),
  }
}

/**
 * 材积行里的括注：主值取系统计算材积，括号里给与账单自报的比较结果（一致 / 差异）；
 * 任一侧缺失就没有括注。账单面板与装柜面板共用，两侧同一行同一措辞。
 */
function volumeComparisonNote(
  difference: SlhBillVolumeDifference | null,
  translate: SlhReconciliationTranslate,
): string {
  if (difference === null) {
    return ''
  }
  return difference.tone === 'even'
    ? `（${translate('slhReconciliation.detail.billVolumeEven')}）`
    : `（${translate('slhBill.line.volumeDifferenceCai')} ${difference.text}）`
}

/**
 * 账单明细行面板：顶部信息块（入仓单号 + 行号/柜号/装柜日期）＋货物明细＋费用结算＋收货与备注。
 *
 * 取值与账单明细列同源，三处合并按对账阅读顺序重组：箱数+重量、系统材积+（自报比较）、
 * 计价方式+类别+单价；台币杂费逐项列出（合计与逐项之和逐行一致，避免同一笔钱出现两次），
 * 人民币费用并入附加费并以费别标签标注（本账单里恒为「重货费」）。
 * 字段名与费别沿用账单域既有键，保证同一事实在明细列与这里的措辞一致。
 * 对账状态与核对留痕按产品要求不在此展示，匹配依据属于柜次侧（放在装柜明细行面板）。
 */
export function buildSlhReconciliationBillLinePanel(
  member: SlhReconciliationBatchMemberDto,
  translate: SlhReconciliationTranslate,
): SlhReconciliationBillLinePanel {
  const { missing, text, amount, amountValue, volume, dimensions, weight } = createFieldFormatters(translate)
  const difference = resolveSlhBillVolumeDifference(member)
  const chargeGroups = groupSlhBillCharges(member.charges)
  const chargeItems = (currencyCode: string) => chargeGroups
    .filter(group => group.currencyCode === currencyCode)
    .flatMap(group => group.items)
  // 附加费的费别标签：账单里的人民币费用已经并进附加费列，标签说明这笔钱是什么费。
  const cnyChargeTypes = [...new Set(chargeItems('CNY').map(item => item.chargeType))]
  const surchargeTag: SlhReconciliationIdentityTag | undefined = member.surchargeAmountCny === null || cnyChargeTypes.length === 0
    ? undefined
    : {
        text: cnyChargeTypes.map(type => translate(`slhBill.chargeType.${type}`)).join('、'),
        tone: 'warning',
      }
  // 台币杂费逐项：费别 + 金额（与账单明细列同一精度），整行橙红强调。
  // 合计来自账单列而不是费用行推导，所以它恒作明细的合计行单独展示；没有费用行时就是这一行的值。
  const twdChargeRows: SlhReconciliationBillAmountRow[] = chargeItems('TWD').map((item, index) => ({
    id: `charge-${item.chargeType}-${index}`,
    label: translate(`slhBill.chargeType.${item.chargeType}`),
    value: amount(item.amount) ?? missing,
    amount: amountValue(item.amount, 'TWD'),
    emphasis: 'warning',
  }))
  const volumeNote = volumeComparisonNote(difference, translate)
  const recipientLines = [member.recipientName, member.recipientAddress, member.recipientPhones]
    .map(value => text(value))
    .filter(value => value !== missing)
  return {
    receiptReference: {
      id: 'warehouseReceiptReference',
      label: translate('slhBill.line.warehouseReceiptReference'),
      // 承运方与序号都在原始值里（如「500229791776（安能） -1」）：原样展示，不解析。
      value: text(member.warehouseReceiptReference),
    },
    tags: [
      // 行号沿用账单明细列的模板键：它说的就是原表行号，不是批次内顺序。
      { text: translate('slhBill.line.lineNumberValue', { line: member.sourceRowNumber }), tone: 'info' },
      { text: text(member.containerBatchNameText), tone: 'info' },
      { text: text(member.loadingDate), tone: 'neutral' },
    ],
    sections: [
      {
        id: 'cargo',
        label: translate('slhReconciliation.detail.billCargoGroup'),
        fields: [
          { id: 'goodsName', label: translate('slhBill.line.goodsName'), value: text(member.goodsName), truncate: true },
          { id: 'shippingMark', label: translate('slhBill.line.shippingMark'), value: text(member.shippingMarkText), truncate: true },
          { id: 'packageCount', label: translate('slhBill.line.packageCount'), value: `${member.packageCount} ${member.packageUnit ?? ''}`.trim() },
          { id: 'weight', label: translate('slhBill.line.weight'), value: weight(member) },
          { id: 'dimensions', label: translate('slhBill.line.dimensions'), value: dimensions(member) },
          { id: 'volumeCai', label: translate('slhBill.line.volumeCai'), value: `${volume(member.volumeCai)}${volumeNote}` },
          {
            id: 'chargeRule',
            label: translate('slhReconciliation.detail.billChargeRule'),
            value: [
              // 契约标的是可选，服务端实际会对缺失回 null：真值判断与账单明细列同一写法。
              member.pricingBasis ? translate(`slhBill.pricingBasis.${member.pricingBasis}`) : missing,
              `${translate('slhBill.line.categoryCode')} ${text(member.categoryCode)}`,
              `${translate('slhBill.line.unitPriceAmount')} ${text(member.unitPriceAmount)}`,
            ].join(' | '),
          },
        ],
      },
      {
        id: 'fees',
        label: translate('slhReconciliation.detail.billFeeGroup'),
        blocks: [
          {
            id: 'cny',
            // 人民币块：合计应付＋基础运费/附加费/代收手续费（三者之和恒等于合计）。
            headline: {
              id: 'payableAmountCny',
              label: translate('slhBill.line.payableAmountCny'),
              value: amount(member.payableAmountCny) ?? missing,
              amount: amountValue(member.payableAmountCny, 'CNY'),
              emphasis: 'total',
            },
            details: [
              {
                id: 'freightAmountCny',
                label: translate('slhBill.line.freightAmountCny'),
                value: amount(member.freightAmountCny) ?? missing,
                amount: amountValue(member.freightAmountCny, 'CNY'),
              },
              {
                id: 'surchargeAmountCny',
                label: translate('slhBill.line.surchargeAmountCny'),
                value: amount(member.surchargeAmountCny) ?? missing,
                amount: amountValue(member.surchargeAmountCny, 'CNY'),
                tag: surchargeTag,
              },
              {
                id: 'codHandlingAmountCny',
                label: translate('slhBill.line.codHandlingAmountCny'),
                value: amount(member.codHandlingAmountCny) ?? missing,
                amount: amountValue(member.codHandlingAmountCny, 'CNY'),
              },
            ],
          },
          {
            id: 'twd',
            // 台币块：代收货款＋台币杂费合计（明细的合计行）＋杂费逐项；恒定开流光边框。
            beam: true,
            headline: {
              // 与核对焦点区的「账单代收货款」同一字段、同一组件：蓝色身份也一致。
              id: 'codAmountTwd',
              label: translate('slhBill.line.codAmountTwd'),
              value: amount(member.codAmountTwd) ?? missing,
              amount: amountValue(member.codAmountTwd, 'TWD'),
              emphasis: 'cod',
            },
            summary: {
              id: 'ntdSurchargeAmountTwd',
              label: translate('slhBill.line.ntdSurchargeAmountTwd'),
              value: amount(member.ntdSurchargeAmountTwd) ?? missing,
              amount: amountValue(member.ntdSurchargeAmountTwd, 'TWD'),
            },
            details: twdChargeRows,
          },
        ],
      },
      {
        id: 'recipient',
        label: translate('slhReconciliation.detail.groupRecipient'),
        fields: [
          {
            id: 'recipientInfo',
            label: translate('slhBill.line.recipientInfo'),
            // 收货信息按名称 / 地址 / 电话叠三行展示：原始串仍可在账单明细列查到。
            value: recipientLines.length === 0 ? missing : recipientLines.join(' / '),
            lines: recipientLines,
          },
          // 备注按正文文本呈现，不铺底色（与账单原表的「备注」列观感一致）。
          { id: 'remark', label: translate('slhBill.line.remark'), value: text(member.remark) },
        ],
      },
    ],
  }
}

/**
 * 装柜明细行信息：顶部信息块（装柜侧入仓单号 + 匹配依据标签）＋货物明细＋代收货款块＋收货与备注。
 *
 * 匹配依据（匹配方式 / 匹配柜号 / 货件号）从字段段升为顶部标签：它们是「怎么找到这一行的」，
 * 与单号同属这一行的身份；段标题与账单侧同名（货物明细 / 收货与备注），两侧同名行便于逐项对照。
 * 代收货款台币是对账焦点之一，单独成块并与核对焦点区同源；字段名沿用账单侧的叫法，
 * 让同一页里两侧的同一概念用同一个词，只有与账单侧重名的那一项加「装柜」前缀区分。
 */
export function buildSlhReconciliationLoadingItemPanel(
  member: SlhReconciliationBatchMemberDto,
  translate: SlhReconciliationTranslate,
): SlhReconciliationLoadingItemPanel {
  const { missing, text, amount, amountValue, volume, chargeableVolume, dimensions, weight } = createFieldFormatters(translate)
  const item = member.matchedLoadingItem
  const volumeNote = volumeComparisonNote(resolveSlhBillVolumeDifference(item), translate)
  const recipientLines = [item.recipientName, item.recipientAddress, item.recipientPhone]
    .map(value => text(value))
    .filter(value => value !== missing)
  return {
    receiptReference: {
      id: 'warehouseReceiptReference',
      label: translate('slhBill.line.warehouseReceiptReference'),
      value: text(item.warehouseReceiptReference),
    },
    tags: [
      // 标签只给值：匹配方式、柜号与货件号放在同一行本就是一组身份信息，前缀说明是重复的。
      { text: translate(`slhReconciliation.detail.matchSourceValue.${member.matchSource}`), tone: 'info' },
      { text: `${member.matchedContainerBatchName} #${member.matchedLoadingItemLineNumber}`, tone: 'info' },
      // 缺失时与其它字段一样走占位符。
      { text: text(item.shipmentNo), tone: 'neutral' },
    ],
    cargo: {
      // 与账单侧同名：两侧同一段内容用同一个词，便于左右逐项对照。
      label: translate('slhReconciliation.detail.billCargoGroup'),
      fields: [
        { id: 'goodsName', label: translate('slhBill.line.goodsName'), value: text(item.goodsName), truncate: true },
        { id: 'shippingMark', label: translate('slhBill.line.shippingMark'), value: text(item.oceanShippingMarkText), truncate: true },
        { id: 'packageCount', label: translate('slhBill.line.packageCount'), value: `${item.packageCount} ${item.packageUnit ?? ''}`.trim() },
        { id: 'weight', label: translate('slhBill.line.weight'), value: weight(item) },
        { id: 'dimensions', label: translate('slhBill.line.dimensions'), value: dimensions(item) },
        // 与账单面板同款：系统计算材积带与账单自报的比较括注，收费材积单独一行。
        { id: 'volumeCai', label: translate('slhBill.line.volumeCai'), value: `${volume(item.volumeCai)}${volumeNote}` },
        { id: 'chargeableVolumeCai', label: translate('slhReconciliation.detail.chargeableVolume'), value: chargeableVolume(item.chargeableVolumeCai) },
      ],
    },
    fee: {
      label: translate('slhReconciliation.detail.loadingFeeGroup'),
      // 装柜代收货款是对账焦点之一：恒定开流光边框（值缺失也照常亮）。
      beam: true,
      amount: {
        // 与核对焦点区的「装柜代收货款」同一字段、同一组件、同一格式。
        id: 'codAmountTwd',
        label: translate('slhReconciliation.detail.loadingCodAmount'),
        value: amount(item.codAmountTwd) ?? missing,
        amount: amountValue(item.codAmountTwd, 'TWD'),
        emphasis: 'total',
      },
    },
    recipient: {
      label: translate('slhReconciliation.detail.groupRecipient'),
      fields: [
        {
          id: 'recipientInfo',
          label: translate('slhBill.line.recipientInfo'),
          // 名称 / 地址 / 电话叠三行，与账单侧的收货信息同一形态。
          value: recipientLines.length === 0 ? missing : recipientLines.join(' / '),
          lines: recipientLines,
        },
        // 备注按正文文本呈现，不铺底色（与账单原表的「备注」列观感一致）。
        { id: 'remark', label: translate('slhBill.line.remark'), value: text(item.remark) },
      ],
    },
  }
}

/** 采购订单三维状态色调：与 purchase-order-desc.logic 的既有口径一致（取消红、待审黄、其余绿）。 */
const PURCHASE_STATUS_TONES = {
  order: { PENDING_REVIEW: 'warning', CONFIRMED: 'success', COMPLETED: 'success', CANCELLED: 'danger' },
  fulfillment: { ORDERED: 'info', PREPARING: 'warning', PARTIALLY_SHIPPED: 'warning', SHIPPED: 'info', SIGNED: 'success' },
  payment: { UNPAID: 'danger', PARTIALLY_PAID: 'warning', PAID: 'success' },
} as const satisfies Record<string, Readonly<Record<string, QsStatusTagTone>>>

/** 销售订单三维状态色调：项目里没有既有映射，按同一套语义给出（草稿中性、待对账黄、完成绿、取消红）。 */
const SALES_STATUS_TONES = {
  order: { DRAFT: 'neutral', CONFIRMED: 'success', PENDING_RECONCILIATION: 'warning', COMPLETED: 'success', CANCELLED: 'danger' },
  fulfillment: { PENDING: 'info', PREPARING: 'warning', LAND_TRANSIT: 'info', WAREHOUSE_ARRIVED: 'info', SEA_TRANSIT: 'info', SIGNED: 'success' },
  payment: { UNPAID: 'danger', PARTIALLY_PAID: 'warning', PAID: 'success' },
} as const satisfies Record<string, Readonly<Record<string, QsStatusTagTone>>>

/** 地址开头的国家前缀：地址快照按「国家+省+市+详情」拼，顺联航的地址国家名恒为「中国台湾」。 */
const ADDRESS_COUNTRY_PREFIX = /^(?:中国台湾|中國台灣)\s*/u

/**
 * 去掉完整地址开头的国家前缀「中国台湾」：这一页是内部对账，重复的国家名只占宽度；
 * 只剥离落在开头的一处，地址正文里的同名文字原样保留。
 */
function withoutAddressCountryPrefix(address: string | null | undefined): string | null {
  const value = address?.trim()
  if (!value) {
    return null
  }
  const stripped = value.replace(ADDRESS_COUNTRY_PREFIX, '')
  return stripped === '' ? null : stripped
}

/** 金额字符串是否为「零」：决定余额行要不要染红（0 视为已结清，染红会被读成异常）。 */
function isZeroAmount(value: string | null | undefined): boolean {
  return value === null || value === undefined || /^0*(?:\.0*)?$/u.test(value.trim())
}

/**
 * 销售与采购区块：装柜行匹配到的货件 → 采购订单 → 销售订单，与匹配合格判定同一条链路。
 *
 * 每个区块＝信息块（单号一行 + 状态徽章一行）＋关键字段行＋金额块（总额、三项明细、余额）。
 * 销售排在采购之前；客户姓名与电话合并成一行（只有其一就只显示存在的那个）；金额按各自币种
 * 标注并统一两位小数展示（销售侧源数据是四位小数）；枚举取值与字段名沿用采购/销售页面那套键，
 * 保证同一事实在两个页面上的措辞一致。来源缺失（历史或损坏数据）时走占位符，不猜也不留空。
 */
export function buildSlhReconciliationOrderSections(
  member: SlhReconciliationBatchMemberDto,
  translate: SlhReconciliationTranslate,
): readonly SlhReconciliationOrderSection[] {
  const { missing, text, amount, amountValue, person } = createFieldFormatters(translate)
  // 契约上两个来源都是可选且可空：先归一成 null，后面只判一种缺失形态。
  const purchase = member.purchaseOrder ?? null
  const sales = member.salesOrder ?? null
  const money = (currency: string, value: string | undefined) => (
    value === undefined ? missing : `${currency} ${amount(value)}`
  )
  const tag = (
    dimensionKey: string,
    statusGroup: 'purchaseOrderDrawer' | 'salesOrderDrawer',
    tones: Readonly<Record<string, QsStatusTagTone>>,
    value: string | undefined,
  ): SlhReconciliationStatusTag | null => (
    value === undefined
      ? null
      : {
          dimension: translate(dimensionKey),
          label: translate(`${statusGroup}.statuses.${value}`),
          tone: tones[value] ?? 'neutral',
        }
  )
  /** 金额块的一行：总额行与余额行带位置标记，余额为零时不下发标记（模板据此决定染不染红）。 */
  const amountField = (
    id: string,
    labelKey: string,
    currency: string,
    value: string | undefined,
    position?: 'balance' | 'total',
  ): SlhReconciliationLineField => {
    const amount = amountValue(value, currency)
    const field: SlhReconciliationLineField = {
      id,
      label: translate(labelKey),
      value: money(currency, value),
      amount,
    }
    // 标记只跟着真实金额走：缺失（本行不涉及）时既不下发 amount 也不下发 emphasis。
    const emphasis = amount === undefined || (position === 'balance' && isZeroAmount(value))
      ? undefined
      : position
    return emphasis === undefined ? field : { ...field, emphasis }
  }
  /**
   * 客户信息合并成一行：姓名与电话都用「 · 」连接，只有其一就只显示存在的那个，
   * 两个都缺才走占位符（避免出现孤立的点号）。
   */
  const merged = (
    id: string,
    labelKey: string,
    parts: readonly (string | null | undefined)[],
  ): SlhReconciliationLineField => {
    const values = parts.map(part => text(part)).filter(value => value !== missing)
    // 姓名 + 电话拼起来容易超长：单行截断，超长时悬停看完整值。
    return {
      id,
      label: translate(labelKey),
      value: values.length === 0 ? missing : values.join(' · '),
      truncate: true,
    }
  }
  /** 三个维度的状态徽章统一在这里装配：维度名用于无障碍朗读，色调由对应域的查表给出。 */
  const states = (
    orderStatusKey: string,
    statusGroup: 'purchaseOrderDrawer' | 'salesOrderDrawer',
    tones: {
      readonly fulfillment: Readonly<Record<string, QsStatusTagTone>>
      readonly order: Readonly<Record<string, QsStatusTagTone>>
      readonly payment: Readonly<Record<string, QsStatusTagTone>>
    },
    row: { readonly fulfillmentStatus: string, readonly orderStatus: string, readonly paymentStatus: string } | null,
  ): readonly SlhReconciliationStatusTag[] => [
    tag(orderStatusKey, statusGroup, tones.order, row?.orderStatus),
    tag('slhReconciliation.detail.fulfillmentStatus', statusGroup, tones.fulfillment, row?.fulfillmentStatus),
    tag('slhReconciliation.detail.paymentStatus', statusGroup, tones.payment, row?.paymentStatus),
  ].filter((item): item is SlhReconciliationStatusTag => item !== null)
  const salesCurrency = sales?.currencyCode ?? ''
  return [
    {
      id: 'sales',
      label: translate('slhReconciliation.detail.salesGroup'),
      salesOrderId: sales?.id ?? null,
      // 销售金额块是核对焦点之一（尾款要跟装柜/账单两侧对），恒定开流光边框。
      beam: true,
      orderNo: { id: 'salesOrderNo', label: translate('slhReconciliation.detail.salesOrderNo'), value: text(sales?.orderNo) },
      states: states('slhReconciliation.detail.salesOrderStatus', 'salesOrderDrawer', SALES_STATUS_TONES, sales),
      fields: [
        merged('customer', 'salesOrderDesc.sections.customer', [sales?.customerName, sales?.customerPhone]),
        { id: 'customerFullAddress', label: translate('salesOrderDesc.fields.fullAddress'), value: text(withoutAddressCountryPrefix(sales?.customerFullAddress)), truncate: true },
        // 出单人是人员信息：交给 QsPersonDisplay（头像位 + 名称截断），文案仍取销售域键。
        { id: 'issuer', label: translate('salesOrderDesc.fields.issuer'), ...person(sales?.issuerDisplayName, sales?.issuerAvatarUrl) },
      ],
      amountFields: [
        amountField('salesTotalAmount', 'slhReconciliation.detail.salesTotalAmount', salesCurrency, sales?.agreedTotalAmount, 'total'),
        amountField('depositDueAmount', 'slhReconciliation.detail.salesDeposit', salesCurrency, sales?.depositDueAmount),
        amountField('balanceDueAmount', 'slhReconciliation.detail.salesBalance', salesCurrency, sales?.balanceDueAmount),
        amountField('receivedAmount', 'slhReconciliation.detail.receivedAmount', salesCurrency, sales?.receivedAmount),
        // 在途表外收款只在实际存在时占一行：解释实际待收为什么偏高，不并入实际已收款。
        ...(sales !== null && sales.inFlightReceiptCount > 0
          ? [amountField('inFlightReceiptAmount', 'slhReconciliation.detail.inFlightReceiptAmount', salesCurrency, sales.inFlightReceiptAmount)]
          : []),
        amountField('outstandingAmount', 'slhReconciliation.detail.outstandingAmount', salesCurrency, sales?.outstandingAmount, 'balance'),
      ],
    },
    {
      id: 'purchase',
      label: translate('slhReconciliation.detail.purchaseGroup'),
      salesOrderId: null,
      orderNo: { id: 'purchaseOrderNo', label: translate('slhReconciliation.detail.purchaseOrderNo'), value: text(purchase?.orderNo) },
      states: states('slhReconciliation.detail.purchaseOrderStatus', 'purchaseOrderDrawer', PURCHASE_STATUS_TONES, purchase),
      fields: [
        { id: 'supplier', label: translate('slhReconciliation.detail.supplier'), value: text(purchase?.supplier.label), truncate: true },
        { id: 'shippingMark', label: translate('purchaseOrderDesc.fields.shippingMark'), value: text(purchase?.shippingMarkText), truncate: true },
        // 采购人＝采购订单的创建人，与销售侧出单人一样交给 QsPersonDisplay。
        { id: 'purchaseCreator', label: translate('slhReconciliation.detail.purchaseCreator'), ...person(purchase?.creatorDisplayName, purchase?.creatorAvatarUrl) },
      ],
      amountFields: [
        amountField('purchaseTotalAmount', 'slhReconciliation.detail.purchaseTotalAmount', 'CNY', purchase?.purchaseTotalAmount, 'total'),
        amountField('depositDueAmount', 'slhReconciliation.detail.purchaseDeposit', 'CNY', purchase?.depositDueAmount),
        // 采购侧也有「尾款」，与销售的尾款同名不同币种：加来源前缀消歧（对账要核的是销售尾款）。
        amountField('balanceDueAmount', 'slhReconciliation.detail.purchaseBalance', 'CNY', purchase?.balanceDueAmount),
        amountField('paidAmount', 'slhReconciliation.detail.purchasePaidAmount', 'CNY', purchase?.paidAmount),
        amountField('outstandingAmount', 'slhReconciliation.detail.purchaseOutstandingAmount', 'CNY', purchase?.outstandingAmount, 'balance'),
      ],
    },
  ]
}

export interface SlhReconciliationFocusValue {
  readonly id: string
  /** 来源标签：写明这是哪一侧的哪个字段（同名字段借此区分）。 */
  readonly sourceLabel: string
  /** 原始金额字符串；为空（本行不涉及）时模板走占位符分支，绝不出现 0.00 之外的替代值。 */
  readonly value: string | null
  readonly currency: string
  /** 身份色：三张卡各自的渐变基色，纯装饰、不承载任何判定语义。 */
  readonly accent: 'emerald' | 'amber' | 'blue'
  /** 身份图案：与来源同域的装饰性图标（购物车 / 船 / 纸币），仅作视觉标记。 */
  readonly motif: string
  readonly isEmpty: boolean
}

/**
 * 核对焦点：把三个跨域的金额并排放在一处供人工比对。
 *
 * 只做并列展示——不给一致/不一致结论、不给差异值、不做币种换算；
 * 币种跟随各自的来源（实际待收款是订单币种，两个代收恒为台币），标在来源标签里，
 * 空值（本行不涉及）与 0 必须在视觉上可区分，因此空值只下发占位符与说明文案。
 */
export function buildSlhReconciliationFocusValues(
  member: SlhReconciliationBatchMemberDto,
  translate: SlhReconciliationTranslate,
): readonly SlhReconciliationFocusValue[] {
  // 调货行的核对对象是当前销售单乙；甲只是来源/费用承担方，普通行两者相同。
  const sales = member.currentSalesOrder ?? member.salesOrder ?? null
  const item = member.matchedLoadingItem
  // 第一张卡与销售面板的「实际待收款」同口径：约定总额 − 未作废收款。
  const salesOutstanding = sales?.outstandingAmount ?? null
  const loadingCod = item.codAmountTwd ?? null
  const billCod = member.codAmountTwd ?? null
  const sourceLabel = (key: string, currency: string) => (
    currency === ''
      ? translate(key)
      : translate('slhReconciliation.detail.focusSourceWithCurrency', { source: translate(key), currency })
  )
  return [
    {
      id: 'salesOutstanding',
      sourceLabel: sourceLabel('slhReconciliation.detail.focusSalesOutstanding', sales?.currencyCode ?? ''),
      value: salesOutstanding,
      currency: sales?.currencyCode ?? '',
      accent: 'emerald',
      motif: 'i-lucide:shopping-cart',
      isEmpty: salesOutstanding === null,
    },
    {
      id: 'loadingCod',
      sourceLabel: sourceLabel('slhReconciliation.detail.focusLoadingCod', 'TWD'),
      value: loadingCod,
      currency: 'TWD',
      accent: 'amber',
      motif: 'i-lucide:ship',
      isEmpty: loadingCod === null,
    },
    {
      id: 'billCod',
      sourceLabel: sourceLabel('slhReconciliation.detail.focusBillCod', 'TWD'),
      value: billCod,
      currency: 'TWD',
      accent: 'blue',
      motif: 'i-lucide:banknote',
      isEmpty: billCod === null,
    },
  ]
}

/** 焦点提示只带数据：文案由模板翻译，金额仍交给 AmountDisplay 保持与卡片同格式。 */
export interface SlhReconciliationInFlightNotice {
  readonly amount: string
  readonly currency: string
  readonly count: number
  /** 实际待收款 − 在途表外收款：这些收款确认入账后还剩多少待收（负数表示在途已超过待收）。 */
  readonly differenceAmount: string
}

/**
 * 实际待收款卡内的在途表外收款提示：当前结算销售单（调货行为乙）存在三步在途收款时返回。
 *
 * 焦点三卡保持原口径（实际待收款/装柜代收/账单代收），这里只解释「实际待收款为什么偏高」；
 * 三步都计入，与完成批次的额度预检同一口径，但不改变任何卡片的取值。
 */
export function buildSlhReconciliationInFlightNotice(
  member: SlhReconciliationBatchMemberDto,
): SlhReconciliationInFlightNotice | null {
  const sales = member.currentSalesOrder ?? member.salesOrder ?? null
  if (sales === null || sales.inFlightReceiptCount <= 0) {
    return null
  }
  return {
    amount: sales.inFlightReceiptAmount,
    currency: sales.currencyCode,
    count: sales.inFlightReceiptCount,
    differenceAmount: new Decimal(sales.outstandingAmount)
      .minus(sales.inFlightReceiptAmount)
      .toFixed(2),
  }
}

/** 快捷询问里的空值占位符：与详情页 `slhBill.valueMissing` 同一写法。 */
const INQUIRY_MISSING_TEXT = '-'

/** 金额千分位：只处理定点小数字符串，不经过 Number，避免大额金额丢精度。 */
function groupInquiryThousands(value: string): string {
  const negative = value.startsWith('-')
  const unsigned = negative ? value.slice(1) : value
  const [integer, fraction] = unsigned.split('.')
  const grouped = (integer ?? '0').replace(/\B(?=(\d{3})+(?!\d))/gu, ',')
  return `${negative ? '-' : ''}${grouped}${fraction === undefined ? '' : `.${fraction}`}`
}

/** 快捷询问里的金额：币种码 + 两位小数 + 千分位；币种缺失时只给数字。 */
function formatInquiryAmount(value: string, currency: string): string {
  const amount = groupInquiryThousands(new Decimal(value).toFixed(2))
  return currency === '' ? amount : `${currency} ${amount}`
}

/** 文本单元格：空串与缺失同义，统一占位符。 */
function inquiryText(value: string | null | undefined): string {
  return value === null || value === undefined || value.trim() === ''
    ? INQUIRY_MISSING_TEXT
    : value
}

/** 金额单元格：空值（本行不涉及/来源缺失）统一占位符，不回显造出来的 0。 */
function inquiryAmount(value: string | null | undefined, currency: string): string {
  return value === null || value === undefined || value.trim() === ''
    ? INQUIRY_MISSING_TEXT
    : formatInquiryAmount(value, currency)
}

/**
 * 「快捷询问」复制文案：把当前行的销售、装柜、账单三侧金额与核对差异整理成可粘贴的纯文本。
 *
 * 差异口径与自动对账（slh-reconciliation-auto.logic.ts）一致：行级「装柜代收 vs 账单代收」，
 * 组级「本批次同一销售单未入账行的账单代收合计 vs 实际待收款 − 在途表外收款」。
 * 已入账行的 COD 已经回填进销售单收款、待收随之减少，组级合计必须排除 fundPostedAt 非空的行；
 * 调用方传页面的 members 时已经过滤，这里再兜底一次。文案只服务人工沟通，不作为核对依据。
 */
export function buildSlhReconciliationInquiryText(
  member: SlhReconciliationBatchMemberDto,
  members: readonly SlhReconciliationBatchMemberDto[],
): string {
  // 调货行取当前销售归属（乙），与核对焦点、结算弹窗同一口径。
  const sales = member.currentSalesOrder ?? member.salesOrder ?? null
  const currency = sales?.currencyCode ?? ''
  const orderId = sales?.id ?? null
  const billCod = member.codAmountTwd ?? null
  const loadingCod = member.matchedLoadingItem.codAmountTwd ?? null
  const findings: string[] = []

  if (billCod !== null && loadingCod !== null && !new Decimal(billCod).eq(loadingCod)) {
    const difference = new Decimal(billCod).minus(loadingCod)
    findings.push([
      `装柜代收货款 ${formatInquiryAmount(loadingCod, 'TWD')} ≠ 账单代收货款 ${formatInquiryAmount(billCod, 'TWD')}，`,
      `差额 ${formatInquiryAmount(difference.abs().toFixed(2), 'TWD')}（账单比装柜${difference.isNegative() ? '少' : '多'}）`,
    ].join(''))
  }
  else if (billCod === null && loadingCod !== null) {
    findings.push(`装柜代收货款 ${formatInquiryAmount(loadingCod, 'TWD')}，账单代收货款未填，无法比对`)
  }
  else if (billCod !== null && loadingCod === null) {
    findings.push(`装柜代收货款未填，账单代收货款 ${formatInquiryAmount(billCod, 'TWD')}，无法比对`)
  }

  // 组级比较只算同一当前销售单、尚未入账的成员行：已入账行已经从待收里扣过，不能再计入。
  const candidateRows = members.some(row => row.id === member.id) ? members : [...members, member]
  const orderMembers = orderId === null
    ? []
    : candidateRows.filter(row => (row.currentSalesOrder ?? row.salesOrder)?.id === orderId
      && (row.fundPostedAt ?? null) === null)
  if (sales === null) {
    findings.push('销售单来源缺失，无法比对账单代收合计与待收款')
  }
  else if (currency !== 'TWD') {
    findings.push(`销售单币种为 ${currency}，与台币账单代收不是同一币种，未做金额比对`)
  }
  else {
    const billCodTotal = orderMembers.reduce(
      (sum, row) => sum.plus(row.codAmountTwd ?? 0),
      new Decimal(0),
    )
    const expected = new Decimal(sales.outstandingAmount).minus(sales.inFlightReceiptAmount)
    if (!billCodTotal.eq(expected)) {
      const difference = billCodTotal.minus(expected)
      const missingCodCount = orderMembers.filter(row => row.codAmountTwd === null).length
      findings.push([
        `本批次该订单未入账 ${orderMembers.length} 行，账单代收合计 ${formatInquiryAmount(billCodTotal.toFixed(2), 'TWD')} ≠ `,
        `待收款 ${inquiryAmount(sales.outstandingAmount, currency)} − 审核中水单 ${inquiryAmount(sales.inFlightReceiptAmount, currency)} `,
        `= ${formatInquiryAmount(expected.toFixed(2), currency)}，差额 ${formatInquiryAmount(difference.abs().toFixed(2), 'TWD')}`,
        `（账单合计比待收款扣除审核中水单后${difference.isNegative() ? '少' : '多'}）`,
        missingCodCount === 0 ? '' : `；其中 ${missingCodCount} 行未填账单代收，按 0 计入`,
      ].join(''))
    }
  }

  const resultLines = findings.length === 0
    ? ['装柜代收货款、账单代收货款与待收款（扣除审核中水单）核对一致，未发现差异。']
    : findings.map((finding, index) => `${index + 1}. ${finding}`)

  return [
    '【对账异常询问】',
    `归属人：${inquiryText(sales?.issuerDisplayName)}`,
    `装柜唛头：${inquiryText(member.matchedLoadingItem.oceanShippingMarkText)}`,
    '',
    '【销售信息】',
    `销售单号：${inquiryText(sales?.orderNo)}`,
    `销售金额：${inquiryAmount(sales?.agreedTotalAmount, currency)}`,
    `其中约定定金：${inquiryAmount(sales?.depositDueAmount, currency)}，尾款：${inquiryAmount(sales?.balanceDueAmount, currency)}`,
    `审核中水单：${inquiryAmount(sales?.inFlightReceiptAmount, currency)}，实际已收款：${inquiryAmount(sales?.receivedAmount, currency)}，待收款：${inquiryAmount(sales?.outstandingAmount, currency)}`,
    '',
    '【代收款信息】',
    `装柜代收货款：${inquiryAmount(loadingCod, 'TWD')}`,
    `账单代收货款：${inquiryAmount(billCod, 'TWD')}`,
    '',
    '【核对结果】',
    ...resultLines,
  ].join('\n')
}

/** 销售金额修正的单行预览：当前值与建议目标值并排，`changed` 决定是否提交这一行。 */
export interface SlhSalesAmountPreviewLine {
  readonly lineId: string
  readonly lineNumber: number
  readonly productName: string
  readonly quantity: number
  readonly unitPriceAmount: string
  readonly lineTotalAmount: string
  readonly targetUnitPriceAmount: string
  readonly targetLineTotalAmount: string
  readonly changed: boolean
}

/** 销售金额修正的三分量与目标总额：公式与服务端一致，前端只做预览。 */
export interface SlhSalesAmountPreview {
  readonly salesOrderId: string
  readonly orderNo: string
  readonly orderVersion: number
  readonly depositDueAmount: string
  readonly balanceDueAmount: string
  readonly receivedAmount: string
  readonly inFlightReceiptAmount: string
  readonly billCodAmountTwd: string
  readonly currentTotalAmount: string
  readonly targetTotalAmount: string
  readonly differenceAmount: string
  readonly lines: readonly SlhSalesAmountPreviewLine[]
  /** 无法按现有行数量精确凑出目标总额时为 false，页面提示挂起。 */
  readonly splittable: boolean
}

/**
 * 在现有产品行上为差额找一个精确落点：
 * 优先用数量为 1 的行吸收；否则逐个尝试「单行 + 尾差」，要求目标行总额能被数量整除。
 * 返回 null 表示当前行结构凑不出目标总额（不改数量、不新增行）。
 */
function suggestSalesLinePrices(
  targetAmount: Decimal,
  lines: readonly { readonly lineId: string, readonly quantity: number, readonly lineTotalAmount: string }[],
): Map<string, string> | null {
  const base = lines.map(line => new Decimal(line.lineTotalAmount))
  const total = base.reduce((sum, value) => sum.plus(value), new Decimal(0))
  const difference = targetAmount.minus(total)
  if (difference.isZero()) {
    return new Map()
  }
  const single = lines.findIndex(line => line.quantity === 1)
  const candidates = single >= 0 ? [single] : lines.map((_, index) => index)
  for (const index of candidates) {
    const nextTotal = base[index]!.plus(difference)
    if (nextTotal.isNegative()) {
      continue
    }
    const quantity = lines[index]!.quantity
    // 行总额 = 单价(两位) × 数量：目标行总额乘以 100 后必须能被数量整除。
    const scaled = nextTotal.times(100)
    if (!scaled.isInteger() || !scaled.div(quantity).isInteger()) {
      continue
    }
    const unitPrice = nextTotal.div(quantity).toFixed(2)
    return new Map([[lines[index]!.lineId, unitPrice]])
  }
  return null
}

/**
 * 销售金额修正预览：R 取订单全部未作废收款，P 取三步在途，B 取本批次同订单全部成员行的
 * 账单代收合计（含挂起行）。目标总额 = R + P + B，与服务端公式同源。
 * 调货行取当前销售单（乙），与核对焦点一致。
 */
export function buildSlhSalesAmountPreview(
  member: SlhReconciliationBatchMemberDto,
  members: readonly SlhReconciliationBatchMemberDto[],
): SlhSalesAmountPreview | null {
  const sales = member.currentSalesOrder ?? member.salesOrder ?? null
  if (sales === null) {
    return null
  }
  const orderId = sales.id
  const billCod = members
    .filter(row => (row.currentSalesOrder ?? row.salesOrder)?.id === orderId)
    .reduce((sum, row) => sum.plus(new Decimal(row.codAmountTwd ?? 0)), new Decimal(0))
  const received = new Decimal(sales.receivedAmount)
  const inFlight = new Decimal(sales.inFlightReceiptAmount)
  const target = received.plus(inFlight).plus(billCod)
  const current = new Decimal(sales.agreedTotalAmount)
  const suggestions = suggestSalesLinePrices(
    target,
    sales.lines.map(line => ({ lineId: line.id, quantity: line.quantity, lineTotalAmount: line.lineTotalAmount })),
  )
  const lines = sales.lines.map((line) => {
    const suggested = suggestions?.get(line.id)
    const unitPrice = suggested ?? line.unitPriceAmount
    const lineTotal = new Decimal(unitPrice).times(line.quantity).toFixed(2)
    return {
      lineId: line.id,
      lineNumber: line.lineNumber,
      productName: line.productName,
      quantity: line.quantity,
      unitPriceAmount: line.unitPriceAmount,
      lineTotalAmount: line.lineTotalAmount,
      targetUnitPriceAmount: unitPrice,
      targetLineTotalAmount: lineTotal,
      changed: unitPrice !== line.unitPriceAmount,
    }
  })
  return {
    salesOrderId: orderId,
    orderNo: sales.orderNo,
    orderVersion: sales.version,
    depositDueAmount: sales.depositDueAmount,
    balanceDueAmount: sales.balanceDueAmount,
    receivedAmount: received.toFixed(2),
    inFlightReceiptAmount: inFlight.toFixed(2),
    billCodAmountTwd: billCod.toFixed(2),
    currentTotalAmount: current.toFixed(2),
    targetTotalAmount: target.toFixed(2),
    differenceAmount: target.minus(current).toFixed(2),
    lines,
    splittable: suggestions !== null,
  }
}

/** 手动拆分的一行：单价由用户输入，行总额与是否变化由系统实时计算。 */
export interface SlhSalesAmountDraftLine {
  readonly lineId: string
  readonly lineNumber: number
  readonly productName: string
  readonly quantity: number
  readonly currentUnitPriceAmount: string
  readonly currentLineTotalAmount: string
  readonly unitPriceAmount: string
  readonly lineTotalAmount: string
  readonly changed: boolean
  readonly valid: boolean
}

/** 手动拆分的实时结果：合计与目标对齐才允许提交，差额给用户继续调整。 */
export interface SlhSalesAmountDraft {
  readonly lines: readonly SlhSalesAmountDraftLine[]
  readonly targetAmount: string
  readonly totalAmount: string
  readonly differenceAmount: string
  readonly changedCount: number
  readonly valid: boolean
}

const UNIT_PRICE_PATTERN = /^(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u

/**
 * 手动拆分：目标总额由公式锁定，用户只决定每行单价，系统实时算行总额与合计。
 * 手动输入解决「单行吸收为负 / 需要跨行分摊」；数量大于 1 的行仍受
 * 「行总额 = 单价 × 数量」约束，凑不齐时只能继续调整或挂起。
 */
export function buildSlhSalesAmountDraft(
  targetAmount: string,
  lines: readonly {
    readonly lineId: string
    readonly lineNumber: number
    readonly productName: string
    readonly quantity: number
    readonly unitPriceAmount: string
    readonly lineTotalAmount: string
  }[],
  unitPrices: Readonly<Record<string, string>>,
): SlhSalesAmountDraft {
  const draftLines = lines.map((line) => {
    const raw = (unitPrices[line.lineId] ?? line.unitPriceAmount).trim()
    const valid = raw !== '' && UNIT_PRICE_PATTERN.test(raw)
    const price = valid ? new Decimal(raw) : new Decimal(0)
    const lineTotalAmount = price.times(line.quantity).toFixed(2)
    return {
      lineId: line.lineId,
      lineNumber: line.lineNumber,
      productName: line.productName,
      quantity: line.quantity,
      currentUnitPriceAmount: line.unitPriceAmount,
      currentLineTotalAmount: line.lineTotalAmount,
      unitPriceAmount: raw,
      lineTotalAmount,
      changed: valid && price.toFixed(2) !== new Decimal(line.unitPriceAmount).toFixed(2),
      valid,
    }
  })
  const total = draftLines.reduce((sum, line) => sum.plus(line.lineTotalAmount), new Decimal(0))
  const target = new Decimal(targetAmount)
  const difference = target.minus(total)
  return {
    lines: draftLines,
    targetAmount: target.toFixed(2),
    totalAmount: total.toFixed(2),
    differenceAmount: difference.toFixed(2),
    changedCount: draftLines.filter(line => line.changed).length,
    valid: draftLines.every(line => line.valid) && difference.isZero(),
  }
}

/** 完成批次的单订单预检：只读展示，不参与完成门禁与后端校验。 */
export interface SlhReconciliationCompletionOrderPreview {
  readonly salesOrderId: string
  readonly orderNo: string
  readonly currencyCode: string
  readonly totalAmount: string
  readonly receivedAmount: string
  readonly inFlightReceiptAmount: string
  /** 本批次该订单全部成员行的账单代收合计（修正公式里的 B）。 */
  readonly billCodAmount: string
  /** 本次完成实际会回填的已核对行账单代收合计。 */
  readonly backfillCodAmount: string
  /** 完成后预计待收 = 销售总额 − 实际已收 − 本次回填代收；负数表示超收。 */
  readonly expectedOutstandingAmount: string
  readonly overcollected: boolean
}

export interface SlhReconciliationCompletionPreview {
  readonly orders: readonly SlhReconciliationCompletionOrderPreview[]
  readonly orderCount: number
  /** 台币订单的预计待收合计；非台币订单只逐单展示，不参与合计。 */
  readonly expectedOutstandingTotalTwd: string
}

/**
 * 完成批次前的金额预检：按订单汇总「已收 + 在途 + 账单代收」与完成后预计待收。
 *
 * 只做展示：完成批次仍以服务端的超收、在途额度与全量核对门禁为准；少收差额会保留为订单待收，
 * 在途被驳回也会在完成后重新出现，因此这里不把等式当作阻断条件。
 */
export function buildSlhReconciliationCompletionPreview(
  members: readonly SlhReconciliationBatchMemberDto[],
): SlhReconciliationCompletionPreview {
  const groups = new Map<string, {
    order: NonNullable<SlhReconciliationBatchMemberDto['currentSalesOrder'] | SlhReconciliationBatchMemberDto['salesOrder']>
    billCod: Decimal
    backfillCod: Decimal
  }>()
  for (const member of members) {
    const order = member.currentSalesOrder ?? member.salesOrder ?? null
    if (order === null) {
      continue
    }
    const group = groups.get(order.id) ?? {
      order,
      billCod: new Decimal(0),
      backfillCod: new Decimal(0),
    }
    const cod = new Decimal(member.codAmountTwd ?? 0)
    group.billCod = group.billCod.plus(cod)
    if (member.reconciliationStatus === 'RECONCILED') {
      group.backfillCod = group.backfillCod.plus(cod)
    }
    groups.set(order.id, group)
  }
  const orders = [...groups.values()]
    .sort((left, right) => left.order.orderNo.localeCompare(right.order.orderNo))
    .map((group) => {
      const total = new Decimal(group.order.agreedTotalAmount)
      const received = new Decimal(group.order.receivedAmount)
      const expected = total.minus(received).minus(group.backfillCod)
      return {
        salesOrderId: group.order.id,
        orderNo: group.order.orderNo,
        currencyCode: group.order.currencyCode,
        totalAmount: total.toFixed(2),
        receivedAmount: received.toFixed(2),
        inFlightReceiptAmount: new Decimal(group.order.inFlightReceiptAmount).toFixed(2),
        billCodAmount: group.billCod.toFixed(2),
        backfillCodAmount: group.backfillCod.toFixed(2),
        expectedOutstandingAmount: expected.toFixed(2),
        overcollected: expected.isNegative(),
      }
    })
  const expectedOutstandingTotalTwd = orders
    .filter(order => order.currencyCode === 'TWD')
    .reduce((sum, order) => sum.plus(order.expectedOutstandingAmount), new Decimal(0))
    .toFixed(2)
  return {
    orders,
    orderCount: orders.length,
    expectedOutstandingTotalTwd,
  }
}
