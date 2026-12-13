import type { TechnicianCreateDto, TechnicianUpdateDto } from './technician.dto'

export interface NormalizedTechnicianInput {
  readonly name: string
  readonly area: string
  readonly areaCountryRegionId: string | null
  readonly areaProvinceStateId: string | null
  readonly areaCityId: string | null
  readonly address: string | null
  readonly phone: string
  readonly lineId: string | null
  readonly specialties: string[]
  readonly isStarred: boolean
  readonly profileImageMediaAssetId: string | null
}

export class TechnicianValidationError extends Error {
  readonly code = 'TECHNICIAN_INVALID'

  constructor(message: string) {
    super(message)
    this.name = 'TechnicianValidationError'
  }
}

function normalizeText(value: unknown, field: string, min: number, max: number): string {
  if (typeof value !== 'string') {
    throw new TechnicianValidationError(`${field}必须是字符串`)
  }
  const trimmed = value.trim()
  const length = [...trimmed].length
  if (length < min || length > max) {
    throw new TechnicianValidationError(`${field}长度必须在 ${min} 到 ${max} 个字符之间`)
  }
  return trimmed
}

/** 只保存「省/州 + 城市」；历史或外部输入带国家前缀时统一剥离。 */
function normalizeArea(value: unknown): string {
  const trimmed = normalizeText(value, '所在区域', 1, 60)
  const withoutCountry = trimmed.replace(/^中国台湾(?:省)?[\s/·-]*/u, '').trim()
  if (withoutCountry === '' || [...withoutCountry].length > 40) {
    throw new TechnicianValidationError('所在区域必须包含省/州与城市，且最多 40 个字符')
  }
  return withoutCountry
}

function normalizeAddress(value: unknown): string | null {
  if (value === undefined || value === null) {
    return null
  }
  const trimmed = normalizeText(value, '详细地址', 1, 200)
  return trimmed === '' ? null : trimmed
}

function normalizePhone(value: unknown): string {
  const phone = normalizeText(value, '电话', 6, 24)
  if (!/^[0-9+() -]+$/u.test(phone) || (phone.match(/\d/gu) ?? []).length < 6) {
    throw new TechnicianValidationError('电话只能包含数字、空格、加号、括号与连字符，且至少 6 位数字')
  }
  return phone
}

function normalizeLineId(value: unknown): string | null {
  if (value === undefined || value === null) {
    return null
  }
  const trimmed = normalizeText(value, 'LINE ID', 1, 40)
  return trimmed === '' ? null : trimmed
}

function normalizeSpecialties(value: unknown): string[] {
  if (value === undefined || value === null) {
    return []
  }
  if (!Array.isArray(value)) {
    throw new TechnicianValidationError('专长必须是字符串数组')
  }
  if (value.length > 6) {
    throw new TechnicianValidationError('专长最多填写 6 项')
  }
  const unique: string[] = []
  for (const item of value) {
    if (typeof item !== 'string') {
      throw new TechnicianValidationError('专长必须是字符串数组')
    }
    const trimmed = item.trim()
    if (trimmed === '') {
      continue
    }
    if ([...trimmed].length > 30) {
      throw new TechnicianValidationError('单个专长最多 30 个字符')
    }
    if (!unique.includes(trimmed)) {
      unique.push(trimmed)
    }
  }
  return unique
}

interface RegionTrio {
  readonly areaCountryRegionId: string | null
  readonly areaProvinceStateId: string | null
  readonly areaCityId: string | null
}

function normalizeRegionId(value: unknown, field: string): string {
  if (typeof value !== 'string' || value.trim() === '') {
    throw new TechnicianValidationError(`${field}必须是完整的地区 ID`)
  }
  return value.trim()
}

/**
 * 新建必须提供完整三级地区；更新允许不传（保留历史值），但一旦传了任意一级，
 * 就必须同时提供三级，不允许保存半条地区路径。
 */
function normalizeRegionTrio(
  country: unknown,
  province: unknown,
  city: unknown,
  fallback?: RegionTrio,
): RegionTrio {
  const values = [country, province, city]
  if (values.every(value => value === undefined)) {
    if (fallback !== undefined) {
      return fallback
    }
    throw new TechnicianValidationError('请选择完整的所在区域')
  }
  if (values.some(value => value === undefined)) {
    throw new TechnicianValidationError('所在区域必须同时提供国家/地区、省/州与城市')
  }
  return {
    areaCountryRegionId: normalizeRegionId(country, '国家/地区'),
    areaProvinceStateId: normalizeRegionId(province, '省/州'),
    areaCityId: normalizeRegionId(city, '城市'),
  }
}

