import {
  CommunityPostValidationError,
  normalizeCommunityCommentContent,
  normalizeCommunityCommentSort,
  normalizeCommunityPostCreate,
  normalizeCommunityPostUpdate,
} from './community.logic'

describe('community post normalization', () => {
  it('trims title and content and keeps newlines in content', () => {
    expect(normalizeCommunityPostCreate({
      category: 'EXPERIENCE',
      title: '  3 个月拿下车企大单  ',
      content: '  第一段\n第二段  ',
    })).toEqual({
      category: 'EXPERIENCE',
      title: '3 个月拿下车企大单',
      content: '第一段\n第二段',
    })
  })

  it('rejects an unknown category', () => {
    expect(() => normalizeCommunityPostCreate({
      category: 'NEWS',
      title: '标题',
      content: '正文',
    })).toThrow(CommunityPostValidationError)
  })

  it.each(['INDUSTRY_NEWS', 'EXPERIENCE', 'TIPS', 'CHATTER'] as const)('accepts category %s', (category) => {
    expect(normalizeCommunityPostCreate({ category, title: '标题', content: '正文' }).category)
      .toBe(category)
  })

  it('rejects the removed deal-win category', () => {
    expect(() => normalizeCommunityPostCreate({
      category: 'DEAL_WIN',
      title: '标题',
      content: '正文',
    })).toThrow(CommunityPostValidationError)
  })

  it('rejects empty, overlong and control-character content', () => {
    expect(() => normalizeCommunityPostCreate({ category: 'TIPS', title: ' ', content: '正文' }))
      .toThrow(CommunityPostValidationError)
    expect(() => normalizeCommunityPostCreate({ category: 'TIPS', title: '标题', content: ' ' }))
      .toThrow(CommunityPostValidationError)
    expect(() => normalizeCommunityPostCreate({
      category: 'TIPS',
      title: '标题',
      content: 'a'.repeat(5001),
    })).toThrow(CommunityPostValidationError)
    expect(() => normalizeCommunityPostCreate({
      category: 'TIPS',
      title: '标题',
      content: `正文${String.fromCodePoint(0x0001)}`,
    })).toThrow(CommunityPostValidationError)
  })

  it('rejects newlines in titles but allows them in content', () => {
    expect(() => normalizeCommunityPostCreate({
      category: 'TIPS',
      title: '第一行\n第二行',
      content: '正文',
    })).toThrow(CommunityPostValidationError)
    expect(() => normalizeCommunityPostCreate({
      category: 'TIPS',
      title: '标题',
      content: '第一行\n第二行',
    })).not.toThrow()
  })
})

describe('community post update normalization', () => {
  it('normalizes only provided fields', () => {
    expect(normalizeCommunityPostUpdate({ title: '  新标题  ' })).toEqual({ title: '新标题' })
    expect(normalizeCommunityPostUpdate({ content: '  新正文  ' })).toEqual({ content: '新正文' })
  })

  it('rejects an empty update and unknown category', () => {
    expect(() => normalizeCommunityPostUpdate({})).toThrow(CommunityPostValidationError)
    expect(() => normalizeCommunityPostUpdate({ category: 'NEWS' }))
      .toThrow(CommunityPostValidationError)
  })
})

describe('community comment normalization', () => {
  it('trims comment content and keeps newlines', () => {
    expect(normalizeCommunityCommentContent('  第一行\n第二行  ')).toBe('第一行\n第二行')
  })

  it('rejects blank and overlong comments', () => {
    expect(() => normalizeCommunityCommentContent('   ')).toThrow(CommunityPostValidationError)
    expect(() => normalizeCommunityCommentContent('a'.repeat(1001)))
      .toThrow(CommunityPostValidationError)
  })
})

describe('community comment sort', () => {
  it('defaults to time for missing or unknown values', () => {
    expect(normalizeCommunityCommentSort(undefined)).toBe('time')
    expect(normalizeCommunityCommentSort(null)).toBe('time')
    expect(normalizeCommunityCommentSort('')).toBe('time')
    expect(normalizeCommunityCommentSort('newest')).toBe('time')
  })

  it('accepts time and hot', () => {
    expect(normalizeCommunityCommentSort('time')).toBe('time')
    expect(normalizeCommunityCommentSort('hot')).toBe('hot')
  })
})
