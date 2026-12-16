import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const serverRoot = resolve(__dirname, '../../..')
const schema = readFileSync(resolve(serverRoot, 'prisma/schema.prisma'), 'utf8')
const migration = readFileSync(
  resolve(serverRoot, 'prisma/migrations/20261216120000_machine_viewing_remark_and_photos/migration.sql'),
  'utf8',
)

function modelBlock(name: string): string {
  const match = schema.match(new RegExp(`model ${name} \\{[\\s\\S]*?\\n\\}`, 'u'))
  if (match === null) throw new Error(`model ${name} missing`)
  return match[0]
}

describe('machine viewing remark and photos database contract', () => {
  it('adds the optional remark column with bounded shape on the appointment model', () => {
    const model = modelBlock('MachineViewingAppointment')
    expect(model).toMatch(/^\s*remark\s+String\?\s+@db\.VarChar\(100\)/mu)
    expect(model).toContain('photos            MachineViewingPhoto[]')
    expect(migration).toContain('ADD COLUMN "remark" VARCHAR(100)')
    expect(migration).toContain('"machine_viewing_appointments_remark_shape_check"')
    expect(migration).toContain('length("remark") BETWEEN 1 AND 100')
  })

  it('creates the photo table with source and rendered media asset references', () => {
    const model = modelBlock('MachineViewingPhoto')
    for (const field of [
      'appointmentId',
      'sourceMediaAssetId',
      'renderedMediaAssetId',
      'canTestRun',
      'sortOrder',
    ]) {
      expect(model).toMatch(new RegExp(`^\\s*${field}\\s`, 'mu'))
    }
    expect(model).toContain('machine_viewing_photos_source_asset_key')
    expect(model).toContain('machine_viewing_photos_rendered_asset_key')
    expect(model).toContain('machine_viewing_photos_appointment_sort_idx')
    expect(model).toContain('@@map("machine_viewing_photos")')

    expect(migration).toContain('CREATE TABLE "machine_viewing_photos"')
    expect(migration).toContain('"machine_viewing_photos_source_media_asset_id_fkey"')
    expect(migration).toContain('"machine_viewing_photos_rendered_media_asset_id_fkey"')
    expect(migration).toContain('"machine_viewing_photos_sort_order_check"')
    expect(migration).toContain('CHECK ("sort_order" BETWEEN 0 AND 2)')
  })

  it('registers both dedicated upload purposes and media reference closure', () => {
    expect(migration).toContain("'MACHINE_VIEWING_PHOTO_SOURCE'")
    expect(migration).toContain("'MACHINE_VIEWING_PHOTO'")
    expect(migration).toContain('FROM machine_viewing_photos reference WHERE reference.source_media_asset_id = reference_asset_id OR reference.rendered_media_asset_id = reference_asset_id')
    expect(migration).toContain('CREATE CONSTRAINT TRIGGER "machine_viewing_photos_source_reference_trigger"')
    expect(migration).toContain('CREATE CONSTRAINT TRIGGER "machine_viewing_photos_rendered_reference_trigger"')
    expect(migration).toContain('machine_viewing_photos_source_ready_check')
    expect(migration).toContain('machine_viewing_photos_rendered_ready_check')
    expect(migration).toContain('TG_ARGV')
  })
})
