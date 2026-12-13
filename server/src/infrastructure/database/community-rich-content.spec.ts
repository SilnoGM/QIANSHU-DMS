import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const serverRoot = resolve(__dirname, '../../..')
const migrationPath = resolve(
  serverRoot,
  'prisma/migrations/20261213160000_community_post_rich_content/migration.sql',
)

function readMigration(): string {
  return readFileSync(migrationPath, 'utf8')
}

describe('community rich content migration', () => {
  it('adds nullable content_html without touching existing posts', () => {
    const migration = readMigration()
    expect(migration).toContain('ALTER TABLE "community_posts" ADD COLUMN "content_html" TEXT;')
    expect(migration).not.toContain('UPDATE "community_posts"')
  })

  it('adds the community post image reference table and unique asset binding', () => {
    const migration = readMigration()
    expect(migration).toContain('CREATE TABLE "community_post_images"')
    expect(migration).toContain('"community_post_images_media_asset_key"')
    expect(migration).toContain('"community_post_images_post_created_idx"')
    expect(migration).toContain('"community_post_images_media_asset_id_fkey"')
  })

  it('registers the upload purpose and media reference closure', () => {
    const migration = readMigration()
    expect(migration).toContain('COMMUNITY_POST_IMAGE')
    expect(migration).toContain('community_post_images reference')
    expect(migration).toContain('community_post_images_media_reference_trigger')
    expect(migration).toContain('community_post_images_ready_check')
  })
})
