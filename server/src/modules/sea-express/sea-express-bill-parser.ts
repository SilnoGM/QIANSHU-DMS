import { Prisma } from '../../generated/prisma/client'
import type { WorkbookCell, WorkbookSheet } from '../container-batches/import-parser.types'
import { readContainerWorkbook } from '../container-batches/import-parser.workbook'
import { parseSlhBillRecipient } from '../slh-bills/slh-bill-recipient-parser'

const Decimal = Prisma.Decimal
const DECIMAL_PATTERN = /^-?(?:0|[1-9]\d{0,27})(?:\.\d{1,6})?$/u
const EXCEL_EPOCH_MS = Date.UTC(1899, 11, 30)
const MAXIMUM_LINES = 2000

export interface SeaExpressBillLine {
  readonly sourceRowNumber: number
  readonly loadingDate: string
  readonly transportMode: string
  readonly warehouseReceiptReference: string
  readonly carrierMarkText: string
  readonly goodsName: string
  readonly packageCount: number | null
  readonly grossWeightKg: string | null
  readonly dimensionsRaw: string | null
  readonly unitPriceAmount: string | null
  readonly volumeCai: string | null
  readonly freightAmountCny: string | null
  readonly taxAmountTwd: string | null
  readonly oversizeAmountTwd: string | null
  readonly codAmountTwd: string | null
  readonly codHandlingAmountTwd: string | null
  readonly deliveryFeeCny: string | null
  readonly payableNetAmountCny: string | null
  readonly recipientInfoRaw: string | null
  readonly recipientName: string | null
  readonly recipientPhone: string | null
  readonly billEmbeddedRate: string
}

export interface SeaExpressBillRejectedLine {
  readonly sourceRowNumber: number
  readonly reason: string
}

export interface SeaExpressBillParseResult {
  readonly lines: readonly SeaExpressBillLine[]
  readonly rejected: readonly SeaExpressBillRejectedLine[]
}

type Field =
  | 'loadingDate' | 'transportMode' | 'warehouseReceiptReference' | 'carrierMarkText'
  | 'goodsName' | 'packageCount' | 'grossWeightKg' | 'dimensionsRaw' | 'unitPriceAmount'
  | 'volumeCai' | 'freightAmountCny' | 'taxAmountTwd' | 'oversizeAmountTwd' | 'codAmountTwd'
  | 'codHandlingAmountTwd' | 'deliveryFeeCny' | 'payableNetAmountCny' | 'recipientInfoRaw'

type Columns = Partial<Record<Field, number>>

const HEADERS: Record<Field, readonly string[]> = {
  loadingDate: ['装柜日期', '裝櫃日期'],
  transportMode: ['柜号', '櫃號'],
  warehouseReceiptReference: ['入倉單號', '入仓单号', '入仓参考'],
  carrierMarkText: ['嘜頭', '唛头', '嘜头'],
  goodsName: ['货物品名', '貨物品名', '品名'],
  packageCount: ['箱数', '箱數'],
  grossWeightKg: ['出货重量', '出貨重量'],
  dimensionsRaw: ['装箱尺寸cm', '裝箱尺寸cm', '装箱尺寸', '裝箱尺寸'],
  unitPriceAmount: ['单价rmb', '單價rmb', '单价', '單價'],
  volumeCai: ['材数', '材數'],
  freightAmountCny: ['运费rmb', '運費rmb', '运费', '運費'],
  taxAmountTwd: ['税金台币', '稅金台幣', '税金', '稅金'],
  oversizeAmountTwd: ['超材费台币', '超材費台幣', '超材费', '超材費'],
  codAmountTwd: ['代收货款ntd', '代收貨款ntd', '代收货款', '代收貨款'],
  codHandlingAmountTwd: ['代收手续费台币', '代收手續費台幣', '代收手续费', '代收手續費'],
  deliveryFeeCny: ['派送费人民币', '派送費人民幣', '派送费', '派送費'],
  payableNetAmountCny: ['合计应付金额rmb', '合計應付金額rmb', '合计应付金额', '合計應付金額'],
  recipientInfoRaw: ['收货人信息', '收貨人信息'],
}

/** 表头归一：NFKC 后去掉空白、括号、冒号与斜杠，兼容繁简与全角写法。 */
function headerText(value: string): string {
  return value.normalize('NFKC').replace(/[\s.（）()：:/／]/gu, '').toLowerCase()
}

function cellText(cell: WorkbookCell | undefined): string | null {
  const value = cell?.value?.replace(/[\r\n\t]+/gu, ' ').trim() ?? ''
  return value === '' ? null : value
}