function normalizeProfileImageMediaAssetId(value: unknown): string | null {
  if (value === undefined || value === null) {
    return null
  }
  if (typeof value !== 'string' || value.trim() === '') {
    throw new TechnicianValidationError('名片/GoogleMap 截图必须是有效的媒体资产 ID')
  }
  return value.trim()
}

export function normalizeTechnicianCreate(input: TechnicianCreateDto): NormalizedTechnicianInput {
  const region = normalizeRegionTrio(
    input.areaCountryRegionId,
    input.areaProvinceStateId,
    input.areaCityId,
  )
  return {
    name: normalizeText(input.name, '姓名', 1, 20),
    area: normalizeArea(input.area),
    ...region,
    address: normalizeAddress(input.address),
    phone: normalizePhone(input.phone),
    lineId: normalizeLineId(input.lineId),
    specialties: normalizeSpecialties(input.specialties),
    isStarred: input.isStarred === true,
    profileImageMediaAssetId: normalizeProfileImageMediaAssetId(input.profileImageMediaAssetId),
  }
}

export function normalizeTechnicianUpdate(
  current: NormalizedTechnicianInput,
  input: TechnicianUpdateDto,
): NormalizedTechnicianInput {
  const regionProvided = input.areaCountryRegionId !== undefined
    || input.areaProvinceStateId !== undefined
    || input.areaCityId !== undefined
  const region = normalizeRegionTrio(
    input.areaCountryRegionId,
    input.areaProvinceStateId,
    input.areaCityId,
    {
      areaCountryRegionId: current.areaCountryRegionId,
      areaProvinceStateId: current.areaProvinceStateId,
      areaCityId: current.areaCityId,
    },
  )
  if (regionProvided && input.area === undefined) {
    throw new TechnicianValidationError('修改所在区域时必须同时提供区域显示文本')
  }
  return {
    name: input.name === undefined ? current.name : normalizeText(input.name, '姓名', 1, 20),
    area: input.area === undefined ? current.area : normalizeArea(input.area),
    ...region,
    address: input.address === undefined ? current.address : normalizeAddress(input.address),
    phone: input.phone === undefined ? current.phone : normalizePhone(input.phone),
    lineId: input.lineId === undefined ? current.lineId : normalizeLineId(input.lineId),
    specialties: input.specialties === undefined
      ? current.specialties
      : normalizeSpecialties(input.specialties),
    isStarred: input.isStarred === undefined ? current.isStarred : input.isStarred === true,
    profileImageMediaAssetId: input.profileImageMediaAssetId === undefined
      ? current.profileImageMediaAssetId
      : normalizeProfileImageMediaAssetId(input.profileImageMediaAssetId),
  }
}

export function technicianChangedFields(
  current: NormalizedTechnicianInput,
  next: NormalizedTechnicianInput,
): string[] {
  const fields: string[] = []
  if (current.name !== next.name) fields.push('name')
  if (current.area !== next.area) fields.push('area')
  if (current.areaCountryRegionId !== next.areaCountryRegionId) fields.push('areaCountryRegionId')
  if (current.areaProvinceStateId !== next.areaProvinceStateId) fields.push('areaProvinceStateId')
  if (current.areaCityId !== next.areaCityId) fields.push('areaCityId')
  if (current.address !== next.address) fields.push('address')
  if (current.phone !== next.phone) fields.push('phone')
  if (current.lineId !== next.lineId) fields.push('lineId')
  if (current.specialties.join('\u0000') !== next.specialties.join('\u0000')) fields.push('specialties')
  if (current.isStarred !== next.isStarred) fields.push('isStarred')
  if (current.profileImageMediaAssetId !== next.profileImageMediaAssetId) fields.push('profileImageMediaAssetId')
  return fields
}

/** JSONB 只存字符串数组；历史/异常形状按空数组处理，展示层不会崩溃。 */
export function readSpecialties(value: unknown): string[] {
  if (!Array.isArray(value)) {
    return []
  }
  return value.filter((item): item is string => typeof item === 'string')
}
