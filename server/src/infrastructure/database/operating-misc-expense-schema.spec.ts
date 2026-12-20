import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const serverRoot = resolve(__dirname, '../../..')
const schema = readFileSync(resolve(serverRoot, 'prisma/schema.prisma'), 'utf8')
const enumsMigration = readFileSync(
  resolve(serverRoot, 'prisma/migrations/20261217110000_operating_misc_expense_enums/migration.sql'),
  'utf8',
)
const schemaMigration = readFileSync(
  resolve(serverRoot, 'prisma/migrations/20261217111000_operating_misc_expense_schema/migration.sql'),
  'utf8',
)
const notificationMigration = readFileSync(
  resolve(serverRoot, 'prisma/migrations/20261217112000_operating_misc_expense_notification/migration.sql'),
  'utf8',
)
const dmsMaintenanceEnumsMigration = readFileSync(
  resolve(serverRoot, 'prisma/migrations/20261220100000_operating_misc_expense_dms_maintenance_enums/migration.sql'),
  'utf8',
)
const dmsMaintenanceSchemaMigration = readFileSync(
  resolve(serverRoot, 'prisma/migrations/20261220101000_operating_misc_expense_dms_maintenance_schema/migration.sql'),
  'utf8',
)

const PERMISSION_CODES = [
  'operating-misc-expenses:read',
  'operating-misc-expenses:create',
  'operating-misc-expenses:void',
] as const

