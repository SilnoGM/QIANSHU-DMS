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
    // IN_APP 渠道形状约束要求 allow_sensitive=false，只有 WECOM 可开启。
    expect(migration).toMatch(/'IN_APP',\s*'IN_APP',\s*false,\s*'COMMAND_TARGET',\s*'\{\}'::jsonb,\s*NULL,\s*NULL,\s*false,\s*1/u)
    expect(migration).toMatch(/'WECOM',\s*'APP',\s*false,\s*'COMMAND_TARGET',\s*'\{\}'::jsonb,\s*86400,[\s\S]*?true,\s*1/u)
    // 内容由管理员在事件配置页补充，迁移只建渠道。
    expect(migration).not.toContain('INSERT INTO "notification_event_channel_messages"')
  })
})
