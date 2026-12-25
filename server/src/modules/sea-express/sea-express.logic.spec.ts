import { resolveSeaExpressVendor, SEA_EXPRESS_WAREHOUSES } from './sea-express.contract'
import {
  goodsTokens,
  joinProductNames,
  normalizeMatchText,
  normalizeRecipientPhone,
  parseDispatchMoney,
  parseDispatchWeight,
} from './sea-express.logic'

describe('sea express vendor mapping', () => {
  it('maps the four eligible warehouses and rejects the rest', () => {
    expect(resolveSeaExpressVendor('SLH.SZ.BA.SJJD.HSNP.B5')).toBe('SLH')
    expect(resolveSeaExpressVendor('SLH.SZ.BA.SJ.BRDWLY.17-21')).toBe('SLH')
    expect(resolveSeaExpressVendor('YJ.594540.DGHM.ZTBHCG.B.DXM')).toBe('YOUJI')
    // 优集瑞达仓的值前缀是 YOUJI.，不能按 YJ. 前缀推断。
    expect(resolveSeaExpressVendor('YOUJI.SZ.BA.RUIDA.CB.WH.NO.2')).toBe('YOUJI')
    expect(resolveSeaExpressVendor('SLH.DW.FHSNL.4HGYQ.B')).toBeNull()
    expect(resolveSeaExpressVendor('QITA')).toBeNull()
    expect(resolveSeaExpressVendor(null)).toBeNull()
  })

  it('keeps the warehouse whitelist explicit', () => {
    expect(Object.keys(SEA_EXPRESS_WAREHOUSES).sort()).toEqual([
      'SLH.SZ.BA.SJ.BRDWLY.17-21',
      'SLH.SZ.BA.SJJD.HSNP.B5',
      'YJ.594540.DGHM.ZTBHCG.B.DXM',
      'YOUJI.SZ.BA.RUIDA.CB.WH.NO.2',
    ])
  })
})

describe('dispatch input parsing', () => {
  it('normalizes weights to two decimals and rejects zero/negative/invalid values', () => {
    expect(parseDispatchWeight('12')).toBe('12.00')
    expect(() => parseDispatchWeight('12.345')).toThrow()
    expect(() => parseDispatchWeight('0')).toThrow()
    expect(() => parseDispatchWeight('-1')).toThrow()
    expect(() => parseDispatchWeight('abc')).toThrow()
  })

  it('accepts zero freight but rejects negative and over-precision values', () => {
    expect(parseDispatchMoney('0')).toBe('0.00')
    expect(parseDispatchMoney('120.5')).toBe('120.50')
    expect(() => parseDispatchMoney('-0.01')).toThrow()
    expect(() => parseDispatchMoney('1.001')).toThrow()
  })
})

describe('snapshot helpers', () => {
  it('deduplicates product names and keeps insertion order', () => {
    expect(joinProductNames(['充电器', ' 充电器 ', null, '遥控器'])).toBe('充电器、遥控器')
    expect(joinProductNames([])).toBeNull()
  })

  it('normalizes mobile numbers from the bill formats', () => {
    expect(normalizeRecipientPhone('935809529')).toBe('935809529')
    expect(normalizeRecipientPhone('0958-563-257')).toBe('958563257')
    expect(normalizeRecipientPhone('+886 958 563 257')).toBe('958563257')
    expect(normalizeRecipientPhone('雲林縣東勢鄉新吉路68之25號935809529羅勝利')).toBe('935809529')
    expect(normalizeRecipientPhone('12345')).toBeNull()
    expect(normalizeRecipientPhone(null)).toBeNull()
  })

  it('normalizes traditional/simplified names and punctuation for matching', () => {
    expect(normalizeMatchText('羅勝利')).toBe(normalizeMatchText('罗胜利'))
    expect(normalizeMatchText('王 小 姐')).toBe('王小姐')
    expect(normalizeMatchText('  ')).toBeNull()
  })

  it('splits goods names into normalized tokens', () => {
    expect(goodsTokens('充电器 遥控器')).toEqual(['充电器', '遥控器'])
    expect(goodsTokens('破碎機/篩網')).toEqual(['破碎机', '筛网'])
    expect(goodsTokens(null)).toEqual([])
  })
})
