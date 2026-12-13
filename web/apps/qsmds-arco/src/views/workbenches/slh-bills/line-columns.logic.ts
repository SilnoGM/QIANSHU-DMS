import type { SlhBillLineDto } from '@/api/generated/types.gen'
import type { QsGenericTableColumn } from '@/components/business/QsGenericTable/logic'
import {
  formatSlhBillAmount,
  formatSlhBillDimensions,
  formatSlhBillVolume,
  formatSlhBillWeight,
  groupSlhBillCharges,
  resolveSlhBillVolumeDifference,
} from './display.logic'

/** 列定义只依赖这个最小翻译签名，用例可以直接断言列取值。 */
export type SlhBillColumnTranslate = (key: string, params?: Record<string, unknown>) => string

/**
 * 账单明细列在导入预览与详情页共用：两处字段完全一致，预览页只在末尾追加自己的问题列。
 * 泛型参数让预览页能用 SlhBillPreviewLineDto 保持 own 类型，避免把 preview 专属字段丢掉。
 */
export function buildSlhBillLineColumns<TData extends SlhBillLineDto = SlhBillLineDto>(
  translate: SlhBillColumnTranslate,
): QsGenericTableColumn<TData>[] {
  const missing = translate('slhBill.valueMissing')
  const cai = translate('slhBill.unit.cai')
  const text = (value: string | null | undefined) => value === undefined || value === null || value === '' ? missing : value
  const volume = (value: string | null | undefined) => {
    const formatted = formatSlhBillVolume(value)
    return formatted === null ? missing : `${formatted} ${cai}`
  }
  const amount = (value: string | null | undefined) => formatSlhBillAmount(value) ?? missing
  // 费用明细的纯文本形态同时承担移动端与复制的兜底展示，桌面端由费用明细组件渲染。
  const chargesText = (line: SlhBillLineDto) => groupSlhBillCharges(line.charges)
    .map(group => `${group.currencyCode} ${group.items.map(item => `${translate(`slhBill.chargeType.${item.chargeType}`)} ${amount(item.amount)}`).join(' ')}`)
    .join('；')
  return [
    // 序号由表格内置行号列渲染（表头 #、内容 #1 #2…、跨页连续、左固定）；
    // 这里的行号是原表里的行号，两者含义不同。
    {
      id: 'lineNumber',
      title: translate('slhBill.line.lineNumber'),
      // 行号是原表里的行号（表头行之后的第一条明细通常是第 14 行），不是列表顺序。
      accessorFn: line => translate('slhBill.line.lineNumberValue', { line: line.sourceRowNumber }),
      width: 110,
      minWidth: 110,
      maxWidth: 110,
      fixed: 'left',
      align: 'left',
      cellClass: 'qs-type-data tabular-nums',
    },
    { id: 'loadingDate', title: translate('slhBill.line.loadingDate'), accessorKey: 'loadingDate', width: 130, minWidth: 130, maxWidth: 130, cellClass: 'qs-type-data whitespace-nowrap' },
    {
      id: 'kind',
      title: translate('slhBill.line.kind'),
      accessorFn: line => line.kind === 'CREDIT' ? translate('slhBill.finding.CREDIT_LINE') : '',
      width: 96,
      minWidth: 96,
      maxWidth: 96,
      align: 'left',
      cellClass: 'qs-type-meta text-destructive',
    },
    {
      id: 'correction',
      title: translate('slhBill.line.correction'),
      // 红字行指向原行，原行反向指向红字行；两侧都给出账单号与行号，便于跨账单核对。
      accessorFn: (line) => {
        const link = line.correctionOf ?? line.correctedBy ?? null
        if (link === null) {
          return ''
        }
        return `${line.correctionOf === null || line.correctionOf === undefined ? '←' : '→'} ${link.billNo} #${link.lineNumber}`
      },
      width: 240,
      minWidth: 240,
      maxWidth: 240,
      align: 'left',
      cellClass: 'qs-type-data whitespace-nowrap',
    },
    { id: 'containerBatchName', title: translate('slhBill.line.containerBatchName'), accessorFn: line => text(line.containerBatchNameText), width: 145, minWidth: 145, maxWidth: 145, align: 'right', cellClass: 'qs-type-data' },
    {
      id: 'warehouseReceiptReference',
      title: translate('slhBill.line.warehouseReceiptReference'),
      accessorFn: line => text(line.warehouseReceiptReference),
      // 入仓单号常常是多段单号拼起来的：列宽给足，超长内容由页面插槽用浮层展示。
      width: 300,
      minWidth: 300,
      maxWidth: 300,
    },
    { id: 'shippingMark', title: translate('slhBill.line.shippingMark'), accessorFn: line => text(line.shippingMarkText), width: 200, minWidth: 200, maxWidth: 200 },
    { id: 'goodsName', title: translate('slhBill.line.goodsName'), accessorFn: line => text(line.goodsName), width: 180, minWidth: 180, maxWidth: 180 },
    { id: 'packageCount', title: translate('slhBill.line.packageCount'), accessorFn: line => `${line.packageCount} ${line.packageUnit ?? ''}`.trim(), width: 110, minWidth: 110, maxWidth: 110, align: 'right', cellClass: 'qs-type-data' },
    { id: 'weight', title: translate('slhBill.line.weight'), accessorFn: line => formatSlhBillWeight(line) ?? missing, width: 130, minWidth: 130, maxWidth: 130, align: 'right', cellClass: 'qs-type-data tabular-nums' },
    {
      id: 'dimensions',
      title: translate('slhBill.line.dimensions'),
      accessorFn: (line) => {
        const dimensions = formatSlhBillDimensions(line)
        return dimensions === null ? missing : `${dimensions} ${translate('slhBill.unit.cm')}`
      },
      width: 200,
      minWidth: 200,
      maxWidth: 200,
      align: 'right',
      cellClass: 'qs-type-data whitespace-nowrap tabular-nums',
    },
    { id: 'volumeCai', title: translate('slhBill.line.volumeCai'), accessorFn: line => volume(line.volumeCai), width: 150, minWidth: 150, maxWidth: 150, align: 'right', cellClass: 'qs-type-data tabular-nums' },
    { id: 'reportedVolumeCai', title: translate('slhBill.line.reportedVolumeCai'), accessorFn: line => volume(line.reportedVolumeCai), width: 150, minWidth: 150, maxWidth: 150, align: 'right', cellClass: 'qs-type-data tabular-nums' },
    {
      id: 'volumeDifferenceCai',
      title: translate('slhBill.line.volumeDifferenceCai'),
      // 差异 = 系统计算材积 − 账单自报材积；正数标红（账单写少了），负数标绿。
      // 着色与占位符由页面插槽负责，本文件保持无组件依赖以便被测。
      accessorFn: (line) => {
        const difference = resolveSlhBillVolumeDifference(line)
        return difference === null || difference.tone === 'even' ? '' : `${difference.text} ${cai}`
      },
      width: 150,
      minWidth: 150,
      maxWidth: 150,
      align: 'right',
    },
    // 类别只有一个数字，列宽按一个数字加留白收窄。
    { id: 'categoryCode', title: translate('slhBill.line.categoryCode'), accessorFn: line => text(line.categoryCode), width: 72, minWidth: 72, maxWidth: 72, align: 'center' },
    { id: 'unitPriceAmount', title: translate('slhBill.line.unitPriceAmount'), accessorFn: line => amount(line.unitPriceAmount), width: 130, minWidth: 130, maxWidth: 130, align: 'right', cellClass: 'qs-type-data tabular-nums' },
    {
      id: 'pricingBasis',
      title: translate('slhBill.line.pricingBasis'),
      accessorFn: line => line.pricingBasis ? translate(`slhBill.pricingBasis.${line.pricingBasis}`) : missing,
      // 计价方式只有两个取值，收窄到约五个中文字宽，颜色标签由页面插槽渲染。
      width: 96,
      minWidth: 96,
      maxWidth: 96,
      align: 'center',
    },
    { id: 'freightAmountCny', title: translate('slhBill.line.freightAmountCny'), accessorFn: line => amount(line.freightAmountCny), width: 140, minWidth: 140, maxWidth: 140, align: 'right', cellClass: 'qs-type-data tabular-nums' },
    { id: 'codHandlingAmountCny', title: translate('slhBill.line.codHandlingAmountCny'), accessorFn: line => amount(line.codHandlingAmountCny), width: 150, minWidth: 150, maxWidth: 150, align: 'right', cellClass: 'qs-type-data tabular-nums' },
    { id: 'surchargeAmountCny', title: translate('slhBill.line.surchargeAmountCny'), accessorFn: line => amount(line.surchargeAmountCny), width: 140, minWidth: 140, maxWidth: 140, align: 'right', cellClass: 'qs-type-data tabular-nums' },
    { id: 'payableAmountCny', title: translate('slhBill.line.payableAmountCny'), accessorFn: line => amount(line.payableAmountCny), width: 175, minWidth: 175, maxWidth: 175, align: 'right', cellClass: 'qs-type-data-emphasis tabular-nums' },
    { id: 'codAmountTwd', title: translate('slhBill.line.codAmountTwd'), accessorFn: line => amount(line.codAmountTwd), width: 160, minWidth: 160, maxWidth: 160, align: 'right', cellClass: 'qs-type-data tabular-nums' },
    { id: 'ntdSurchargeAmountTwd', title: translate('slhBill.line.ntdSurchargeAmountTwd'), accessorFn: line => amount(line.ntdSurchargeAmountTwd), width: 140, minWidth: 140, maxWidth: 140, align: 'right', cellClass: 'qs-type-data tabular-nums' },
    // 费用明细按币种逐行列出，实测最宽的一组（`TWD二次派送 1700.00`）只占 157px，
    // 320px 会空出小半列；收到 240px 仍能容纳现有数据，同时给更长的费别名留余量。
    { id: 'charges', title: translate('slhBill.line.charges'), accessorFn: line => chargesText(line), width: 240, minWidth: 200 },
    // 桌面端由收货人组件渲染成两行（姓名 + 电话 / 地址）；这里给移动端卡片与复制等纯文本场景
    // 提供同一份信息，三项都缺时与其它列一致显示缺值占位符。
    {
      id: 'recipientInfo',
      title: translate('slhBill.line.recipientInfo'),
      accessorFn: (line) => {
        const parts = [line.recipientName, line.recipientPhones, line.recipientAddress]
          .map(value => text(value))
          .filter(value => value !== missing)
        return parts.length === 0 ? missing : parts.join(' ')
      },
      // 列宽取 380：实测最长地址自然宽度 416px、多数在 200px 以内，380 让绝大多数地址完整可见，
      // 只有超出者截断并由浮层给出全文（地址本身在组件里单行截断）。
      width: 380,
      minWidth: 320,
    },
    { id: 'remark', title: translate('slhBill.line.remark'), accessorFn: line => text(line.remark), width: 220, minWidth: 220, maxWidth: 220 },
  ]
}
