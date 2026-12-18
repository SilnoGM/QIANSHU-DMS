import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const serverRoot = resolve(__dirname, '../../..')
const schema = readFileSync(resolve(serverRoot, 'prisma/schema.prisma'), 'utf8')
const migration = readFileSync(
  resolve(serverRoot, 'prisma/migrations/20261218100000_invoice_auto_review/migration.sql'),
  'utf8',
)

function modelBlock(name: string): string {
  const match = schema.match(new RegExp(`model ${name} \\{[\\s\\S]*?\\n\\}`, 'u'))
  if (match === null) throw new Error(`model ${name} missing`)
  return match[0]
}

describe('开票审核自动托管数据结构', () => {
  it('keeps the settings singleton and per-submission job markers in sync with the schema', () => {
    const settings = modelBlock('InvoiceAutoReviewSettings')
    expect(settings).toContain('@map("invoice_auto_review_settings")')
    expect(settings).toContain('lastScanAt')
    expect(settings).toContain('updatedByUserId')

    const job = modelBlock('InvoiceRequestAutoReviewJob')
    expect(job).toContain('@map("invoice_request_auto_review_jobs")')
    expect(job).toContain('invoiceRequestId')
    expect(job).toContain('requestVersion')
    expect(job).toContain('state            InvoiceAutoReviewJobState')
    expect(job).toContain('leaseExpiresAt')
    expect(job).toContain('nextAttemptAt')
    expect(job).toContain('invoice_request_auto_review_jobs_state_next_idx')
    expect(job).toContain('invoice_request_auto_review_jobs_request_version_key')

    expect(schema).toContain('enum InvoiceAutoReviewJobState')
    expect(schema).toContain('INVOICE_AUTO_REVIEW_SETTING_UPDATED')
    expect(schema).toContain('INVOICE_REQUEST_AUTO_REVIEW_FAILED')
  })

  it('creates the tables, enum, permission, renamed automation actor and self-check in the migration', () => {
    expect(migration).toContain('CREATE TYPE "invoice_auto_review_job_state" AS ENUM')
    expect(migration).toContain('CREATE TABLE "invoice_auto_review_settings"')
    expect(migration).toContain('CREATE TABLE "invoice_request_auto_review_jobs"')
    expect(migration).toContain('"invoice_request_auto_review_jobs_request_version_key" UNIQUE ("invoice_request_id", "request_version")')
    expect(migration).toContain('"invoice_request_auto_review_jobs_state_next_idx"')
    expect(migration).toContain('ON DELETE RESTRICT ON UPDATE RESTRICT')
    expect(migration).toContain("VALUES ('default', false)")

    expect(migration).toContain(
      "'00000000-0000-4000-8000-000000002494',\n  'invoice-requests:auto-review'",
    )
    expect(migration).toContain('AND permission."code" = \'invoice-requests:auto-review\'')
    expect(migration).toContain("'00000000-0000-4000-8000-000000002449'")
    expect(migration).toContain("'dms-system-automation'")
    expect(migration).toContain("'DMS系统托管'")
    expect(migration).not.toContain('purchase_review_automation')
    expect(migration).toContain('MigrationSelfCheck')
  })

  it('registers the new permission in the management catalog', () => {
    const constants = readFileSync(
      resolve(serverRoot, 'src/modules/access-control/permission.constants.ts'),
      'utf8',
    )
    expect(constants).toContain("'invoice-requests:auto-review'")
  })
})
