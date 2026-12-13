import { readFileSync, readdirSync } from 'node:fs'
import { resolve } from 'node:path'

const serverRoot = resolve(__dirname, '../../..')
const migrationsRoot = resolve(serverRoot, 'prisma/migrations')
const migrationDirectory = '20261213100000_technician_region_address'

describe('technician region address migration', () => {
  it('adds region ids, address and the all-or-none region constraint', () => {
    const migrationDirectories = readdirSync(migrationsRoot, { withFileTypes: true })
      .filter(entry =>
        entry.isDirectory() && entry.name.includes('technician_region_address'))
      .map(entry => entry.name)
      .sort()
    expect(migrationDirectories).toEqual([migrationDirectory])

    const migration = readFileSync(
      resolve(migrationsRoot, migrationDirectory, 'migration.sql'),
      'utf8',
    )
    expect(migration.trimStart()).toMatch(/^BEGIN;/u)
    expect(migration.trimEnd()).toMatch(/COMMIT;$/u)

    for (const column of [
      'area_country_region_id',
      'area_province_state_id',
      'area_city_id',
      'address',
    ]) {
      expect(migration).toContain(column)
    }
    expect(migration).toContain('technician_contacts_region_shape_check')
    expect(migration).toContain('technician_contacts_address_check')
    expect(migration).toContain('technician_contacts_area_country_region_id_fkey')
    expect(migration).toContain('technician_contacts_area_province_state_id_fkey')
    expect(migration).toContain('technician_contacts_area_city_id_fkey')
    expect(migration).toContain('technician_contacts_kind_city_idx')
    expect(migration).toContain('technician region migration invariant mismatch')
    expect(migration).not.toMatch(/\b(?:DROP TABLE|DROP COLUMN|TRUNCATE)\b/iu)
  })
})
