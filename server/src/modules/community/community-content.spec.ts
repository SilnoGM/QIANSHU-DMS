import { prepareCommunityContentHtml } from './community-content'

describe('community rich content', () => {
  it('keeps allowed formatting and extracts plain text', () => {
    const prepared = prepareCommunityContentHtml(
      '<h2>标题</h2><p>第一段 <strong>加粗</strong></p><p>第二段<br>换行</p><ul><li>一</li><li>二</li></ul>',
    )
    expect(prepared.html).toContain('<h2>标题</h2>')
    expect(prepared.html).toContain('<strong>加粗</strong>')
    expect(prepared.html).toContain('<br />')
    expect(prepared.text).toBe('标题\n第一段 加粗\n第二段\n换行\n一\n二')
    expect(prepared.assetIds).toEqual([])
  })

  it('strips scripts, event handlers and javascript links', () => {
    const prepared = prepareCommunityContentHtml(
      '<p onclick="alert(1)">正文</p><script>alert(1)</script><a href="javascript:alert(1)">坏链接</a>',
    )
    expect(prepared.html).not.toContain('script')
    expect(prepared.html).not.toContain('onclick')
    expect(prepared.html).not.toContain('javascript:')
    expect(prepared.html).toContain('正文')
    expect(prepared.html).toContain('坏链接')
  })

  it('keeps internal image ids and removes external image sources', () => {
    const assetId = '6f0a7d4e-2f8d-4d4e-9f6b-4d1f2a3b4c5d'
    const prepared = prepareCommunityContentHtml(
      `<p>图片</p><img src="https://evil.example/a.png" data-community-asset-id="${assetId}" alt="示意图">`,
    )
    expect(prepared.assetIds).toEqual([assetId])
    expect(prepared.html).toContain(`data-community-asset-id="${assetId}"`)
    expect(prepared.html).not.toContain('evil.example')
    expect(prepared.html).not.toContain('src=')
  })

  it('rejects empty text and more than ten images', () => {
    expect(() => prepareCommunityContentHtml('<p><br></p>'))
      .toThrow('正文不能为空')
    const images = Array.from({ length: 11 }, (_, index) => (
      `<img data-community-asset-id="6f0a7d4e-2f8d-4d4e-9f6b-${String(index).padStart(12, '0')}">`
    )).join('')
    expect(() => prepareCommunityContentHtml(`<p>正文</p>${images}`))
      .toThrow('正文最多包含 10 张图片')
  })
})
