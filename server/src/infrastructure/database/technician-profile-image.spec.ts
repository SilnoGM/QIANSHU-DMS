import { readFileSync, readdirSync } from 'node:fs'
import { resolve } from 'node:path'

const serverRoot = resolve(__dirname, '../../..')
const migrationsRoot = resolve(serverRoot, 'prisma/migrations')
const migrationDirectory = '20261213110000_technician_profile_image'

describe('technician profile image migration', () => {
  it('adds the optional media reference and extends the media reference trigger', () => {
    const migrationDirectories = readdirSync(migrationsRoot, { withFileTypes: true })
      .filter(entry =>
        entry.isDirectory() && entry.name.includes('technician_profile_image'))
      .map(entry => entry.name)
      .sort()
    expect(migrationDirectories).toEqual([migrationDirectory])

    const migration = readFileSync(
      resolve(migrationsRoot, migrationDirectory, 'migration.sql'),
      'utf8',
    )
    expect(migration.trimStart()).toMatch(/^BEGIN;/u)
    expect(migration.trimEnd()).toMatch(/COMMIT;$/u)

    expect(migration).toContain('profile_image_media_asset_id')
    expect(migration).toContain('technician_contacts_profile_image_media_asset_id_key')
    expect(migration).toContain('technician_contacts_profile_image_media_asset_id_fkey')
    expect(migration).toContain("'TECHNICIAN_PROFILE_IMAGE'")
    expect(migration).toContain('technician_contacts_profile_image_reference_trigger')
    expect(migration).toContain('FROM technician_contacts reference WHERE reference.profile_image_media_asset_id = reference_asset_id')
    expect(migration).toContain("upload_purpose = 'TECHNICIAN_PROFILE_IMAGE'")
    expect(migration).not.toMatch(/\b(?:DROP TABLE|DROP COLUMN|TRUNCATE)\b/iu)
  })
})
