import {
  announcementChangedFields,
  AnnouncementValidationError,
  normalizeAnnouncementCreate,
  normalizeAnnouncementLink,
  normalizeAnnouncementUpdate,
} from './announcement.logic'

describe('announcement input normalization', () => {
  it('applies defaults and trims optional text', () => {
    expect(normalizeAnnouncementCreate({
      title: '  第 18 期分享会  ',
      subtitle: '  线上直播  ',
      badgeText: '',
      ctaLabel: ' 预约席位 ',
      linkUrl: ' /notifications ',
    })).toEqual({
      title: '第 18 期分享会',
      subtitle: '线上直播',
      badgeText: null,
      ctaLabel: '预约席位',
      linkUrl: '/notifications',
      theme: 'GREEN',
      sortOrder: 0,
      enabled: true,
      startsAt: null,
      endsAt: null,
    })
  })

  it('accepts http(s) and internal links only', () => {
    expect(normalizeAnnouncementLink('https://example.com/a')).toBe('https://example.com/a')
    expect(normalizeAnnouncementLink('/qs-operations')).toBe('/qs-operations')
    expect(() => normalizeAnnouncementLink('//evil.example')).toThrow(AnnouncementValidationError)
    expect(() => normalizeAnnouncementLink('javascript:alert(1)')).toThrow(AnnouncementValidationError)
  })

  it('requires an end time later than the start time', () => {
    expect(() => normalizeAnnouncementCreate({
      title: '活动',
      startsAt: '2026-11-29T10:00:00.000Z',
      endsAt: '2026-11-29T09:00:00.000Z',
    })).toThrow(AnnouncementValidationError)
  })

  it('merges partial updates and reports changed fields', () => {
    const existing = normalizeAnnouncementCreate({
      title: '旧标题',
      subtitle: '副标题',
      theme: 'BLUE',
      sortOrder: 2,
    })
    const next = normalizeAnnouncementUpdate(existing, {
      title: '新标题',
      subtitle: null,
    })
    expect(next.title).toBe('新标题')
    expect(next.subtitle).toBeNull()
    expect(next.theme).toBe('BLUE')
    expect(announcementChangedFields(existing, next)).toEqual(['title', 'subtitle'])
  })

  it('rejects empty titles on create and update', () => {
    expect(() => normalizeAnnouncementCreate({ title: '   ' })).toThrow(AnnouncementValidationError)
    const existing = normalizeAnnouncementCreate({ title: '旧标题' })
    expect(() => normalizeAnnouncementUpdate(existing, { title: ' ' })).toThrow(AnnouncementValidationError)
  })
})
