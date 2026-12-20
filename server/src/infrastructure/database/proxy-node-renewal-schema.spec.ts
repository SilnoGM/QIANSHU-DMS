import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const serverRoot = resolve(__dirname, '../../..')
const schema = readFileSync(resolve(serverRoot, 'prisma/schema.prisma'), 'utf8')
const enumsMigration = readFileSync(
  resolve(serverRoot, 'prisma/migrations/20261217100000_proxy_node_renewal_enums/migration.sql'),
  'utf8',
)
const schemaMigration = readFileSync(
  resolve(serverRoot, 'prisma/migrations/20261217101000_proxy_node_renewal_schema/migration.sql'),
  'utf8',
)
const notificationMigration = readFileSync(
  resolve(serverRoot, 'prisma/migrations/20261217102000_proxy_node_renewal_notification/migration.sql'),
  'utf8',
)

const PERMISSION_CODES = [
  'proxy-node-renewals:read-self',
  'proxy-node-renewals:create',
  'proxy-node-renewals:read',
  'proxy-node-renewals:pay',
] as const

const AUDIT_EVENT_TYPES = [
  'PROXY_NODE_RENEWAL_SUBMITTED',
  'PROXY_NODE_RENEWAL_PAYMENT_CODE_SUPPLEMENTED',
  'PROXY_NODE_RENEWAL_COMPLETED',
  'PROXY_NODE_RENEWAL_REJECTED',
  'PROXY_NODE_RENEWAL_WITHDRAWN',
  'PROXY_NODE_RENEWAL_VOIDED',
] as const

function modelBlock(name: string): string {
  const match = schema.match(new RegExp(`model ${name} \\{[\\s\\S]*?\\n\\}`, 'u'))
  if (match === null) throw new Error(`model ${name} missing`)
  return match[0]
}

function enumBlock(name: string): string {
  const match = schema.match(new RegExp(`enum ${name} \\{[\\s\\S]*?\\n\\}`, 'u'))
  if (match === null) throw new Error(`enum ${name} missing`)
  return match[0]
}

