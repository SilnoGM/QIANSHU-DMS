import { readFileSync, readdirSync } from 'node:fs'
import { resolve } from 'node:path'

import {
  EXTERNAL_LINK_PERMISSION_CODES,
  MANAGEMENT_PERMISSION_CODES,
  TECHNICIAN_PERMISSION_CODES,
} from '../../modules/access-control/permission.constants'

const serverRoot = resolve(__dirname, '../../..')
const migrationsRoot = resolve(serverRoot, 'prisma/migrations')
const migrationDirectory = '20261211110000_home_directory_schema'

describe('home directory schema migration', () => {
  it('registers the external link and technician permissions in the complete catalog', () => {
    expect([...EXTERNAL_LINK_PERMISSION_CODES]).toEqual(['external-links:manage'])
    expect([...TECHNICIAN_PERMISSION_CODES]).toEqual([
      'technicians:manage-own',
      'technicians:manage-all',
    ])
    expect(MANAGEMENT_PERMISSION_CODES).toEqual(expect.arrayContaining([
      ...EXTERNAL_LINK_PERMISSION_CODES,
      ...TECHNICIAN_PERMISSION_CODES,
    ]))
    expect(new Set(MANAGEMENT_PERMISSION_CODES).size).toBe(MANAGEMENT_PERMISSION_CODES.length)
  })

  it('creates the two additive tables, constraints, audit events and role grants', () => {
    const migrationDirectories = readdirSync(migrationsRoot, { withFileTypes: true })
      .filter(entry =>
        entry.isDirectory() && entry.name.includes('home_directory_schema'))
      .map(entry => entry.name)
      .sort()
    expect(migrationDirectories).toEqual([migrationDirectory])

    const migration = readFileSync(
      resolve(migrationsRoot, migrationDirectory, 'migration.sql'),
      'utf8',
    )
    expect(migration.trimStart()).toMatch(/^BEGIN;/u)
    expect(migration.trimEnd()).toMatch(/COMMIT;$/u)

    expect(migration).toContain('CREATE TYPE "technician_kind" AS ENUM (\'REPAIR\', \'FORKLIFT\')')
    expect(migration).toContain('CREATE TABLE "external_links"')
    expect(migration).toContain('CREATE TABLE "technician_contacts"')
    expect(migration).toContain('external_links_url_check')
    expect(migration).toContain('technician_contacts_phone_check')
    expect(migration).toContain('technician_contacts_specialties_check')

    for (const event of [
      'EXTERNAL_LINK_CREATED',
      'EXTERNAL_LINK_UPDATED',
      'EXTERNAL_LINK_DELETED',
      'TECHNICIAN_CREATED',
      'TECHNICIAN_UPDATED',
      'TECHNICIAN_DELETED',
    ]) {
      expect(migration).toContain(event)
    }

    for (const permission of [
      ['00000000-0000-4000-8000-000000002471', 'external-links:manage', 'true'],
      ['00000000-0000-4000-8000-000000002472', 'technicians:manage-own', 'false'],
      ['00000000-0000-4000-8000-000000002473', 'technicians:manage-all', 'true'],
    ]) {
      expect(migration).toMatch(new RegExp(
        `'${permission[0]}',\\s*'${permission[1]}',[\\s\\S]*?${permission[2]}`,
        'u',
      ))
    }

    // 管理员拿全部三项，运营只拿本人维护；迁移必须对两类授权分别自检。
    expect(migration).toContain('home directory migration invariant mismatch: system admin grants')
    expect(migration).toContain('home directory migration invariant mismatch: operations grant')
    expect(migration).not.toMatch(/\b(?:DROP TABLE|DROP TYPE|TRUNCATE)\b/iu)
  })
})
