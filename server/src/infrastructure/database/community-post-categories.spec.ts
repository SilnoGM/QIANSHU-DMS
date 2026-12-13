import { readFileSync, readdirSync } from 'node:fs'
import { resolve } from 'node:path'

const serverRoot = resolve(__dirname, '../../..')
const migrationsRoot = resolve(serverRoot, 'prisma/migrations')
const migrationDirectory = '20261213140000_community_post_categories'

describe('community post categories migration', () => {
  it('recreates the enum with the new values and maps deal wins to experience', () => {
    const migrationDirectories = readdirSync(migrationsRoot, { withFileTypes: true })
      .filter(entry =>
        entry.isDirectory() && entry.name.includes('community_post_categories'))
      .map(entry => entry.name)
      .sort()
    expect(migrationDirectories).toEqual([migrationDirectory])

    const migration = readFileSync(
      resolve(migrationsRoot, migrationDirectory, 'migration.sql'),
      'utf8',
    )
    expect(migration.trimStart()).toMatch(/^BEGIN;/u)
    expect(migration.trimEnd()).toMatch(/COMMIT;$/u)
    expect(migration).toContain("'INDUSTRY_NEWS'")
    expect(migration).toContain("'EXPERIENCE'")
    expect(migration).toContain("'TIPS'")
    expect(migration).toContain("'CHATTER'")
    expect(migration).toContain("WHEN 'DEAL_WIN' THEN 'EXPERIENCE'")
    expect(migration).toContain('community post category invariant mismatch')
    expect(migration).not.toMatch(/\bTRUNCATE\b/iu)
  })
})
