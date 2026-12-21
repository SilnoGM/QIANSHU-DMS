import type { ShipmentStorageClaimContainerChangeDto } from './shipment-storage.dto'
import { buildClaimContainerCopyText } from './shipment-storage-claim-copy'

function change(overrides: Partial<ShipmentStorageClaimContainerChangeDto> = {}): ShipmentStorageClaimContainerChangeDto {
  return {
    loadingItemId: 'item-1',
    containerBatchId: 'batch-1',
    containerBatchName: '测试柜',
    lineNumber: 2,
    oceanShippingMarkText: 'J-030549-01',
    expectedVersion: 1,
    beforeRecipientName: '旧收件人',
    beforeRecipientPhone: '0911000000',
    beforeRecipientAddress: '旧地址',
    beforeCodAmountTwd: '40000.00',
    afterRecipientName: '新收件人',
    afterRecipientPhone: '0922000000',
    afterRecipientAddress: '新地址',
    afterCodAmountTwd: null,
    recipientChanged: true,
    codChanged: true,
    ...overrides,
  }
}

describe('shipment storage claim container copy text', () => {
  it('splits recipient changes and cancelled COD into two blocks', () => {
    expect(buildClaimContainerCopyText([change()])).toBe([
      '‼️【收件人信息修改】',
      '柜次：测试柜',
      '唛头：J-030549-01',
      '',
      '客户姓名改为：新收件人',
      '客户电话改为：0922000000',
      '收件地址改为：新地址',
      '',
      '‼️【代收款取消】',
      '柜次：测试柜',
      '唛头：J-030549-01',
      '',
      '原代收：NT$ 40000，取消代收',
    ].join('\n'))
  })

  it('orders multiple lines by loading line and omits unchanged fields and blocks', () => {
    const text = buildClaimContainerCopyText([
      change({
        loadingItemId: 'item-2',
        lineNumber: 3,
        oceanShippingMarkText: 'J-030549-02',
        beforeRecipientName: '新收件人',
        beforeRecipientPhone: '0922000000',
        beforeRecipientAddress: '新地址',
        beforeCodAmountTwd: null,
        afterCodAmountTwd: '500.00',
        codChanged: true,
        recipientChanged: false,
      }),
      change({
        loadingItemId: 'item-1',
        lineNumber: 2,
        beforeRecipientName: '旧收件人',
        afterRecipientName: '旧收件人',
        afterRecipientPhone: '0911000000',
        afterRecipientAddress: '旧地址',
        beforeCodAmountTwd: null,
        afterCodAmountTwd: null,
        codChanged: false,
      }),
    ])

    expect(text).toBe([
      '‼️【代收款修改】',
      '柜次：测试柜',
      '唛头：J-030549-02',
      '',
      '原代收：无代收',
      '新代收改为：NT$ 500',
    ].join('\n'))
  })

  it('merges marks when the same container has identical recipient changes', () => {
    const text = buildClaimContainerCopyText([
      change({ lineNumber: 2, oceanShippingMarkText: 'J-030549-01', beforeCodAmountTwd: null, afterCodAmountTwd: null, codChanged: false }),
      change({ lineNumber: 3, oceanShippingMarkText: 'J-030549-02', beforeCodAmountTwd: null, afterCodAmountTwd: null, codChanged: false }),
      change({ lineNumber: 4, oceanShippingMarkText: 'J-030549-03', beforeCodAmountTwd: null, afterCodAmountTwd: null, codChanged: false }),
    ])

    expect(text).toBe([
      '‼️【收件人信息修改】',
      '柜次：测试柜',
      '唛头：J-030549-01、J-030549-02、J-030549-03',
      '',
      '客户姓名改为：新收件人',
      '客户电话改为：0922000000',
      '收件地址改为：新地址',
    ].join('\n'))
  })

  it('does not merge blocks with different values or container batches', () => {
    const differentValue = buildClaimContainerCopyText([
      change({ lineNumber: 2, oceanShippingMarkText: 'J-1', beforeCodAmountTwd: null, afterCodAmountTwd: null, codChanged: false }),
      change({ lineNumber: 3, oceanShippingMarkText: 'J-2', afterRecipientName: '另一个收件人', beforeCodAmountTwd: null, afterCodAmountTwd: null, codChanged: false }),
    ])
    expect(differentValue).toMatch(/唛头：J-1\n/u)
    expect(differentValue).toMatch(/唛头：J-2\n/u)

    const differentBatch = buildClaimContainerCopyText([
      change({ lineNumber: 2, oceanShippingMarkText: 'J-1', beforeCodAmountTwd: null, afterCodAmountTwd: null, codChanged: false }),
      change({ containerBatchId: 'batch-2', containerBatchName: '另一个柜', lineNumber: 3, oceanShippingMarkText: 'J-2', beforeCodAmountTwd: null, afterCodAmountTwd: null, codChanged: false }),
    ])
    expect(differentBatch.match(/‼️【收件人信息修改】/gu)?.length).toBe(2)
  })

  it('merges marks for identical COD changes in the same container', () => {
    expect(buildClaimContainerCopyText([
      change({ lineNumber: 2, oceanShippingMarkText: 'J-1', recipientChanged: false, codChanged: true }),
      change({ lineNumber: 3, oceanShippingMarkText: 'J-2', recipientChanged: false, codChanged: true }),
    ])).toBe([
      '‼️【代收款取消】',
      '柜次：测试柜',
      '唛头：J-1、J-2',
      '',
      '原代收：NT$ 40000，取消代收',
    ].join('\n'))
  })

  it('returns an empty string when no actual change was submitted', () => {
    expect(buildClaimContainerCopyText([change({
      beforeRecipientName: '新收件人',
      beforeRecipientPhone: '0922000000',
      beforeRecipientAddress: '新地址',
      beforeCodAmountTwd: '40000.00',
      afterCodAmountTwd: '40000.00',
      recipientChanged: false,
      codChanged: false,
    })])).toBe('')
  })

  it('strips only the country prefix from changed addresses', () => {
    const text = buildClaimContainerCopyText([change({
      beforeRecipientName: '新收件人',
      afterRecipientName: '新收件人',
      beforeRecipientPhone: '0922000000',
      afterRecipientPhone: '0922000000',
      beforeRecipientAddress: '中国台湾台湾高雄市苓雅区中正一路100号',
      afterRecipientAddress: '中国台湾台湾高雄市苓雅区中正二路200号',
      beforeCodAmountTwd: null,
      afterCodAmountTwd: null,
      codChanged: false,
    })])

    expect(text).toBe([
      '‼️【收件人信息修改】',
      '柜次：测试柜',
      '唛头：J-030549-01',
      '',
      '收件地址改为：台湾高雄市苓雅区中正二路200号',
    ].join('\n'))
  })
})
