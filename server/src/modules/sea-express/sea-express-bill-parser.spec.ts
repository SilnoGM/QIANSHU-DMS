import { parseSeaExpressBill } from './sea-express-bill-parser'
import { createSeaExpressBillFixture } from '../../../test/fixtures/sea-express-bill-xlsx.fixture'

describe('parseSeaExpressBill', () => {
  it('parses the 海快 bill template with per-line net amount and embedded rate', async () => {
    const result = await parseSeaExpressBill(createSeaExpressBillFixture())
    expect(result.rejected).toEqual([])
    expect(result.lines).toHaveLength(3)
    const first = result.lines[0]
    expect(first).toMatchObject({
      sourceRowNumber: 14,
      loadingDate: '2026-10-09',
      transportMode: '海快',
      warehouseReceiptReference: 'WSLH00679',
      carrierMarkText: '7220907094',
      goodsName: '充电器 遥控器',
      packageCount: 1,
      grossWeightKg: '1.00',
      unitPriceAmount: '7.50',
      freightAmountCny: '7.50',
      taxAmountTwd: '120.00',
      deliveryFeeCny: '15.00',
      payableNetAmountCny: '47.50',
      billEmbeddedRate: '4.8000',
      recipientName: '羅勝利',
      recipientPhone: '935809529',
    })
    const deducted = result.lines[1]
    expect(deducted).toMatchObject({
      warehouseReceiptReference: 'WSLH00681',
      carrierMarkText: '7220932994',
      codAmountTwd: '12000.00',
      codHandlingAmountTwd: '84.00',
      payableNetAmountCny: '-2220.00',
      recipientName: '蘇楨強',
      recipientPhone: '0931560127',
    })
  })

  it('rejects a line when the stated net amount does not match the recomputation', async () => {
    const fixture = createSeaExpressBillFixture({
      rows: [{
        B: '46304', E: 'WSLH00679', F: '7220907094', G: '充电器', H: '1', J: '1', P: '7.5',
        R: '7.5', S: '120', W: '15', X: '999', Y: '测试收货人',
      }],
    })
    const result = await parseSeaExpressBill(fixture)
    expect(result.lines).toEqual([])
    expect(result.rejected).toEqual([{ sourceRowNumber: 14, reason: expect.stringContaining('不一致') as unknown }])
  })

  it('rejects a line when the payable cell has no embedded rate', async () => {
    const fixture = createSeaExpressBillFixture({
      rows: [{
        B: '46304', E: 'WSLH00679', F: '7220907094', G: '充电器', H: '1', J: '1', P: '7.5',
        R: '7.5', S: '120', W: '15', X: '47.5', Y: '测试收货人', formula: null,
      }],
    })
    const result = await parseSeaExpressBill(fixture)
    expect(result.lines).toEqual([])
    expect(result.rejected[0]?.reason).toContain('汇率')
  })

  it('rejects the workbook when no 海快 header can be found', async () => {
    await expect(parseSeaExpressBill(Buffer.from('not-an-xlsx'))).rejects.toThrow()
  })
})
