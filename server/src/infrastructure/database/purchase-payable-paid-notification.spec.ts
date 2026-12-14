import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const serverRoot = resolve(__dirname, '../../..')
const migrationPath = resolve(
  serverRoot,
  'prisma/migrations/20261214120000_purchase_payable_paid_notification/migration.sql',
)

describe('purchase payable paid notification migration', () => {
  it('pre-creates the disabled in-app and wecom channels without seeding content', () => {
    const migration = readFileSync(migrationPath, 'utf8')
    expect(migration).toContain(`'PURCHASE_PAYABLE_PAID'`)
    expect(migration).toContain(`'IN_APP'`)
    expect(migration).toContain(`'WECOM'`)
    expect(migration).toContain(`'COMMAND_TARGET'`)
    expect(migration).toContain(
      `'{"enabled":true,"start":"23:00","end":"08:45","timezone":"Asia/Shanghai"}'::jsonb`,
    )
    // 内容由管理员在事件配置页补充，迁移只建渠道。
    expect(migration).not.toContain('INSERT INTO "notification_event_channel_messages"')
  })
})
