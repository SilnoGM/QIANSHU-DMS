import { readFileSync, readdirSync } from 'node:fs'
import { resolve } from 'node:path'

const serverRoot = resolve(__dirname, '../../..')
const migrationsRoot = resolve(serverRoot, 'prisma/migrations')
const migrationDirectories = [
  '20261213150000_community_post_updated_audit',
  '20261213151000_community_post_likes_views',
  '20261213152000_community_comments',
  '20261213153000_community_comment_audit',
  '20261213154000_community_post_edited_at',
]

function readMigration(name: string): string {
  return readFileSync(resolve(migrationsRoot, name, 'migration.sql'), 'utf8')
}

describe('community engagement migrations', () => {
  it('registers the audit, likes/views and threaded comments migrations', () => {
    const actual = readdirSync(migrationsRoot, { withFileTypes: true })
      .filter(entry =>
        entry.isDirectory()
        && entry.name.startsWith('2026121315')
        && entry.name.includes('community_'))
      .map(entry => entry.name)
      .sort()
    expect(actual).toEqual([...migrationDirectories].sort())
  })

  it('adds the engagement tables and view counter', () => {
    const migration = readMigration('20261213151000_community_post_likes_views')
    expect(migration).toContain('"view_count" INTEGER NOT NULL DEFAULT 0')
    expect(migration).toContain('"community_post_likes"')
    expect(migration).toContain('"community_post_views"')
    expect(migration).toContain('community_post_likes_pkey')
    expect(migration).toContain('community_post_views_pkey')
  })

  it('adds threaded comments with bounded depth and soft delete shape', () => {
    const migration = readMigration('20261213152000_community_comments')
    expect(migration).toContain('"parent_comment_id"')
    expect(migration).toContain('"root_comment_id"')
    expect(migration).toContain('"depth" BETWEEN 1 AND 5')
    expect(migration).toContain('community_comments_thread_shape_check')
    expect(migration).toContain('community_comments_state_check')
    expect(migration).toContain('community_comments_post_root_created_idx')
  })

  it('adds the three new audit events', () => {
    expect(readMigration('20261213150000_community_post_updated_audit'))
      .toContain('COMMUNITY_POST_UPDATED')
    const commentAudit = readMigration('20261213153000_community_comment_audit')
    expect(commentAudit).toContain('COMMUNITY_COMMENT_CREATED')
    expect(commentAudit).toContain('COMMUNITY_COMMENT_DELETED')
  })
})
