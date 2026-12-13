import sanitizeHtml from 'sanitize-html'

import { CommunityPostValidationError, COMMUNITY_POST_CONTENT_MAX_LENGTH } from './community.logic'

export const COMMUNITY_POST_HTML_MAX_LENGTH = 50_000
export const COMMUNITY_POST_IMAGE_MAX_COUNT = 10
export const COMMUNITY_POST_IMAGE_MAX_BYTES = 5n * 1024n * 1024n
export const COMMUNITY_POST_IMAGE_MIME_TYPES = ['image/jpeg', 'image/png', 'image/webp'] as const

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/iu

export interface PreparedCommunityContent {
  readonly html: string
  readonly text: string
  readonly assetIds: string[]
}

/**
 * 富文本正文只接受 Tiptap StarterKit 产出的基础标签与社群内部图片节点。
 * 图片不保存 src，只保存 data-community-asset-id，渲染时统一走受鉴权的媒体读取接口。
 */
export function prepareCommunityContentHtml(value: unknown): PreparedCommunityContent {
  if (typeof value !== 'string') {
    throw new CommunityPostValidationError('正文必须是字符串')
  }
  if ([...value].length > COMMUNITY_POST_HTML_MAX_LENGTH) {
    throw new CommunityPostValidationError(`正文不能超过 ${COMMUNITY_POST_HTML_MAX_LENGTH} 个字符`)
  }

  const assetIds = new Set<string>()
  const html = sanitizeHtml(value, {
    allowedTags: ['p', 'br', 'strong', 'em', 's', 'h2', 'h3', 'ul', 'ol', 'li', 'blockquote', 'a', 'img'],
    allowedAttributes: {
      a: ['href'],
      img: ['data-community-asset-id', 'alt'],
    },
    allowedSchemes: ['http', 'https'],
    transformTags: {
      a: (tagName, attribs) => {
        const noAttributes: Record<string, string> = {}
        const href = typeof attribs.href === 'string' && /^https?:\/\//iu.test(attribs.href)
          ? attribs.href
          : null
        if (href === null) {
          return { tagName: 'span', attribs: noAttributes }
        }
        return {
          tagName,
          attribs: {
            href,
            target: '_blank',
            rel: 'noopener noreferrer nofollow',
          },
        }
      },
      img: (tagName, attribs) => {
        const raw = attribs['data-community-asset-id']
        if (typeof raw !== 'string' || !UUID_PATTERN.test(raw)) {
          return { tagName: 'span', attribs: {} }
        }
        const assetId = raw.toLowerCase()
        assetIds.add(assetId)
        const alt = typeof attribs.alt === 'string' ? attribs.alt.slice(0, 200) : ''
        return {
          tagName,
          attribs: {
            'data-community-asset-id': assetId,
            ...(alt.length > 0 ? { alt } : {}),
          },
        }
      },
    },
  })
  if (html.length > COMMUNITY_POST_HTML_MAX_LENGTH) {
    throw new CommunityPostValidationError(`正文不能超过 ${COMMUNITY_POST_HTML_MAX_LENGTH} 个字符`)
  }

  const text = sanitizeHtml(
    html
      .replace(/<\/(?:p|h2|h3|li|blockquote)>/giu, '\n')
      .replace(/<br\s*\/?>/giu, '\n'),
    { allowedTags: [], allowedAttributes: {} },
  )
    .replace(/\r\n?/gu, '\n')
    .replace(/\n{3,}/gu, '\n\n')
    .trim()

  if (text.length === 0) {
    throw new CommunityPostValidationError('正文不能为空')
  }
  if ([...text].length > COMMUNITY_POST_CONTENT_MAX_LENGTH) {
    throw new CommunityPostValidationError(`正文不能超过 ${COMMUNITY_POST_CONTENT_MAX_LENGTH} 个字符`)
  }
  if (assetIds.size > COMMUNITY_POST_IMAGE_MAX_COUNT) {
    throw new CommunityPostValidationError(`正文最多包含 ${COMMUNITY_POST_IMAGE_MAX_COUNT} 张图片`)
  }

  return {
    html,
    text,
    assetIds: [...assetIds],
  }
}
