import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const serverRoot = resolve(__dirname, '../../..')
const schema = readFileSync(resolve(serverRoot, 'prisma/schema.prisma'), 'utf8')
const targetMigration = readFileSync(
  resolve(serverRoot, 'prisma/migrations/20261129100000_sales_performance_targets/migration.sql'),
  'utf8',
)
const announcementMigration = readFileSync(
  resolve(serverRoot, 'prisma/migrations/20261129110000_announcements/migration.sql'),
  'utf8',
)
const communityMigration = readFileSync(
  resolve(serverRoot, 'prisma/migrations/20261129120000_community_posts/migration.sql'),
  'utf8',
)
const teamReadMigration = readFileSync(
  resolve(serverRoot, 'prisma/migrations/20261129130000_sales_performance_team_read/migration.sql'),
  'utf8',
)
const targetNoticeMigration = readFileSync(
  resolve(serverRoot, 'prisma/migrations/20261130100000_sales_performance_target_notices/migration.sql'),
  'utf8',
)
const permissionConstants = readFileSync(
  resolve(serverRoot, 'src/modules/access-control/permission.constants.ts'),
  'utf8',
)
const seedDataset = readFileSync(
  resolve(serverRoot, 'src/cli/seed/seed.dataset.ts'),
  'utf8',
)

function modelBlock(name: string): string {
  const match = schema.match(new RegExp(`model ${name} \\{[\\s\\S]*?\\n\\}`, 'u'))
  if (match === null) throw new Error(`model ${name} missing`)
  return match[0]
}

describe('首页六区块数据结构', () => {
  it('keeps the performance target model, enums and audit event in the schema', () => {
    const target = modelBlock('SalesPerformanceTarget')
    expect(target).toContain('@map("sales_performance_targets")')
    expect(target).toContain('@db.Decimal(30, 2)')
    expect(target).toContain('sales_performance_targets_user_period_key')
    expect(target).toContain('sales_performance_targets_period_user_idx')
    expect(schema).toContain('enum SalesPerformanceTargetPeriodType')
    expect(schema).toContain('SALES_PERFORMANCE_TARGET_UPDATED')
  })

  it('keeps the admin target notice model in the schema', () => {
    const notice = modelBlock('SalesPerformanceTargetNotice')
    expect(notice).toContain('@map("sales_performance_target_notices")')
    expect(notice).toContain('@db.JsonB')
    expect(notice).toContain('changedByUserId')
    expect(notice).toContain('acknowledgedAt')
  })

  it('keeps the announcement model and theme enum in the schema', () => {
    const announcement = modelBlock('Announcement')
    expect(announcement).toContain('@map("announcements")')
    expect(announcement).toContain('@db.VarChar(2048)')
    expect(announcement).toContain('announcements_active_sort_idx')
    expect(schema).toContain('enum AnnouncementTheme')
    expect(schema).toContain('ANNOUNCEMENT_CREATED')
    expect(schema).toContain('ANNOUNCEMENT_DELETED')
  })

  it('keeps community post state and moderation columns in the schema', () => {
    const post = modelBlock('CommunityPost')
    expect(post).toContain('@map("community_posts")')
    expect(post).toContain('hiddenByUserId')
    expect(post).toContain('deletedByUserId')
    expect(post).toContain('community_posts_status_published_idx')
    expect(schema).toContain('enum CommunityPostStatus')
    expect(schema).toContain('COMMUNITY_POST_CREATED')
    expect(schema).toContain('COMMUNITY_POST_RESTORED')
  })

  it('creates tables, constraints, permissions and self-checks in migrations', () => {
    expect(targetMigration).toContain('CREATE TABLE "sales_performance_targets"')
    expect(targetMigration).toContain('"sales_performance_targets_user_period_key"')
    expect(targetMigration).toContain('"sales_performance_targets_amount_check"')
    expect(targetMigration).toContain("'00000000-0000-4000-8000-000000002450'")
    expect(targetMigration).toContain("'00000000-0000-4000-8000-000000002451'")
    expect(targetMigration).toContain("role.\"code\" IN (")
    expect(targetMigration).toContain('MigrationSelfCheck')
    expect(targetMigration).toContain('namespace_entry.nspname = current_schema()')

    expect(announcementMigration).toContain('CREATE TABLE "announcements"')
    expect(announcementMigration).toContain('"announcements_window_check"')
    expect(announcementMigration).toContain("'00000000-0000-4000-8000-000000002452'")
    expect(announcementMigration).toContain('announcements:manage')
    expect(announcementMigration).toContain('namespace_entry.nspname = current_schema()')

    expect(communityMigration).toContain('CREATE TABLE "community_posts"')
    expect(communityMigration).toContain('"community_posts_state_check"')
    expect(communityMigration).toContain("'00000000-0000-4000-8000-000000002453'")
    expect(communityMigration).toContain('community:manage')
    expect(communityMigration).toContain('namespace_entry.nspname = current_schema()')

    expect(teamReadMigration).toContain("'00000000-0000-4000-8000-000000002454'")
    expect(teamReadMigration).toContain('sales-performance:read-team')
    expect(teamReadMigration).toContain('MigrationSelfCheck')

    expect(targetNoticeMigration).toContain('CREATE TABLE "sales_performance_target_notices"')
    expect(targetNoticeMigration).toContain('"sales_performance_target_notices_version_check"')
    expect(targetNoticeMigration).toContain('"sales_performance_target_notices_changes_check"')
    expect(targetNoticeMigration).toContain('MigrationSelfCheck')
    expect(targetNoticeMigration).toContain('namespace_entry.nspname = current_schema()')
  })

  it('registers permissions in the catalog and sales read grants in the seed', () => {
    expect(permissionConstants).toContain("'sales-performance:read'")
    expect(permissionConstants).toContain("'sales-performance:manage'")
    expect(permissionConstants).toContain("'sales-performance:read-team'")
    expect(permissionConstants).toContain("'announcements:manage'")
    expect(permissionConstants).toContain("'community:manage'")
    expect(seedDataset).toContain("'sales-performance:read'")
    expect(seedDataset).toMatch(/code: 'operations_staff'[\s\S]*?'sales-performance:read'/u)
    expect(seedDataset).toMatch(/code: 'finance_staff'[\s\S]*?'sales-performance:read-team'/u)
    expect(seedDataset).toMatch(/code: 'purchasing_staff'[\s\S]*?'sales-performance:read'/u)
    expect(seedDataset).toMatch(/code: 'purchasing_staff'[\s\S]*?'sales-performance:read-team'/u)
    // 只给采运、财务两条内置角色 seed；运营角色不授予团队汇总。
    expect(seedDataset.match(/'sales-performance:read-team'/gu)).toHaveLength(2)
  })
})
