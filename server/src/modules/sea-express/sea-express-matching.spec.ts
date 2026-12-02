import { pickSeaExpressCandidate, scoreSeaExpressCandidate } from './sea-express-matching'

const line = {
  warehouseReceiptReference: 'WSLH00679',
  carrierMarkText: '7220907094',
  goodsName: '充电器 遥控器',
  grossWeightKg: '1.00',
  recipientName: '羅勝利',
  recipientPhone: '935809529',
  loadingDate: '2026-10-09',
}

const slhCandidate = {
  rowId: 'row-1',
  warehouseReceiptReference: null,
  goodsName: null,
  grossWeightKg: null,
  recipientName: '罗胜利',
  recipientPhone: '0935809529',
  productNames: '充电器、遥控器',
  dispatchedAt: '2026-10-08T03:00:00.000Z',
}

describe('sea express bill matching', () => {
  it('matches a 顺联航 line by recipient phone + simplified name + product tokens', () => {
    expect(scoreSeaExpressCandidate('SLH', line, slhCandidate)).not.toBeNull()
    expect(pickSeaExpressCandidate('SLH', line, [slhCandidate])).toMatchObject({ rowId: 'row-1', ambiguous: false })
  })

  it('never matches 顺联航 without a recipient phone match', () => {
    const candidate = { ...slhCandidate, recipientPhone: '0911222333' }
    expect(scoreSeaExpressCandidate('SLH', line, candidate)).toBeNull()
  })

  it('uses product names to disambiguate two shipments of the same recipient on the same day', () => {
    const other = {
      ...slhCandidate,
      rowId: 'row-2',
      productNames: '配电箱',
      goodsName: null,
    }
    const outcome = pickSeaExpressCandidate('SLH', line, [other, slhCandidate])
    expect(outcome.rowId).toBe('row-1')
  })

  it('marks equal candidates as ambiguous instead of guessing', () => {
    const outcome = pickSeaExpressCandidate('SLH', line, [
      slhCandidate,
      { ...slhCandidate, rowId: 'row-2' },
    ])
    expect(outcome).toMatchObject({ rowId: null, ambiguous: true })
  })

  it('matches 优集 by receipt + goods + weight and rejects a receipt conflict', () => {
    const youjiLine = { ...line, warehouseReceiptReference: 'WSLH00681', goodsName: '破碎机筛网', grossWeightKg: '35.00' }
    const candidate = {
      ...slhCandidate,
      rowId: 'row-youji',
      warehouseReceiptReference: 'WSLH00681',
      goodsName: '破碎机筛网',
      grossWeightKg: '35.00',
      recipientPhone: null,
      recipientName: null,
      productNames: null,
    }
    expect(scoreSeaExpressCandidate('YOUJI', youjiLine, candidate)).not.toBeNull()
    expect(scoreSeaExpressCandidate('YOUJI', youjiLine, { ...candidate, warehouseReceiptReference: 'WSLH00999' })).toBeNull()
    expect(scoreSeaExpressCandidate('YOUJI', youjiLine, { ...candidate, grossWeightKg: '80.00' })).toBeNull()
  })

  it('rejects candidates whose dispatch date is outside the matching window', () => {
    expect(scoreSeaExpressCandidate('SLH', line, { ...slhCandidate, dispatchedAt: '2026-11-30T03:00:00.000Z' })).toBeNull()
  })
})
