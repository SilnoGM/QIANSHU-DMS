import {
  buildProxyNodeRenewalDetailUrl,
  buildProxyNodeRenewalProofFilename,
  buildProxyNodeRenewalQrFilename,
  hashProxyNodeRenewalNumberFingerprint,
  hashProxyNodeRenewalRequestKey,
  normalizeProxyNodeRenewalCost,
  normalizeProxyNodeRenewalReason,
  requireProxyNodeRenewalMediaId,
  requireProxyNodeRenewalRequestKey,
} from './proxy-node-renewal.logic'

describe('proxy node renewal logic', () => {
  it('normalizes positive cost to two decimals and rejects zero or extra precision', () => {
    expect(normalizeProxyNodeRenewalCost(' 120 ')).toBe('120.00')
    expect(normalizeProxyNodeRenewalCost('0.5')).toBe('0.50')
    expect(normalizeProxyNodeRenewalCost('12.34')).toBe('12.34')
    expect(() => normalizeProxyNodeRenewalCost('0')).toThrow(RangeError)
    expect(() => normalizeProxyNodeRenewalCost('0.00')).toThrow(RangeError)
    expect(() => normalizeProxyNodeRenewalCost('-1')).toThrow(RangeError)
    expect(() => normalizeProxyNodeRenewalCost('1.234')).toThrow(RangeError)
    expect(() => normalizeProxyNodeRenewalCost('abc')).toThrow(RangeError)
  })

  it('trims rejection and void reasons and rejects blanks', () => {
    expect(normalizeProxyNodeRenewalReason(' 金额填错 ')).toBe('金额填错')
    expect(() => normalizeProxyNodeRenewalReason('  ')).toThrow(RangeError)
    expect(() => normalizeProxyNodeRenewalReason('x'.repeat(501))).toThrow(RangeError)
  })

  it('requires an idempotency uuid and a media/node uuid', () => {
    const key = '3f6f4b1e-7d0a-4a2e-9f5f-4b1c2d3e4f50'
    expect(requireProxyNodeRenewalRequestKey(key.toUpperCase())).toBe(key)
    expect(() => requireProxyNodeRenewalRequestKey('not-a-uuid')).toThrow(RangeError)
    expect(requireProxyNodeRenewalMediaId(key.toUpperCase())).toBe(key)
    expect(() => requireProxyNodeRenewalMediaId('nope')).toThrow(RangeError)
  })

  it('hashes the request key to exactly 32 bytes and fingerprints the selected node', () => {
    const key = '3f6f4b1e-7d0a-4a2e-9f5f-4b1c2d3e4f50'
    expect(hashProxyNodeRenewalRequestKey(key)).toHaveLength(32)
    const base = {
      applicantUserId: 'user-1',
      proxyNodeId: 'node-1',
      requestKey: key,
    }
    const fingerprint = hashProxyNodeRenewalNumberFingerprint(base)
    expect(fingerprint).toMatch(/^[a-f0-9]{64}$/u)
    expect(hashProxyNodeRenewalNumberFingerprint({ ...base, proxyNodeId: 'node-2' })).not.toBe(fingerprint)
    expect(hashProxyNodeRenewalNumberFingerprint({ ...base, requestKey: 'other-key' })).not.toBe(fingerprint)
  })

  it('builds the finance detail link and display filenames without user paths', () => {
    expect(buildProxyNodeRenewalDetailUrl('https://dms.example.com', 'abc'))
      .toBe('https://dms.example.com/#/qs-finance/realtime-payments/proxy-node-renewals/abc')
    const uploadedAt = new Date('2026-12-17T16:30:00.000Z')
    expect(buildProxyNodeRenewalProofFilename({
      displayName: '张三/测试',
      extension: '.png',
      uploadedAt,
    })).toBe('张三_测试-静态节点续费-20261218.png')
    expect(buildProxyNodeRenewalQrFilename({
      displayName: '管理员',
      extension: '.jpg',
      uploadedAt,
    })).toBe('管理员-静态节点续费收款码-20261218.jpg')
    expect(() => buildProxyNodeRenewalQrFilename({
      displayName: '管理员',
      extension: '.gif',
      uploadedAt,
    })).toThrow(RangeError)
  })
})
