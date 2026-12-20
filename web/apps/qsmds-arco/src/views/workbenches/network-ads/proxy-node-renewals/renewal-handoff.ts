/**
 * 「静态代理 → 静态续费」的一次性交接。
 *
 * 不能用路由 query 传递：布局的 RouterView 按 `route.fullPath` 做 key
 * （见 layouts/index.vue），清 query 会触发整页重建，刚打开的弹窗状态会丢。
 * 也不能不清：清不掉就会在刷新/回退时重复弹窗。
 * 因此用模块级变量做一次「取出即清空」的交接，URL 保持干净。
 */
export interface PendingProxyNodeRenewal {
  readonly nodeId: string
}

let pending: PendingProxyNodeRenewal | null = null

export function setPendingProxyNodeRenewal(input: PendingProxyNodeRenewal): void {
  pending = input
}

export function takePendingProxyNodeRenewal(): PendingProxyNodeRenewal | null {
  const value = pending
  pending = null
  return value
}
