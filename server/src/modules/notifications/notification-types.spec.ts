import {
  IMPLEMENTED_NOTIFICATION_EVENT_TYPES,
  NOTIFICATION_EVENT_DYNAMIC_TARGET_LABELS,
  NOTIFICATION_EVENT_VARIABLES,
  notificationEventDynamicTargetLabel,
  notificationEventMediaCapability,
  notificationEventVariableDefinitions,
} from './notification.types'

describe('notification dynamic target labels', () => {
  it('describes who receives every implemented event in COMMAND_TARGET mode', () => {
    for (const eventType of IMPLEMENTED_NOTIFICATION_EVENT_TYPES) {
      expect(NOTIFICATION_EVENT_DYNAMIC_TARGET_LABELS[eventType]?.trim().length).toBeGreaterThan(0)
    }
  })
})

describe('sales receipt notification submitter variable', () => {
  it.each([
    'SALES_RECEIPT_REVIEW_PENDING',
    'SALES_RECEIPT_VOUCHER_SENT',
    'SALES_RECEIPT_APPROVED',
    'SALES_RECEIPT_REJECTED',
  ] as const)('exposes submitterName on %s', (eventType) => {
    expect(NOTIFICATION_EVENT_VARIABLES[eventType]).toContain('submitterName')
    const definition = notificationEventVariableDefinitions(eventType)?.find(variable => variable.name === 'submitterName')
    expect(definition).toMatchObject({
      label: '提交人',
      required: true,
      sensitive: false,
      maxLength: 128,
    })
  })
})

describe('sales receipt cancelled notification contract', () => {
  it('declares the reviewer target, cancel variables and no media capability', () => {
    expect(IMPLEMENTED_NOTIFICATION_EVENT_TYPES as readonly string[]).toContain('SALES_RECEIPT_CANCELLED')
    expect(notificationEventDynamicTargetLabel('SALES_RECEIPT_CANCELLED')).toBe('拥有收款审核权限的人')
    const definitions = notificationEventVariableDefinitions('SALES_RECEIPT_CANCELLED')
    expect(definitions?.map(item => item.name)).toEqual([
      'collectionNo',
      'submitterName',
      'cancelledByName',
      'orderNo',
      'customerName',
      'amount',
      'currencyCode',
      'paymentType',
      'paymentMethod',
      'receivedAt',
      'remark',
      'fromStatus',
      'reason',
    ])
    expect(definitions?.find(item => item.name === 'cancelledByName')).toMatchObject({
      label: '取消人',
      required: true,
      sensitive: false,
      maxLength: 128,
    })
    expect(definitions?.find(item => item.name === 'fromStatus')).toMatchObject({
      label: '取消前状态',
      required: true,
      sensitive: false,
      maxLength: 16,
    })
    expect(notificationEventMediaCapability('SALES_RECEIPT_CANCELLED')).toBeNull()
  })
})

describe('machine viewing appointment created notification contract', () => {
  it('exposes remark as a non-sensitive optional variable and tagged photo attachment source', () => {
    expect(IMPLEMENTED_NOTIFICATION_EVENT_TYPES as readonly string[]).toContain('MACHINE_VIEWING_APPOINTMENT_CREATED')
    expect(NOTIFICATION_EVENT_VARIABLES.MACHINE_VIEWING_APPOINTMENT_CREATED).toContain('remark')
    const definitions = notificationEventVariableDefinitions('MACHINE_VIEWING_APPOINTMENT_CREATED')
    expect(definitions?.find(item => item.name === 'remark')).toMatchObject({
      label: '备注',
      required: false,
      sensitive: false,
      maxLength: 100,
    })
    expect(notificationEventMediaCapability('MACHINE_VIEWING_APPOINTMENT_CREATED')).toEqual({
      maxCount: 3,
      kinds: ['IMAGE'],
      sources: [{ key: 'machineViewing.materialPhoto', label: '看机物料照片' }],
    })
    expect(notificationEventMediaCapability('MACHINE_VIEWING_APPOINTMENT_RESCHEDULED')).toBeNull()
    expect(notificationEventMediaCapability('MACHINE_VIEWING_APPOINTMENT_FEEDBACK')).toBeNull()
  })
})

describe('invoice request review pending notification contract', () => {
  it('exposes the complete invoice, recipient and review link variables', () => {
    expect(NOTIFICATION_EVENT_VARIABLES.INVOICE_REQUEST_REVIEW_PENDING).toEqual([
      'invoiceNo',
      'invoiceRequestId',
      'buyerName',
      'buyerTaxId',
      'invoiceLines',
      'salesAmount',
      'taxAmount',
      'totalAmount',
      'invoiceRemark',
      'recipientName',
      'recipientPhone',
      'recipientAddress',
      'invoiceReviewUrl',
      'lineCount',
    ])
    const definitions = notificationEventVariableDefinitions('INVOICE_REQUEST_REVIEW_PENDING')
    expect(definitions?.find(item => item.name === 'buyerTaxId')).toMatchObject({
      label: '统一编号',
      required: true,
      sensitive: true,
      maxLength: 16,
    })
    expect(definitions?.find(item => item.name === 'invoiceLines')).toMatchObject({
      label: '开票明细',
      required: true,
      maxLength: 1_500,
    })
    expect(definitions?.find(item => item.name === 'invoiceRemark')).toMatchObject({
      label: '发票备注',
      required: false,
      sensitive: true,
      maxLength: 500,
    })
    expect(definitions?.find(item => item.name === 'invoiceReviewUrl')).toMatchObject({
      label: '审核页链接',
      required: true,
      sensitive: false,
      maxLength: 512,
    })
    expect(definitions?.find(item => item.name === 'buyerName')).toMatchObject({
      label: '抬头',
      example: '實毅營造股份有限公司',
    })
  })
})

describe('storage claim request notification contract', () => {
  it.each([
    'STORAGE_CLAIM_REQUEST_PENDING',
    'STORAGE_CLAIM_REQUEST_APPROVED',
  ] as const)('exposes the container change block on %s', (eventType) => {
    expect(NOTIFICATION_EVENT_VARIABLES[eventType]).toContain('containerChanges')
    const definition = notificationEventVariableDefinitions(eventType)
      ?.find(variable => variable.name === 'containerChanges')
    expect(definition).toMatchObject({
      label: '装柜修改信息',
      required: false,
      sensitive: true,
      maxLength: 1_500,
    })
  })
})

describe('purchase payable paid notification contract', () => {
  it('declares the order creator target, variables and voucher attachment source', () => {
    expect(IMPLEMENTED_NOTIFICATION_EVENT_TYPES as readonly string[]).toContain('PURCHASE_PAYABLE_PAID')
    expect(notificationEventDynamicTargetLabel('PURCHASE_PAYABLE_PAID')).toBe('采购单创建人')
    const definitions = notificationEventVariableDefinitions('PURCHASE_PAYABLE_PAID')
    expect(definitions?.map(item => item.name)).toEqual([
      'orderNo',
      'orderId',
      'vendorName',
      'paymentType',
      'amount',
      'currencyCode',
      'paidAt',
      'paymentStatus',
    ])
    expect(definitions?.find(item => item.name === 'paymentType')).toMatchObject({
      label: '付款类型',
      required: true,
    })
    expect(notificationEventMediaCapability('PURCHASE_PAYABLE_PAID')?.sources).toEqual([
      { key: 'purchase.paymentVoucher', label: '付款凭证' },
    ])
  })
})
