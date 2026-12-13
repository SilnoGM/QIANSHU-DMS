export function communityContentText(html: string): string {
  return html
    .replace(/<\/(?:p|h2|h3|li|blockquote)>/giu, ' ')
    .replace(/<br\s*\/?>/giu, ' ')
    .replace(/<[^>]*>/gu, ' ')
    .replace(/\s+/gu, ' ')
    .trim()
}

export function plainTextToHtml(value: string): string {
  const escaped = value
    .replace(/&/gu, '&amp;')
    .replace(/</gu, '&lt;')
    .replace(/>/gu, '&gt;')
  return escaped
    .split(/\n{2,}/u)
    .map(paragraph => `<p>${paragraph.replace(/\n/gu, '<br>')}</p>`)
    .join('')
}