describe('proxy node renewal database contract', () => {
  it('declares the status enum, fund source kind and audit events in Prisma and enum migration', () => {
    const status = enumBlock('ProxyNodeRenewalStatus')
    for (const value of ['PENDING_PAYMENT_CODE', 'PENDING', 'COMPLETED', 'REJECTED', 'WITHDRAWN', 'VOIDED']) {
      expect(status).toContain(value)
    }
    expect(status).toContain('@@map("proxy_node_renewal_status")')
    expect(enumBlock('FundPostingSourceKind')).toContain('PROXY_NODE_RENEWAL')
    for (const eventType of AUDIT_EVENT_TYPES) {
      expect(enumBlock('AuditEventType')).toContain(eventType)
      expect(enumsMigration).toContain(`ADD VALUE IF NOT EXISTS '${eventType}'`)
    }
    expect(enumsMigration).toContain('ADD VALUE IF NOT EXISTS \'PROXY_NODE_RENEWAL\'')
  })

  it('keeps node snapshot, QR, cost and payment facts on the model', () => {
    const model = modelBlock('ProxyNodeRenewalRequest')
    for (const field of [
      'renewalNo',
      'numberingIssuanceId',
      'applicantUserId',
      'proxyNodeId',
      'nodeSource',
      'providerProxyId',
      'nodeHost',
      'nodePort',
      'nodeProtocol',
      'nodeCountryCode',
      'nodeCountryName',
      'nodeIpType',
      'nodeIpVersion',
      'nodeExpiresAt',
      'paymentQrMediaAssetId',
      'renewalCostCny',
      'paymentProofMediaAssetId',
      'paidByUserId',
      'fundPostingBatchId',
      'rejectReason',
      'withdrawnAt',
      'voidedByUserId',
      'voidReason',
      'fundReversalBatchId',
      'requestKeyHash',
      'version',
    ]) {
      expect(model).toContain(field)
    }
    expect(model).toContain('@@map("proxy_node_renewal_requests")')
    expect(model).not.toContain('renewalAmount')
    expect(model).not.toContain('renewalDays')
  })

  it('creates the table with source-aware status shape and active-node uniqueness', () => {
    expect(schemaMigration).toContain('CREATE TYPE "proxy_node_renewal_status" AS ENUM')
    expect(schemaMigration).toContain('CREATE TABLE "proxy_node_renewal_requests"')
    expect(schemaMigration).toContain('proxy_node_renewal_requests_status_shape_check')
    expect(schemaMigration).toContain('"status" = \'PENDING_PAYMENT_CODE\'')
    expect(schemaMigration).toContain('"node_source" = \'IPFOXY\'')
    expect(schemaMigration).toContain('"node_source" = \'MANUAL\'')
    expect(schemaMigration).toContain('proxy_node_renewal_requests_cost_check')
    expect(schemaMigration).toContain('proxy_node_renewal_requests_active_node_key')
    expect(schemaMigration).toContain('WHERE "status" IN (\'PENDING_PAYMENT_CODE\', \'PENDING\')')
    for (const index of [
      'proxy_node_renewal_requests_number_key',
      'proxy_node_renewal_requests_issuance_key',
      'proxy_node_renewal_requests_qr_key',
      'proxy_node_renewal_requests_proof_key',
      'proxy_node_renewal_requests_posting_batch_key',
      'proxy_node_renewal_requests_reversal_batch_key',
    ]) {
      expect(schemaMigration).toContain(index)
    }
    expect(schemaMigration).not.toMatch(/INSERT INTO "proxy_node_renewal_requests"/u)
  })

  it('closes number identity, QR immutability and one-way transitions in the database', () => {
    expect(schemaMigration).toContain('CREATE FUNCTION "enforce_proxy_node_renewal_number_identity"()')
    expect(schemaMigration).toContain('issuance."consumer_code" = \'PROXY_NODE_RENEWAL.CREATE\'')
    expect(schemaMigration).toContain('rule."rule_code" = \'PROXY_NODE_RENEWAL_NO\'')
    expect(schemaMigration).toContain('CREATE FUNCTION "enforce_proxy_node_renewal_transition"()')
    expect(schemaMigration).toContain('(OLD."status" = \'PENDING_PAYMENT_CODE\' AND NEW."status" IN (\'PENDING\', \'WITHDRAWN\'))')
    expect(schemaMigration).toContain('(OLD."status" = \'PENDING\' AND NEW."status" IN (\'COMPLETED\', \'REJECTED\', \'WITHDRAWN\'))')
    expect(schemaMigration).toContain('(OLD."status" = \'COMPLETED\' AND NEW."status" = \'VOIDED\')')
    expect(schemaMigration).toContain('proxy_node_renewal_requests_qr_identity_check')
    expect(schemaMigration).toContain('NEW."version" <> OLD."version" + 1')
    expect(schemaMigration).toContain('proxy_node_renewal_requests_void_identity_check')
  })

  it('seeds numbering, fund source, permissions and media purposes atomically', () => {
    expect(schemaMigration).toContain('\'PROXY_NODE_RENEWAL_NO\'')
    expect(schemaMigration).toContain('\'3023cc7cf32ac958984fa07bcd422818fbd1542f9946cc499e83e3c67974ed94\'')
    expect(schemaMigration).toContain(", 'FIXED', 'SP', NULL, NULL, NULL, NULL, NULL)")
    expect(schemaMigration).toContain('\'PROXY_NODE_RENEWAL\'')
    expect(schemaMigration).toContain('posting_type."code" = \'NETWORK_IP_VPN_FEE\'')
    expect(schemaMigration).toContain('fund_posting_batches_proxy_node_renewal_shape_check')
    expect(schemaMigration).toContain('\'PROXY_NODE_RENEWAL.PAY\'')
    expect(schemaMigration).toContain('\'PROXY_NODE_RENEWAL.VOID\'')
    for (const code of PERMISSION_CODES) {
      expect(schemaMigration).toContain(`'${code}'`)
    }
    expect(schemaMigration).toContain('role."code" = \'operations_staff\'')
    expect(schemaMigration).toContain('role."code" = \'finance_staff\'')
    expect(schemaMigration).toContain('\'PROXY_NODE_RENEWAL_PAYMENT_QR\'')
    expect(schemaMigration).toContain('\'PROXY_NODE_RENEWAL_PAYMENT_PROOF\'')
    expect(schemaMigration).toContain('CREATE CONSTRAINT TRIGGER "proxy_node_renewal_requests_qr_reference_trigger"')
    expect(schemaMigration).toContain('CREATE CONSTRAINT TRIGGER "proxy_node_renewal_requests_proof_reference_trigger"')
  })

  it('pre-creates the three notification channels disabled with a self check', () => {
    for (const eventType of [
      'PROXY_NODE_RENEWAL_PENDING',
      'PROXY_NODE_RENEWAL_PAYMENT_CODE_REQUIRED',
      'PROXY_NODE_RENEWAL_COMPLETED',
    ]) {
      expect(notificationMigration).toContain(`'${eventType}'`)
    }
    expect(notificationMigration).toContain('channel_count <> 6')
    expect(notificationMigration).toContain('enabled')
    expect(notificationMigration).toContain('false')
  })
})
