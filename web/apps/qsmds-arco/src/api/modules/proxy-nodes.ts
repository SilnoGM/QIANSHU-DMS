import type { AxiosInstance } from 'axios'
import type {
  AssignableUserDto,
  AssignProxyNodeRequestDto,
  CreateManualProxyNodeRequestDto,
  ProxyNodeAssignmentResultDto,
  ProxyNodeExpirySummaryDto,
  ProxyNodeListDto,
  ProxyNodeMutationResultDto,
  ProxyNodeReleaseResultDto,
  SyncProxyNodesResultDto,
  UpdateManualProxyNodeRequestDto,
} from '../generated/types.gen'
import api from '../index'

/**
 * 静态节点请求契约：IPFoxy 自动同步节点与手动维护节点共用。
 *
 * 写请求一律 `retry: false`：同步、绑定与手动维护由服务端状态裁决，自动重放
 * 只会把 409 冲突藏起来。无业务入参的 POST 仍发送空 JSON，避免 CSRF 守卫拒绝。
 */
export function createProxyNodesApi(client: AxiosInstance) {
  const path = (id: string) => `proxy-nodes/${encodeURIComponent(id)}`
  const read = (signal: AbortSignal) => ({ errorPresentation: 'local' as const, signal })
  const write = (signal: AbortSignal) => ({ ...read(signal), retry: false as const })

  return {
    listMine: (signal: AbortSignal) =>
      client.get<ProxyNodeListDto>('proxy-nodes/mine', read(signal)),
    list: (signal: AbortSignal) =>
      client.get<ProxyNodeListDto>('proxy-nodes', read(signal)),
    expirySummaryMine: (signal: AbortSignal) =>
      client.get<ProxyNodeExpirySummaryDto>('proxy-nodes/mine/expiry-summary', read(signal)),
    expirySummary: (signal: AbortSignal) =>
      client.get<ProxyNodeExpirySummaryDto>('proxy-nodes/expiry-summary', read(signal)),
    assignableUsers: (keyword: string | undefined, signal: AbortSignal) =>
      client.get<AssignableUserDto[]>('proxy-nodes/assignable-users', {
        ...read(signal),
        params: keyword === undefined || keyword.trim() === ''
          ? undefined
          : { keyword: keyword.trim() },
      }),
    sync: (signal: AbortSignal) =>
      client.post<SyncProxyNodesResultDto>('proxy-nodes/sync', {}, write(signal)),
    createManual: (data: CreateManualProxyNodeRequestDto, signal: AbortSignal) =>
      client.post<ProxyNodeMutationResultDto>('proxy-nodes/manual', data, write(signal)),
    updateManual: (id: string, data: UpdateManualProxyNodeRequestDto, signal: AbortSignal) =>
      client.patch<ProxyNodeMutationResultDto>(`${path(id)}/manual`, data, write(signal)),
    remove: (id: string, signal: AbortSignal) =>
      client.delete<void>(path(id), write(signal)),
    assign: (id: string, data: AssignProxyNodeRequestDto, signal: AbortSignal) =>
      client.post<ProxyNodeAssignmentResultDto>(`${path(id)}/assign`, data, write(signal)),
    release: (id: string, signal: AbortSignal) =>
      client.post<ProxyNodeReleaseResultDto>(`${path(id)}/release`, {}, write(signal)),
  }
}

export default createProxyNodesApi(api)
