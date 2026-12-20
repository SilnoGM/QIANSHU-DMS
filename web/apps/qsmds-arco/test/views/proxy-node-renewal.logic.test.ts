import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 页面纯逻辑使用 Node.js 内置 runner。
import test from 'node:test'

import {
  buildProxyNodeRenewalCopyText,
  buildProxyNodeRenewalDetailLink,
  eligibleNodeOptionLabel,
  PROXY_NODE_RENEWAL_STATUS_FILTER_OPTIONS,
  proxyNodeRenewalNodeAddress,
  proxyNodeRenewalProofUrl,
  proxyNodeRenewalQrUrl,
  proxyNodeRenewalStatusMeta,
  resolveProxyNodeRenewalCountryLabel,
  resolveProxyNodeRenewalSourceKey,
  resolveProxyNodeRenewalSourceLabel,
  resolveProxyNodeRenewalTypeLabel,
  sumProxyNodeRenewalCounts,
} from '../../src/views/workbenches/network-ads/proxy-node-renewals/logic'

test('status metadata and filter options cover all six renewal states', () => {
  assert.deepEqual(
    PROXY_NODE_RENEWAL_STATUS_FILTER_OPTIONS.map(option => option.value),
    ['ALL', 'PENDING_PAYMENT_CODE', 'PENDING', 'COMPLETED', 'REJECTED', 'WITHDRAWN', 'VOIDED'],
  )
  assert.equal(proxyNodeRenewalStatusMeta('PENDING_PAYMENT_CODE').labelKey, 'proxyNodeRenewal.status.pendingPaymentCode')
  assert.equal(proxyNodeRenewalStatusMeta('COMPLETED').labelKey, 'proxyNodeRenewal.status.completed')
  assert.match(proxyNodeRenewalStatusMeta('COMPLETED').tagClass, /primary/u)
})

test('source and country labels keep the node snapshot readable', () => {
  assert.equal(resolveProxyNodeRenewalSourceKey('IPFOXY'), 'proxyNodeRenewal.source.ipfoxy')
  assert.equal(resolveProxyNodeRenewalSourceKey('MANUAL'), 'proxyNodeRenewal.source.manual')
  assert.equal(resolveProxyNodeRenewalSourceLabel('IPFOXY'), 'IPFoxy')
  assert.equal(resolveProxyNodeRenewalSourceLabel('MANUAL'), '手动维护')
  assert.equal(resolveProxyNodeRenewalCountryLabel({ countryCode: 'TW', countryName: '中国台湾' }), 'TW-中国台湾')
  assert.equal(resolveProxyNodeRenewalCountryLabel({ countryCode: null, countryName: '香港' }), '香港')
  assert.equal(resolveProxyNodeRenewalCountryLabel({ countryCode: null, countryName: null }), '—')
  assert.equal(resolveProxyNodeRenewalTypeLabel('STATIC_DATACENTER'), '静态数据中心')
  assert.equal(resolveProxyNodeRenewalTypeLabel('MANUAL'), '手动维护')
  assert.equal(proxyNodeRenewalNodeAddress({ host: '203.0.113.10', port: 45001 }), '203.0.113.10:45001')
})

test('copy text includes node, source, renewal number and finance link', () => {
  assert.equal(
    buildProxyNodeRenewalDetailLink('https://dms.example.com/', '/#/qs-finance/realtime-payments/proxy-node-renewals/abc'),
    'https://dms.example.com/#/qs-finance/realtime-payments/proxy-node-renewals/abc',
  )
  assert.equal(
    buildProxyNodeRenewalCopyText({
      renewalNo: 'SP/20261217-0001',
      nodeHost: '203.0.113.10',
      nodePort: 45001,
      countryLabel: 'TW-中国台湾',
      sourceLabel: 'IPFoxy',
      link: 'https://dms.example.com/#/qs-finance/realtime-payments/proxy-node-renewals/abc',
    }),
    [
      '【静态续费】',
      '节点：203.0.113.10:45001（TW-中国台湾）',
      '节点来源：IPFoxy',
      '申请单号：SP/20261217-0001',
      '静态续费链接：https://dms.example.com/#/qs-finance/realtime-payments/proxy-node-renewals/abc',
    ].join('\n'),
  )
})

test('private image URLs respect self and finance scopes', () => {
  assert.equal(proxyNodeRenewalQrUrl('id-1', 'self'), '/api/proxy-node-renewals/me/id-1/qr-content')
  assert.equal(proxyNodeRenewalQrUrl('id-1', 'finance'), '/api/proxy-node-renewals/id-1/qr-content')
  assert.equal(proxyNodeRenewalProofUrl('id-1', 'self'), '/api/proxy-node-renewals/me/id-1/payment-proof-content')
  assert.equal(proxyNodeRenewalProofUrl('id-1', 'finance'), '/api/proxy-node-renewals/id-1/payment-proof-content')
})

test('status counts roll up ALL and eligible labels include source and expiry', () => {
  assert.deepEqual(
    sumProxyNodeRenewalCounts([
      { status: 'PENDING_PAYMENT_CODE', count: 1 },
      { status: 'PENDING', count: 2 },
      { status: 'COMPLETED', count: 3 },
    ]),
    { ALL: 6, PENDING_PAYMENT_CODE: 1, PENDING: 2, COMPLETED: 3 },
  )
  const label = eligibleNodeOptionLabel({
    id: 'node-1',
    source: 'IPFOXY',
    providerProxyId: 'vendor-1',
    host: '203.0.113.10',
    port: 45001,
    protocol: 'SOCKS5',
    countryCode: 'TW',
    countryName: '中国台湾',
    ipType: 'STATIC_DATACENTER',
    ipVersion: 'IPv4',
    expiresAt: '2026-12-31T16:00:00.000Z',
  })
  assert.match(label, /^203\.0\.113\.10:45001 · TW-中国台湾 · IPFoxy · 到期 2027-01-01 00:00$/u)
})
