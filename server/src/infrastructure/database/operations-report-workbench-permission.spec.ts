import { readFileSync, readdirSync } from 'node:fs'
import { resolve } from 'node:path'

import {
  MANAGEMENT_PERMISSION_CODES,
  WORKBENCH_ACCESS_PERMISSION_CODES,
} from '../../modules/access-control/permission.constants'

const serverRoot = resolve(__dirname, '../../..')
const migrationsRoot = resolve(serverRoot, 'prisma/migrations')
const migrationDirectory = '20261211100000_operations_report_workbench_permission'
const permissionId = '00000000-0000-4000-8000-000000002470'

describe('operations report workbench permission migration', () => {
  it('adds the operations report admission code to the workbench access boundary', () => {
    expect(WORKBENCH_ACCESS_PERMISSION_CODES).toEqual(expect.arrayContaining([
      'workbench:operations-report',
    ]))
    expect(MANAGEMENT_PERMISSION_CODES).toEqual(
      expect.arrayContaining(['workbench:operations-report']),
    )
  })

  it('seeds the delegable permission and grants it to the four built-in roles', () => {
    const migrationDirectories = readdirSync(migrationsRoot, { withFileTypes: true })
      .filter(entry =>
        entry.isDirectory() && entry.name.includes('operations_report_workbench_permission'))
      .map(entry => entry.name)
      .sort()
    expect(migrationDirectories).toEqual([migrationDirectory])

    const migration = readFileSync(
      resolve(migrationsRoot, migrationDirectory, 'migration.sql'),
      'utf8',
    )
    expect(migration.trimStart()).toMatch(/^BEGIN;/u)
    expect(migration.trimEnd()).toMatch(/COMMIT;$/u)

    // 运营报表准入码必须可委派，否则无法授予运营、财务与采运三个业务角色。
    expect(migration).toMatch(
      new RegExp(
        `'${permissionId}',\\s*'workbench:operations-report',\\s*'进入千树运营报表',\\s*'顶级导航准入：可见并进入千树运营报表-个人首页',\\s*false`,
        'u',
      ),
    )

    for (const roleCode of [
      'system_admin',
      'operations_staff',
      'finance_staff',
      'purchasing_staff',
    ]) {
      expect(migration).toContain(`'${roleCode}'`)
    }

    expect(migration).toContain(
      'operations report workbench permission migration invariant mismatch: permission catalog',
    )
    expect(migration).toContain(
      'operations report workbench permission migration invariant mismatch: role grants',
    )
    expect(migration).not.toMatch(/\b(?:CREATE|ALTER|DROP)\s+(?:TABLE|TYPE)\b/iu)
  })
})
