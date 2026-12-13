import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 纯函数单元测试由 Node.js 内置 test runner 直接运行。
import test from 'node:test'

import { isEmbeddableExternalLink, isPrivateOrReservedHost } from '../../src/utils/external-link-embed'

test('isPrivateOrReservedHost 拒绝环回、私网与保留地址', () => {
  for (const host of [
    'localhost',
    'app.localhost',
    '127.0.0.1',
    '0.0.0.0',
    '10.1.2.3',
    '172.16.0.1',
    '192.168.1.1',
    '169.254.1.1',
    '100.64.0.1',
    '198.18.0.1',
    '224.0.0.1',
    '::1',
    '[::1]',
    'fc00::1',
    'fd12:3456::1',
    'fe80::1',
    'intranet',
  ]) {
    assert.equal(isPrivateOrReservedHost(host), true, host)
  }
})

test('isPrivateOrReservedHost 放行公网域名与公网 IP', () => {
  for (const host of ['example.com', 'ahihimail.com', '8.8.8.8', '1.1.1.1']) {
    assert.equal(isPrivateOrReservedHost(host), false, host)
  }
})

test('isEmbeddableExternalLink 同时校验协议与 HTTPS 混合内容', () => {
  assert.equal(isEmbeddableExternalLink('https://example.com/', 'https:'), true)
  assert.equal(isEmbeddableExternalLink('http://example.com/', 'http:'), true)
  assert.equal(isEmbeddableExternalLink('http://example.com/', 'https:'), false)
  assert.equal(isEmbeddableExternalLink('javascript:alert(1)', 'https:'), false)
  assert.equal(isEmbeddableExternalLink('https://localhost/', 'https:'), false)
  assert.equal(isEmbeddableExternalLink('not a url', 'https:'), false)
})