function toIsoDate(value: string | null): string | null {
  if (value === null) {
    return null
  }
  const dashed = value.match(/^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})$/u)
  if (dashed !== null) {
    return `${dashed[1]}-${dashed[2].padStart(2, '0')}-${dashed[3].padStart(2, '0')}`
  }
  const serial = Number(value)
  if (!Number.isFinite(serial) || serial < 1) {
    return null
  }
  return new Date(EXCEL_EPOCH_MS + Math.round(serial) * 86_400_000).toISOString().slice(0, 10)
}

/** 金额/重量/材数：去掉千分位、货币符号与空白后按十进制解析；空值返回 null。 */
function toDecimalText(value: string | null, scale: number): string | null {
  if (value === null) {
    return null
  }
  const normalized = value.replace(/[,\s¥￥NT$RD]/gu, '')
  if (normalized === '' || normalized === '-') {
    return null
  }
  if (!DECIMAL_PATTERN.test(normalized)) {
    throw new Error(`${value} 不是有效数值`)
  }
  return new Decimal(normalized).toDecimalPlaces(scale, Decimal.ROUND_HALF_UP).toFixed(scale)
}

function toInteger(value: string | null): number | null {
  if (value === null) {
    return null
  }
  const normalized = value.replace(/[,\s]/gu, '')
  if (!/^\d+$/u.test(normalized)) {
    throw new Error(`${value} 不是有效整数`)
  }
  const parsed = Number(normalized)
  if (!Number.isSafeInteger(parsed)) {
    throw new Error(`${value} 超出范围`)
  }
  return parsed
}

/** 从「合计应付金额」单元格公式里取唯一除数作为账单内嵌汇率。 */
function embeddedRate(formula: string | null): string | null {
  if (formula === null) {
    return null
  }
  const divisors = [...new Set([...formula.matchAll(/\/(\d+(?:\.\d+)?)/gu)].map(match => match[1]))]
  if (divisors.length !== 1) {
    return null
  }
  const parsed = Number(divisors[0])
  if (!Number.isFinite(parsed) || parsed <= 0) {
    return null
  }
  return new Decimal(divisors[0]).toDecimalPlaces(4, Decimal.ROUND_HALF_UP).toFixed(4)
}

function findHeader(sheet: WorkbookSheet): { columns: Columns, rowNumber: number } | null {
  for (const [rowNumber, row] of [...sheet.rows.entries()].sort((left, right) => left[0] - right[0])) {
    const columns: Columns = {}
    for (const [column, cell] of row) {
      // 合并表头（如 H13:I13「箱数」）的从属单元格会复制主值，必须跳过，否则单位列会覆盖箱数列。
      if (cell.mergedFrom) {
        continue
      }
      const value = cellText(cell)
      if (value === null) {
        continue
      }
      const label = headerText(value)
      for (const [field, aliases] of Object.entries(HEADERS) as Array<[Field, readonly string[]]>) {
        if (aliases.some(alias => headerText(alias) === label)) {
          columns[field] = column
        }
      }
    }
    if (columns.loadingDate === undefined || columns.transportMode === undefined
      || columns.goodsName === undefined || columns.payableNetAmountCny === undefined) {
      continue
    }
    return { columns, rowNumber }
  }
  return null
}

const FOOTER_PATTERN = /^(?:小计|小計|合计|合計|总计|總計|total|此柜合计|此櫃合計)/iu

/** 复算净额：运费 + (税金 + 超材费 − 代收货款 + 代收手续费)/汇率 + 派送费。 */
export function expectedSeaExpressNet(line: {
  freightAmountCny: string | null
  taxAmountTwd: string | null
  oversizeAmountTwd: string | null
  codAmountTwd: string | null
  codHandlingAmountTwd: string | null
  deliveryFeeCny: string | null
  rate: string
}): string {
  const rate = new Decimal(line.rate)
  const sum = (value: string | null) => new Decimal(value ?? 0)
  return sum(line.freightAmountCny)
    .plus(sum(line.taxAmountTwd).plus(sum(line.oversizeAmountTwd)).minus(sum(line.codAmountTwd)).plus(sum(line.codHandlingAmountTwd)).div(rate))
    .plus(sum(line.deliveryFeeCny))
    .toDecimalPlaces(6, Decimal.ROUND_HALF_UP)
    .toFixed(6)
}

