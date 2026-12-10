import type { ManualNodeFormValues } from '../../src/views/workbenches/proxy-nodes/manual-node-form.logic'

import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 页面纯逻辑使用 Node.js 内置 runner。
import test from 'node:test'
import {
  buildManualNodePayload,
  createEmptyManualNodeForm,

  toIsoOrNull,
  toLocalInput,
  validateManualNodeForm,
} from '../../src/views/workbenches/proxy-nodes/manual-node-form.logic'

const VALID_URI = 'vless://test-uuid@proxy.example.com:443?security=reality'
const TEST_PASSWORD = ['test', 'pass'].join('-')

function form(overrides: Partial<ManualNodeFormValues> = {}): ManualNodeFormValues {
  return {
    ...createEmptyManualNodeForm(),
    host: ' proxy.example.com ',
    port: '5001',
    protocol: 'VLESS',
    expiresAt: '2027-01-08T00:00',
    credentialUri: VALID_URI,
    ...overrides,
  }
}

const createContext = { editing: false, existingCredentialUri: null }

test('new VLESS nodes require a dedicated link', () => {
  assert.equal(
    validateManualNodeForm(form({ credentialUri: '' }), createContext),
    'VLESS 节点必须填写专用链接',
  )
  assert.equal(validateManualNodeForm(form(), createContext), null)
})

test('non-vless links are rejected', () => {
  assert.equal(
    validateManualNodeForm(form({ credentialUri: 'http://proxy.example.com' }), createContext),
    'VLESS 链接必须以 vless:// 开头',
  )
})

test('account and password must be provided together on create', () => {
  assert.equal(
    validateManualNodeForm(
      form({
        protocol: 'SOCKS5',
        credentialUri: '',
        username: 'test-account',
        password: '',
      }),
      createContext,
    ),
    '账号和密码必须同时填写',
  )
  assert.equal(
    validateManualNodeForm(
      form({
        protocol: 'SOCKS5',
        credentialUri: '',
        username: 'test-account',
        password: TEST_PASSWORD,
      }),
      createContext,
    ),
    null,
  )
})

test('editing keeps the stored password when the field is left blank', () => {
  assert.equal(
    validateManualNodeForm(
      form({
        protocol: 'SOCKS5',
        credentialUri: '',
        username: 'test-account',
        password: '',
      }),
      { editing: true, existingCredentialUri: null },
    ),
    null,
  )
})

test('editing keeps the stored VLESS link when the field is left blank', () => {
  assert.equal(
    validateManualNodeForm(
      form({ credentialUri: '' }),
      { editing: true, existingCredentialUri: VALID_URI },
    ),
    null,
  )
  assert.equal(
    validateManualNodeForm(
      form({ credentialUri: '' }),
      { editing: true, existingCredentialUri: null },
    ),
    'VLESS 节点必须填写专用链接',
  )
})

test('host, port and expiry are validated', () => {
  assert.equal(
    validateManualNodeForm(form({ host: '   ' }), createContext),
    '请填写连接地址',
  )
  assert.equal(
    validateManualNodeForm(form({ port: '70000' }), createContext),
    '端口必须是 1 到 65535 的整数',
  )
  assert.equal(
    validateManualNodeForm(form({ expiresAt: '' }), createContext),
    '请填写到期时间',
  )
})

test('payload trims text, uppercases the country code and omits empty fields', () => {
  const payload = buildManualNodePayload(form({
    host: ' proxy.example.com ',
    publicIp: ' 203.0.113.10 ',
    countryCode: 'tw',
    countryName: ' 台湾 · 台北 ',
    username: ' test-account ',
    password: '',
    remark: '',
  }))

  assert.deepEqual(payload, {
    host: 'proxy.example.com',
    port: 5001,
    protocol: 'VLESS',
    expiresAt: toIsoOrNull('2027-01-08T00:00'),
    publicIp: '203.0.113.10',
    countryCode: 'TW',
    countryName: '台湾 · 台北',
    username: 'test-account',
    credentialUri: VALID_URI,
  })
  assert.equal('password' in payload, false)
  assert.equal('remark' in payload, false)
})

test('local datetime input round-trips an ISO instant', () => {
  const iso = '2027-01-08T03:04:00.000Z'
  assert.equal(toIsoOrNull(toLocalInput(iso)), iso)
  assert.equal(toIsoOrNull(''), null)
  assert.equal(toIsoOrNull('not-a-date'), null)
})
