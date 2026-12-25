import { readFileSync, readdirSync } from 'node:fs'
import { resolve } from 'node:path'

import {
  MANAGEMENT_PERMISSION_CODES,
  OPERATING_MISC_EXPENSE_PERMISSION_CODES,
} from '../../modules/access-control/permission.constants'
import { OPERATING_MISC_EXPENSE_PERMISSION_CODES as CONTRACT_PERMISSION_CODES } from '../../modules/operating-misc-expenses/operating-misc-expense.contract'
import { SEED_ROLES } from '../../cli/seed/seed.dataset'

const serverRoot = resolve(__dirname, '../../..')
const migrationsRoot = resolve(serverRoot, 'prisma/migrations')
const migrationDirectory = '20261225110000_operating_misc_read_self_permission'
const permissionId = '00000000-0000-4000-8000-000000002495'

describe('operating misc read-self permission migration', () => {
  it('keeps the read-self code in the permission catalog and contract', () => {
    expect(OPERATING_MISC_EXPENSE_PERMISSION_CODES).toEqual([
      'operating-misc-expenses:read',
      'operating-misc-expenses:read-self',
      'operating-misc-expenses:create',
      'operating-misc-expenses:void',
    ])
    expect(CONTRACT_PERMISSION_CODES).toEqual(OPERATING_MISC_EXPENSE_PERMISSION_CODES)
    expect(MANAGEMENT_PERMISSION_CODES).toEqual(
      expect.arrayContaining(['operating-misc-expenses:read-self']),
    )
  })

  it('grants the permission to operations staff and system admin but not finance', () => {
    const operations = SEED_ROLES.find(role => role.code === 'operations_staff')
    const finance = SEED_ROLES.find(role => role.code === 'finance_staff')
    expect(operations?.permissionCodes).toContain('operating-misc-expenses:read-self')
    expect(operations?.permissionCodes).not.toContain('operating-misc-expenses:read')
    expect(finance?.permissionCodes).toContain('operating-misc-expenses:read')
    expect(finance?.permissionCodes).not.toContain('operating-misc-expenses:read-self')
  })

  it('seeds only the permission catalog and role grants with invariants', () => {
    const migrationDirectories = readdirSync(migrationsRoot, { withFileTypes: true })
      .filter(entry =>
        entry.isDirectory() && entry.name.includes('operating_misc_read_self_permission'))
      .map(entry => entry.name)
      .sort()
    expect(migrationDirectories).toEqual([migrationDirectory])

    const migration = readFileSync(
      resolve(migrationsRoot, migrationDirectory, 'migration.sql'),
      'utf8',
    )
    expect(migration.trimStart()).toMatch(/^BEGIN;/u)
    expect(migration.trimEnd()).toMatch(/COMMIT;$/u)
    expect(migration).toMatch(
      new RegExp(
        `'${permissionId}',\\s*'operating-misc-expenses:read-self',\\s*'运营杂费：查看本人分摊',\\s*'查看本人在运营杂费中的分摊金额与类别汇总，仅用于日常运营报表本人口径。',\\s*false`,
        'u',
      ),
    )
    expect(migration).toContain("'system_admin'")
    expect(migration).toContain("'operations_staff'")
    expect(migration).toContain("role.\"code\" = 'finance_staff'")
    expect(migration).toContain(
      'operating misc read-self permission migration invariant mismatch: permission catalog',
    )
    expect(migration).toContain(
      'operating misc read-self permission migration invariant mismatch: role grants',
    )
    expect(migration).toContain(
      'operating misc read-self permission migration invariant mismatch: finance grant',
    )
    expect(migration).not.toMatch(/\b(?:CREATE|ALTER|DROP)\s+(?:TABLE|TYPE)\b/iu)
  })
})
