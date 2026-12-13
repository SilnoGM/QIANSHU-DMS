import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const serverRoot = resolve(__dirname, '../../..')
const migrationPath = resolve(
  serverRoot,
  'prisma/migrations/20261213170000_community_post_featured/migration.sql',
)

describe('community post featured migration', () => {
  it('adds the non-null featured flag and list index', () => {
    const migration = readFileSync(migrationPath, 'utf8')
    expect(migration).toContain('ADD COLUMN "is_featured" BOOLEAN NOT NULL DEFAULT false')
    expect(migration).toContain('community_posts_featured_status_published_idx')
  })

  it('registers featured and unfeatured audit events', () => {
    const migration = readFileSync(migrationPath, 'utf8')
    expect(migration).toContain('COMMUNITY_POST_FEATURED')
    expect(migration).toContain('COMMUNITY_POST_UNFEATURED')
  })
})
