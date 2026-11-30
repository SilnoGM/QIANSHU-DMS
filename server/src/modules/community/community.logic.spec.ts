import {
  CommunityPostValidationError,
  normalizeCommunityPostCreate,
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
