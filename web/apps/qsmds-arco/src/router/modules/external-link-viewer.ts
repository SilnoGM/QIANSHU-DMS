import type { RouteLocationNormalized, RouteRecordRaw } from 'vue-router'
import { useAppSettingsStore } from '@/store/modules/app/settings'
import { isEmbeddableExternalLink } from '@/utils/external-link-embed'

/**
 * 外链 iframe 入口只允许当前启用外链中的 http(s) 公网地址。
 * 该函数同时用于全局 beforeEach，确保在 viewer 内直接改 query 也会被拦截。
 */
export async function guardExternalLinkViewer(
  to: RouteLocationNormalized,
): Promise<true | { path: string }> {
  const raw = typeof to.query.iframe === 'string' ? to.query.iframe : ''
  if (!isEmbeddableExternalLink(raw, window.location.protocol)) {
    return { path: '/' }
  }
  const target = new URL(raw).toString()
  try {
    // 路由模块在启动期被 routes.ts 静态导入；动态引入 API 避免与 account store 形成初始化环。
    const { default: externalLinksApi } = await import('@/api/modules/external-links')
    const response = await externalLinksApi.active(new AbortController().signal)
    if (!response.data.items.some(item => item.url === target || item.url === raw)) {
      return { path: '/' }
    }
  }
  catch {
    return { path: '/' }
  }
  const title = typeof to.query.title === 'string' ? to.query.title.trim().slice(0, 80) : ''
  if (title !== '') {
    // 面包屑与文档标题在导航完成时立即使用外链名称，避免先闪一帧「外链」。
    useAppSettingsStore().setCustomTitle(to.fullPath, title)
  }
  return true
}

/**
 * 外链应用内查看器：Fantastic 的 IframeView 在路由 meta.iframe 为 true 时
 * 读取 query.iframe 并渲染 iframe。真正的 URL 校验在全局 beforeEach 中执行。
 */
export const externalLinkViewerRoute: RouteRecordRaw = {
  path: 'external-link-viewer',
  name: 'externalLinkViewer',
  component: () => import('@/views/external-link-viewer.vue'),
  meta: {
    title: '外链',
    iframe: true,
    keepAlive: true,
    menu: false,
  },
}
