import { OPENAPI_TAGS } from './openapi-tags'

describe('OPENAPI_TAGS', () => {
  it('为每个业务标签提供唯一名称与中文说明', () => {
    const names = OPENAPI_TAGS.map(tag => tag.name)
    expect(new Set(names).size).toBe(OPENAPI_TAGS.length)
    for (const tag of OPENAPI_TAGS) {
      expect(tag.name).toMatch(/^[a-z0-9-]+$/u)
      expect(tag.description).toMatch(/[\u4e00-\u9fff]/u)
    }
    expect(names).toContain('health')
  })
})
