import { readFileSync, readdirSync } from 'node:fs'
import { resolve } from 'node:path'

const serverRoot = resolve(__dirname, '../../..')
const migrationsRoot = resolve(serverRoot, 'prisma/migrations')
const migrationDirectory = '20261210110000_finance_staff_sales_order_read'

describe('finance staff sales order read migration', () => {
  it('grants sales-orders:read to the built-in finance role without touching schema', () => {
    const directories = readdirSync(migrationsRoot, { withFileTypes: true })
      .filter(entry =>
        entry.isDirectory() && entry.name.includes('finance_staff_sales_order_read'))
      .map(entry => entry.name)
      .sort()
    expect(directories).toEqual([migrationDirectory])

    const migration = readFileSync(
      resolve(migrationsRoot, migrationDirectory, 'migration.sql'),
      'utf8',
    )
    expect(migration.trimStart()).toMatch(/^BEGIN;/u)
    expect(migration.trimEnd()).toMatch(/COMMIT;$/u)
    expect(migration).toMatch(
      /role\."code" = 'finance_staff'\s+AND permission\."code" = 'sales-orders:read'/u,
    )
    expect(migration).toContain('NOT EXISTS')
    expect(migration).toContain(
      'finance sales order read migration invariant mismatch: permission catalog',
    )
    expect(migration).toContain(
      'finance sales order read migration invariant mismatch: role grants',
    )
    expect(migration).not.toContain('ON CONFLICT DO NOTHING')
    expect(migration).not.toMatch(/\b(?:CREATE|ALTER|DROP)\s+(?:TABLE|TYPE)\b/iu)
  })

  it('seeds the same grant in the built-in finance role dataset', () => {
    const dataset = readFileSync(
      resolve(serverRoot, 'src/cli/seed/seed.dataset.ts'),
      'utf8',
    )
    expect(dataset).toMatch(/code: 'finance_staff'[\s\S]*?'sales-orders:read'/u)
  })
})
