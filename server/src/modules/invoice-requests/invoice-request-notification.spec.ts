import {
  buildInvoiceLinesBlock,
  buildInvoiceRequestReviewUrl,
  buildInvoiceRequestReviewVariables,
} from './invoice-request-notification'

const base = {
  id: '8a4b1c2d-3e4f-4a5b-8c6d-7e8f9012a3b4',
  invoiceNo: 'INV/20261218-0180',
  buyerName: '實毅營造股份有限公司',
  buyerTaxId: '52397397',
  salesAmount: '100000',
  taxAmount: '5000',
  totalAmount: '105000',
  invoiceRemark: '定金',
  recipientName: '涂盈君',
  recipientPhone: '04-27016198 #27',
  recipientAddress: '407台中市西屯區黎明路三段348號10F',
} as const

describe('开票审核通知变量拼装', () => {
  it('单行明细不带小标题，金额与备注按样例输出', () => {
    const variables = buildInvoiceRequestReviewVariables('https://dms.example.com', {
      ...base,
      lines: [{ productName: '撕碎機', quantity: 1, unitPrice: '100000', amount: '100000' }],
    })

    expect(variables).toEqual({
      invoiceNo: 'INV/20261218-0180',
      invoiceRequestId: base.id,
      buyerName: '實毅營造股份有限公司',
      buyerTaxId: '52397397',
      invoiceLines: [
        '品名：撕碎機',
        '数量：1',
        '单价：100000',
        '金额：100000',
      ].join('\n'),
      salesAmount: '100000',
      taxAmount: '5000',
      totalAmount: '105000',
      invoiceRemark: '定金',
      recipientName: '涂盈君',
      recipientPhone: '04-27016198 #27',
      recipientAddress: '407台中市西屯區黎明路三段348號10F',
      invoiceReviewUrl: 'https://dms.example.com/#/qs-finance/invoices/approval/8a4b1c2d-3e4f-4a5b-8c6d-7e8f9012a3b4',
    })
  })

  it('多行明细每块带 [明细行N] 小标题并以空行分隔', () => {
    const block = buildInvoiceLinesBlock([
      { productName: '焚燒爐', quantity: 1, unitPrice: '90000', amount: '90000' },
      { productName: '撕碎機', quantity: 2, unitPrice: '50000', amount: '100000' },
    ])

    expect(block).toBe([
      '[明细行1]',
      '品名：焚燒爐',
      '数量：1',
      '单价：90000',
      '金额：90000',
      '',
      '[明细行2]',
      '品名：撕碎機',
      '数量：2',
      '单价：50000',
      '金额：100000',
    ].join('\n'))
  })

  it('未填发票备注时保留空字符串，由模板输出空冒号', () => {
    const variables = buildInvoiceRequestReviewVariables('https://dms.example.com', {
      ...base,
      invoiceRemark: null,
      lines: [{ productName: '撕碎機', quantity: 1, unitPrice: '100000', amount: '100000' }],
    })

    expect(variables.invoiceRemark).toBe('')
  })

  it('审核链接对申请单 ID 做 URL 编码', () => {
    expect(buildInvoiceRequestReviewUrl('https://dms.example.com', 'a/b'))
      .toBe('https://dms.example.com/#/qs-finance/invoices/approval/a%2Fb')
  })
})
