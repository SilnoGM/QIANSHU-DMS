import { mergeAttributes, Node } from '@tiptap/core'
import StarterKit from '@tiptap/starter-kit'
import { VueNodeViewRenderer } from '@tiptap/vue-3'
import CommunityImageNodeView from './CommunityImageNodeView.vue'

export const COMMUNITY_IMAGE_NODE_NAME = 'communityImage'

/**
 * 正文图片只保存 DMS 资产 id；读取统一走需要登录的社群图片内容接口。
 * 不保存 src，避免外部图片、SSRF 与跨域追踪。
 */
export const CommunityImageExtension = Node.create({
  name: COMMUNITY_IMAGE_NODE_NAME,
  inline: false,
  group: 'block',
  atom: true,
  draggable: true,
  addAttributes() {
    return {
      assetId: {
        default: null,
        parseHTML: element => element.getAttribute('data-community-asset-id'),
      },
      alt: {
        default: null,
        parseHTML: element => element.getAttribute('alt'),
      },
    }
  },
  parseHTML() {
    return [{ tag: 'img[data-community-asset-id]' }]
  },
  renderHTML({ HTMLAttributes }) {
    const assetId = typeof HTMLAttributes.assetId === 'string' ? HTMLAttributes.assetId : ''
    return ['img', mergeAttributes({
      'data-community-asset-id': assetId,
      ...(typeof HTMLAttributes.alt === 'string' && HTMLAttributes.alt.length > 0
        ? { alt: HTMLAttributes.alt }
        : {}),
    })]
  },
  addNodeView() {
    return VueNodeViewRenderer(CommunityImageNodeView)
  },
})

export function createCommunityEditorExtensions() {
  return [
    StarterKit.configure({
      link: {
        openOnClick: false,
        autolink: false,
        linkOnPaste: false,
        HTMLAttributes: {
          target: '_blank',
          rel: 'noopener noreferrer nofollow',
        },
      },
    }),
    CommunityImageExtension,
  ]
}
