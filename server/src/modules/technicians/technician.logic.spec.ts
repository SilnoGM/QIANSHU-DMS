import type { TechnicianCreateDto, TechnicianUpdateDto } from './technician.dto'
import {
  normalizeTechnicianCreate,
  normalizeTechnicianUpdate,
  technicianChangedFields,
  type NormalizedTechnicianInput,
} from './technician.logic'

const COUNTRY_ID = '2e30acdf-7559-5fc2-8e00-c5b069d3df8b'
const PROVINCE_ID = 'ee82c572-f653-51d2-98d4-f11ac5928aa1'
const CITY_ID = '4426a27c-072e-54e6-9ff9-ce4624aa526e'

const CREATE_INPUT: TechnicianCreateDto = {
  kind: 'REPAIR',
  name: '陈志明',
  area: '中国台湾 台湾 台北市',
  areaCountryRegionId: COUNTRY_ID,
  areaProvinceStateId: PROVINCE_ID,
  areaCityId: CITY_ID,
  address: '信义路一段 100 号',
  phone: '0900-000-001',
  lineId: 'demo-repair-01',
  specialties: ['堆高机'],
}

function normalized(): NormalizedTechnicianInput {
  return normalizeTechnicianCreate(CREATE_INPUT)
}

describe('technician region normalization', () => {
  it('strips the country prefix and keeps the province/city display', () => {
    expect(normalized().area).toBe('台湾 台北市')
  })

  it('rejects a partial region path', () => {
    expect(() => normalizeTechnicianCreate({
      ...CREATE_INPUT,
      areaProvinceStateId: undefined,
    } as unknown as TechnicianCreateDto)).toThrow('所在区域必须同时提供国家/地区、省/州与城市')
  })

  it('requires area text when a region is changed', () => {
    const current = normalized()
    const update = {
      areaCountryRegionId: COUNTRY_ID,
      areaProvinceStateId: PROVINCE_ID,
      areaCityId: CITY_ID,
    } satisfies TechnicianUpdateDto
    expect(() => normalizeTechnicianUpdate(current, update))
      .toThrow('修改所在区域时必须同时提供区域显示文本')
  })

  it('tracks region and address changes in audit metadata', () => {
    const current = normalized()
    const next = normalizeTechnicianUpdate(current, {
      area: '台湾 高雄市',
      areaCountryRegionId: COUNTRY_ID,
      areaProvinceStateId: PROVINCE_ID,
      areaCityId: '55555555-5555-4555-8555-555555555555',
      address: '新地址',
    })
    expect(technicianChangedFields(current, next)).toEqual([
      'area',
      'areaCityId',
      'address',
    ])
  })
})

describe('technician profile image normalization', () => {
  const IMAGE_ID = '66666666-6666-4666-8666-666666666666'

  it('defaults to no image on create', () => {
    expect(normalized().profileImageMediaAssetId).toBeNull()
  })

  it('keeps the current image when the update omits the field', () => {
    const current = {
      ...normalized(),
      profileImageMediaAssetId: IMAGE_ID,
    }
    const next = normalizeTechnicianUpdate(current, { name: '陈志明' })
    expect(next.profileImageMediaAssetId).toBe(IMAGE_ID)
  })

  it('clears the image when the update sends null', () => {
    const current = {
      ...normalized(),
      profileImageMediaAssetId: IMAGE_ID,
    }
    const next = normalizeTechnicianUpdate(current, { profileImageMediaAssetId: null })
    expect(next.profileImageMediaAssetId).toBeNull()
    expect(technicianChangedFields(current, next)).toContain('profileImageMediaAssetId')
  })
})

describe('technician star normalization', () => {
  it('defaults to unstarred on create', () => {
    expect(normalized().isStarred).toBe(false)
  })

  it('updates the star flag and records it as a changed field', () => {
    const current = normalized()
    const next = normalizeTechnicianUpdate(current, { isStarred: true })
    expect(next.isStarred).toBe(true)
    expect(technicianChangedFields(current, next)).toEqual(['isStarred'])
  })
})