const CATEGORIES = [
  'AD_ACCOUNT_OPENING',
  'ACCOUNT_PAGE_BM_LINE',
  'UNBAN_CERTIFICATION',
  'REPAIR',
  'RENT_PROPERTY',
  'UTILITY_AIRCON_HEAT',
  'OFFICE_DRINKING_WATER',
  'PUBLIC_VPN',
  'TAIWAN_ACCOUNT_TRANSFER',
  'MACHINE_VIEWING_SHARED',
  'DMS_DEVELOPMENT_MAINTENANCE',
  'OTHER',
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

describe('operating misc expense database contract', () => {
  it('declares the category, mode, status enums, fund source kind and audit events', () => {
    const category = enumBlock('OperatingMiscExpenseCategory')
    for (const value of CATEGORIES) expect(category).toContain(value)
    expect(category).toContain('@@map("operating_misc_expense_category")')
    const mode = enumBlock('OperatingMiscExpenseSettlementMode')
    for (const value of ['USER_COMPANY_SHARE', 'COMPANY_FULL', 'USER_FULL']) expect(mode).toContain(value)
    expect(mode).toContain('@@map("operating_misc_expense_settlement_mode")')
    const status = enumBlock('OperatingMiscExpenseStatus')
    for (const value of ['POSTED', 'VOIDED']) expect(status).toContain(value)
    expect(enumBlock('FundPostingSourceKind')).toContain('OPERATING_MISC_EXPENSE')
    for (const eventType of ['OPERATING_MISC_EXPENSE_POSTED', 'OPERATING_MISC_EXPENSE_VOIDED']) {
      expect(enumBlock('AuditEventType')).toContain(eventType)
      expect(enumsMigration).toContain(`ADD VALUE IF NOT EXISTS '${eventType}'`)
    }
    expect(enumsMigration).toContain('ADD VALUE IF NOT EXISTS \'OPERATING_MISC_EXPENSE\'')
  })

  it('keeps immutable expense facts and per-user postings on the models', () => {
    const expense = modelBlock('OperatingMiscExpense')
    for (const field of [
      'expenseNo',
      'numberingIssuanceId',
      'category',
      'settlementMode',
      'totalAmountCny',
      'remark',
      'paymentProofMediaAssetId',
      'status',
      'submittedByUserId',
      'voidedByUserId',
      'voidReason',
      'requestKeyHash',
      'requestFingerprintHash',
      'version',
    ]) {
      expect(expense).toContain(field)
    }
    expect(expense).toContain('@@map("operating_misc_expenses")')
    const posting = modelBlock('OperatingMiscExpensePosting')
    for (const field of ['expenseId', 'userId', 'amount', 'sortOrder', 'fundPostingBatchId', 'fundReversalBatchId']) {
      expect(posting).toContain(field)
    }
    expect(posting).toContain('@@map("operating_misc_expense_postings")')
  })

  it('creates both tables with category-mode, status, media and posting shape constraints', () => {
    expect(schemaMigration).toContain('CREATE TYPE "operating_misc_expense_category" AS ENUM')
    expect(schemaMigration).toContain('CREATE TYPE "operating_misc_expense_settlement_mode" AS ENUM')
    expect(schemaMigration).toContain('CREATE TYPE "operating_misc_expense_status" AS ENUM')
    expect(schemaMigration).toContain('CREATE TABLE "operating_misc_expenses"')
    expect(schemaMigration).toContain('CREATE TABLE "operating_misc_expense_postings"')
    for (const constraint of [
      'operating_misc_expenses_category_mode_shape_check',
      'operating_misc_expenses_void_shape_check',
      'operating_misc_expenses_total_amount_check',
      'operating_misc_expense_postings_amount_check',
      'operating_misc_expense_postings_sort_order_check',
    ]) {
      expect(schemaMigration).toContain(constraint)
    }
    expect(schemaMigration).toContain('"category" = \'OTHER\'')
    expect(schemaMigration).toContain('"settlement_mode" = \'COMPANY_FULL\'')
    expect(schemaMigration).toContain('enforce_operating_misc_expense_postings')
    expect(schemaMigration).toContain('CREATE CONSTRAINT TRIGGER "operating_misc_expenses_postings_shape_trigger"')
    expect(schemaMigration).toContain('CREATE CONSTRAINT TRIGGER "operating_misc_expense_postings_shape_trigger"')
    expect(schemaMigration).not.toMatch(/INSERT INTO "operating_misc_expenses"/u)
  })

  it('closes number identity, immutability and one-way void transitions in the database', () => {
    expect(schemaMigration).toContain('CREATE FUNCTION "enforce_operating_misc_expense_number_identity"()')
    expect(schemaMigration).toContain('issuance."consumer_code" = \'OPERATING_MISC_EXPENSE.CREATE\'')
    expect(schemaMigration).toContain('rule."rule_code" = \'OPERATING_MISC_EXPENSE_NO\'')
    expect(schemaMigration).toContain('CREATE FUNCTION "enforce_operating_misc_expense_transition"()')
    expect(schemaMigration).toContain('(OLD."status" = \'POSTED\' AND NEW."status" = \'VOIDED\')')
    expect(schemaMigration).toContain('NEW."version" <> OLD."version" + 1')
    expect(schemaMigration).toContain('CREATE FUNCTION "enforce_operating_misc_expense_posting_transition"()')
    expect(schemaMigration).toContain('operating_misc_expense_postings_immutable_check')
  })

  it('seeds numbering, posting types, permissions and media purposes atomically', () => {
    expect(schemaMigration).toContain('\'OPERATING_MISC_EXPENSE_NO\'')
    expect(schemaMigration).toContain('\'fe88017d09f3cf0906fd0b52ebc422125cf2960d130a59cf90c0c25efa47f745\'')
    expect(schemaMigration).toContain(", 'FIXED', 'MISC', NULL, NULL, NULL, NULL, NULL)")
    expect(schemaMigration).toContain('\'OPERATING_MISC_EXPENSE\'')
    for (const code of ['OPERATING_MISC_SHARE', 'OPERATING_MISC_COMPANY_FULL', 'OPERATING_MISC_USER_FULL']) {
      expect(schemaMigration).toContain(`'${code}'`)
    }
    for (const consumer of [
      'OPERATING_MISC_EXPENSE.PAY_SHARE',
      'OPERATING_MISC_EXPENSE.PAY_COMPANY_FULL',
      'OPERATING_MISC_EXPENSE.PAY_USER_FULL',
      'OPERATING_MISC_EXPENSE.VOID_SHARE',
      'OPERATING_MISC_EXPENSE.VOID_COMPANY_FULL',
      'OPERATING_MISC_EXPENSE.VOID_USER_FULL',
    ]) {
      expect(schemaMigration).toContain(`'${consumer}'`)
    }
    expect(schemaMigration).toContain('fund_posting_batches_operating_misc_expense_shape_check')
    for (const code of PERMISSION_CODES) {
      expect(schemaMigration).toContain(`'${code}'`)
    }
    expect(schemaMigration).toContain('role."code" = \'finance_staff\'')
    expect(schemaMigration).toContain('\'OPERATING_MISC_EXPENSE_PAYMENT_PROOF\'')
    expect(schemaMigration).toContain('CREATE CONSTRAINT TRIGGER "operating_misc_expenses_proof_reference_trigger"')
  })

  it('adds the DMS development & maintenance category as company-full only', () => {
    expect(dmsMaintenanceEnumsMigration).toContain(
      'ALTER TYPE "operating_misc_expense_category" ADD VALUE IF NOT EXISTS \'DMS_DEVELOPMENT_MAINTENANCE\'',
    )
    expect(dmsMaintenanceSchemaMigration).toContain(
      'DROP CONSTRAINT "operating_misc_expenses_category_mode_shape_check"',
    )
    expect(dmsMaintenanceSchemaMigration).toMatch(
      /"category" IN \([\s\S]*?'DMS_DEVELOPMENT_MAINTENANCE'[\s\S]*?\)\s+AND "settlement_mode" = 'COMPANY_FULL'/u,
    )
    expect(dmsMaintenanceSchemaMigration).not.toMatch(/INSERT INTO "operating_misc_expenses"/u)
  })

  it('pre-creates two notification events disabled with a self check', () => {
    for (const eventType of [
      'OPERATING_MISC_EXPENSE_POSTED',
      'OPERATING_MISC_EXPENSE_VOIDED',
    ]) {
      expect(notificationMigration).toContain(`'${eventType}'`)
    }
    expect(notificationMigration).toContain('channel_count <> 4')
    expect(notificationMigration).toContain('false')
  })
})
