import { containerImportZip, numberCell, textCell } from './container-import.fixture'

/**
 * 海快对账单 OOXML 样本：结构照抄顺联航/优集海快真实账单——
 * 表头在第 13 行、柜号列固定「海快」、明细按入仓单号+唛头、合计应付已扣代收净额。
 */
const HEADERS: ReadonlyArray<readonly [string, string]> = [
  ['B', '装柜日期'], ['C', '柜号'], ['D', '发货人'], ['E', '入倉單號'], ['F', '嘜頭'],
  ['G', '货物品名'], ['H', '箱数'], ['I', ''], ['J', '出货重量'], ['K', ''],
  ['L', '装箱尺寸cm'], ['M', ''], ['N', ''], ['O', '类别'], ['P', '单价RMB'], ['Q', '材数'],
  ['R', '运费\nRMB'], ['S', '税金\n（台币）'], ['T', '超材费\n（台币）'], ['U', '代收货款\nNTD'],
  ['V', '代收手续费\n（台币）'], ['W', '派送费\n（人民币）'], ['X', '合计应付金额RMB'], ['Y', '收货人信息'],
]

const NUMBER_COLUMNS = new Set(['B', 'H', 'J', 'L', 'M', 'N', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X'])

interface SeaExpressBillRow {
  readonly B: string
  readonly E: string
  readonly F: string
  readonly G: string
  readonly H: string
  readonly J: string
  readonly P: string
  readonly R: string
  readonly S?: string
  readonly T?: string
  readonly U?: string
  readonly V?: string
  readonly W?: string
  readonly X: string
  readonly Y: string
  /** 覆盖合计应付单元格公式，用于构造缺汇率样本。 */
  readonly formula?: string | null
}

const ROWS: readonly SeaExpressBillRow[] = [
  {
    B: '46304', E: 'WSLH00679', F: '7220907094', G: '充电器 遥控器', H: '1', J: '1', P: '7.5',
    R: '7.5', S: '120', W: '15', X: '47.5', Y: '雲林縣東勢鄉新吉路68之25號935809529羅勝利',
  },
  {
    B: '46316', E: 'WSLH00681', F: '7220932994', G: '破碎机筛网', H: '1', J: '35', P: '7.5',
    R: '262.5', U: '12000', V: '84', X: '-2220', Y: '台中市大肚區太平路11之39號0931560127蘇楨強',
  },
  {
    B: '46322', E: 'WSLH00684', F: '7220945771', G: '撕碎机配件', H: '1', J: '2', P: '7.5',
    R: '15', W: '15', X: '30', Y: '台中市烏日區環河路一段862巷110弄22號0982486838施良杰',
  },
]

function rowCells(row: number, values: SeaExpressBillRow): string {
  const entries: Record<string, string> = {
    B: values.B, C: '海快', D: '千树贸易', E: values.E, F: values.F, G: values.G,
    H: values.H, I: 'CTN', J: values.J, K: 'KGS', O: '海快', P: values.P,
    ...(values.S === undefined ? {} : { S: values.S }),
    ...(values.T === undefined ? {} : { T: values.T }),
    ...(values.U === undefined ? {} : { U: values.U }),
    ...(values.V === undefined ? {} : { V: values.V }),
    ...(values.W === undefined ? {} : { W: values.W }),
    R: values.R, X: values.X, Y: values.Y,
  }
  const cells = Object.entries(entries).map(([column, value]) => NUMBER_COLUMNS.has(column)
    ? numberCell(`${column}${row}`, value)
    : textCell(`${column}${row}`, value))
  const xCell = numberCell(`X${row}`, values.X, values.formula === undefined
    ? `+R${row}+(S${row}+T${row}-U${row}+V${row})/4.8+W${row}`
    : values.formula ?? undefined)
  return `<row r="${row}">${cells.filter(cell => !cell.startsWith(`<c r="X${row}"`)).join('')}${xCell}</row>`
}

export function createSeaExpressBillFixture(options: { rows?: readonly SeaExpressBillRow[], total?: string } = {}): Buffer {
  const rows = options.rows ?? ROWS
  const head = [
    '<row r="1">' + textCell('B1', '深圳市顺联航供应链有限公司（台湾专线海运）') + '</row>',
    '<row r="2">' + textCell('B2', '对 账 单') + '</row>',
    '<row r="8">' + textCell('B8', '请将款项汇至我司如下账号：') + '</row>',
    '<row r="13">' + HEADERS.map(([column, value]) => value === '' ? '' : textCell(`${column}13`, value)).join('') + '</row>',
  ].join('')
  const body = rows.map((values, index) => rowCells(14 + index, values)).join('')
  const totalRow = `<row r="${14 + rows.length}">${textCell(`B${14 + rows.length}`, '此柜合计应付我司金额：')}${numberCell(`X${14 + rows.length}`, options.total ?? '-2142.5')}</row>`
  return containerImportZip({
    '[Content_Types].xml': '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/></Types>',
    '_rels/.rels': '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>',
    'xl/workbook.xml': '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="账单" sheetId="1" r:id="rId1"/></sheets></workbook>',
    'xl/_rels/workbook.xml.rels': '<Relationships><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>',
    'xl/worksheets/sheet1.xml': `<worksheet><sheetData>${head}${body}${totalRow}</sheetData><mergeCells><mergeCell ref="B1:Y1"/><mergeCell ref="B2:Y2"/><mergeCell ref="H13:I13"/><mergeCell ref="J13:K13"/><mergeCell ref="L13:N13"/></mergeCells></worksheet>`,
  })
}
