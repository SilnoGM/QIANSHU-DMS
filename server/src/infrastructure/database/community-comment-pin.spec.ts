import { readFileSync, readdirSync } from 'node:fs'
import { resolve } from 'node:path'

const serverRoot = resolve(__dirname, '../../..')
const migrationsRoot = resolve(serverRoot, 'prisma/migrations')
const migrationDirectories = [
  '20261221100000_community_comment_pin_enums',
  '20261221101000_community_comment_pin_schema',
]

function readMigration(name: string): string {
  return readFileSync(resolve(migrationsRoot, name, 'migration.sql'), 'utf8')
}

describe('community comment pin migration', () => {
  it('registers the enum and schema migrations in order', () => {
    const actual = readdirSync(migrationsRoot, { withFileTypes: true })
      .filter(entry => entry.isDirectory() && entry.name.includes('community_comment_pin'))
      .map(entry => entry.name)
      .sort()
    expect(actual).toEqual([...migrationDirectories].sort())
  })

  it('adds pin and unpin audit enum values in a separate migration', () => {
    const migration = readMigration(migrationDirectories[0])
    expect(migration).toContain(`ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'COMMUNITY_COMMENT_PINNED'`)
    expect(migration).toContain(`ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'COMMUNITY_COMMENT_UNPINNED'`)
    expect(migration).toContain("pg_type.typnamespace = current_schema()::regnamespace")
    expect(migration).toContain('community comment pin audit events missing')
    expect(migration).not.toContain('pinned_comment_id')
  })

  it('adds one nullable pinned comment reference with unique index and set-null foreign key', () => {
    const migration = readMigration(migrationDirectories[1])
    expect(migration).toContain('ADD COLUMN "pinned_comment_id" UUID')
    expect(migration).toContain('CREATE UNIQUE INDEX "community_posts_pinned_comment_key"')
    expect(migration).toContain('ON "community_posts"("pinned_comment_id")')
    expect(migration).toContain('ADD CONSTRAINT "community_posts_pinned_comment_id_fkey"')
    expect(migration).toContain('REFERENCES "community_comments"("id")')
    expect(migration).toContain('ON DELETE SET NULL ON UPDATE RESTRICT')
    expect(migration).toContain("table_schema = current_schema()")
    expect(migration).toContain('community comment pin schema missing')
  })
})
