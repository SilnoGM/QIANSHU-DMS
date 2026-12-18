/**
 * 开票审核通知的多行变量拼装。
 *
 * 通知模板渲染器只做 `{{变量}}` 纯替换，没有循环与条件，因此明细块必须在服务端
 * 拼成字符串。口径与既有开票文案一致：只有一行时不加小标题，多行时每块前置
 * `[明细行N]` 并以空行分隔；金额保持原始整数台币字符串，不做千分位格式化。
 */
export interface InvoiceRequestNotificationLine {
  readonly productName: string
  readonly quantity: number
  readonly unitPrice: string
  readonly amount: string
}

export interface InvoiceRequestNotificationInput {
  readonly id: string
  readonly invoiceNo: string
  readonly buyerName: string
  readonly buyerTaxId: string
  readonly lines: readonly InvoiceRequestNotificationLine[]
  readonly salesAmount: string
  readonly taxAmount: string
  readonly totalAmount: string
  readonly invoiceRemark: string | null
  readonly recipientName: string
  readonly recipientPhone: string
  readonly recipientAddress: string
}

/** 财务审核页直达链接；路径必须与财务工作台 `approval/:id` 隐藏路由保持一致。 */
export function buildInvoiceRequestReviewUrl(appOrigin: string, requestId: string): string {
  return `${appOrigin}/#/qs-finance/invoices/approval/${encodeURIComponent(requestId)}`
}

/** 把开票明细行拼成通知变量块；只有一行时去掉小标题，多行按序号分块。 */
export function buildInvoiceLinesBlock(lines: readonly InvoiceRequestNotificationLine[]): string {
  const showHeaders = lines.length > 1
  return lines.map((line, index) => [
    ...(showHeaders ? [`[明细行${String(index + 1)}]`] : []),
    `品名：${line.productName}`,
    `数量：${String(line.quantity)}`,
    `单价：${line.unitPrice}`,
    `金额：${line.amount}`,
  ].join('\n')).join('\n\n')
}

/** 提交与重新提交共用的通知变量集合，字段名必须与事件变量白名单一致。 */
export function buildInvoiceRequestReviewVariables(
  appOrigin: string,
  input: InvoiceRequestNotificationInput,
): Record<string, string> {
  return {
    invoiceNo: input.invoiceNo,
    invoiceRequestId: input.id,
    buyerName: input.buyerName,
    buyerTaxId: input.buyerTaxId,
    invoiceLines: buildInvoiceLinesBlock(input.lines),
    salesAmount: input.salesAmount,
    taxAmount: input.taxAmount,
    totalAmount: input.totalAmount,
    invoiceRemark: input.invoiceRemark ?? '',
    recipientName: input.recipientName,
    recipientPhone: input.recipientPhone,
    recipientAddress: input.recipientAddress,
    invoiceReviewUrl: buildInvoiceRequestReviewUrl(appOrigin, input.id),
  }
}