function parseLine(sheet: WorkbookSheet, rowNumber: number, row: Map<number, WorkbookCell>, columns: Columns): SeaExpressBillLine | string {
  const cell = (field: Field) => {
    const column = columns[field]
    return column === undefined ? undefined : row.get(column)
  }
  const text = (field: Field) => cellText(cell(field))

  try {
    const loadingDate = toIsoDate(text('loadingDate'))
    const receipt = text('warehouseReceiptReference')
    const mark = text('carrierMarkText')
    const goodsName = text('goodsName')
    if (loadingDate === null) return '装柜日期无效'
    if (receipt === null) return '缺少入仓单号'
    if (mark === null) return '缺少发货唛头'
    if (goodsName === null) return '缺少货物品名'

    const rate = embeddedRate(cell('payableNetAmountCny')?.formula ?? null)
    if (rate === null) return '合计应付金额缺少内嵌汇率'

    const payableRaw = text('payableNetAmountCny')
    if (payableRaw === null) return '缺少合计应付金额'

    const line = {
      sourceRowNumber: rowNumber,
      loadingDate,
      transportMode: text('transportMode') ?? '海快',
      warehouseReceiptReference: receipt,
      carrierMarkText: mark,
      goodsName,
      packageCount: toInteger(text('packageCount')),
      grossWeightKg: toDecimalText(text('grossWeightKg'), 2),
      dimensionsRaw: text('dimensionsRaw'),
      unitPriceAmount: toDecimalText(text('unitPriceAmount'), 2),
      volumeCai: toDecimalText(text('volumeCai'), 2),
      freightAmountCny: toDecimalText(text('freightAmountCny'), 2),
      taxAmountTwd: toDecimalText(text('taxAmountTwd'), 2),
      oversizeAmountTwd: toDecimalText(text('oversizeAmountTwd'), 2),
      codAmountTwd: toDecimalText(text('codAmountTwd'), 2),
      codHandlingAmountTwd: toDecimalText(text('codHandlingAmountTwd'), 2),
      deliveryFeeCny: toDecimalText(text('deliveryFeeCny'), 2),
      payableNetAmountCny: toDecimalText(payableRaw, 2),
      recipientInfoRaw: text('recipientInfoRaw'),
      billEmbeddedRate: rate,
    } satisfies Omit<SeaExpressBillLine, 'recipientName' | 'recipientPhone'>

    if (line.payableNetAmountCny === null) return '合计应付金额无效'
    const expected = expectedSeaExpressNet({ ...line, rate })
    const difference = new Decimal(expected).minus(new Decimal(payableRaw.replace(/[,\s¥￥NT$RD]/gu, ''))).abs()
    if (difference.greaterThan(0.01)) {
      return `合计应付复算 ${expected} 与账单 ${payableRaw} 不一致`
    }

    const recipient = parseSlhBillRecipient(line.recipientInfoRaw)
    return {
      ...line,
      recipientName: recipient.recipientName,
      recipientPhone: recipient.recipientPhones?.split('/')[0]?.trim() ?? null,
    }
  }
  catch (error) {
    return error instanceof Error ? error.message : '账单行解析失败'
  }
}

/** 解析顺联航/优集海快账单：两张表同构，列映射完全一致。 */
export async function parseSeaExpressBill(buffer: Buffer): Promise<SeaExpressBillParseResult> {
  const sheets = await readContainerWorkbook(buffer)
  const lines: SeaExpressBillLine[] = []
  const rejected: SeaExpressBillRejectedLine[] = []
  for (const sheet of sheets) {
    const header = findHeader(sheet)
    if (header === null) {
      continue
    }
    for (const [rowNumber, row] of [...sheet.rows.entries()].sort((left, right) => left[0] - right[0])) {
      if (rowNumber <= header.rowNumber) {
        continue
      }
      const firstText = [...row.values()].map(cell => cellText(cell)).find(value => value !== null) ?? null
      if (firstText !== null && FOOTER_PATTERN.test(firstText)) {
        continue
      }
      // 空行：所有列都没有值。
      if ([...row.values()].every(cell => cellText(cell) === null)) {
        continue
      }
      const parsed = parseLine(sheet, rowNumber, row, header.columns)
      if (typeof parsed === 'string') {
        rejected.push({ sourceRowNumber: rowNumber, reason: parsed })
        continue
      }
      lines.push(parsed)
      if (lines.length > MAXIMUM_LINES) {
        rejected.push({ sourceRowNumber: rowNumber, reason: `明细行超过 ${MAXIMUM_LINES} 行上限` })
        return { lines, rejected }
      }
    }
  }
  if (lines.length === 0 && rejected.length === 0) {
    throw new Error('未找到海快账单明细，请确认表头包含装柜日期、柜号与合计应付金额')
  }
  return { lines, rejected }
}
