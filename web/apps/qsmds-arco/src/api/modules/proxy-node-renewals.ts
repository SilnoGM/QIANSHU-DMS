import type { AxiosInstance } from 'axios'
import type {
  CreateProxyNodeRenewalDto,
  EligibleProxyNodeDto,
  PayProxyNodeRenewalDto,
  ProxyNodeRenewalDto,
  ProxyNodeRenewalMediaUploadDto,
  ProxyNodeRenewalPageDto,
  ProxyNodeRenewalsListData,
  ProxyNodeRenewalsListSelfData,
  RejectProxyNodeRenewalDto,
  SupplementProxyNodeRenewalPaymentCodeDto,
  VoidProxyNodeRenewalDto,
} from '../generated/types.gen'
import api from '../index'

export type ProxyNodeRenewalListSelfQuery = NonNullable<ProxyNodeRenewalsListSelfData['query']>
export type ProxyNodeRenewalListQuery = NonNullable<ProxyNodeRenewalsListData['query']>

/**
 * 静态节点续费 API。创建带幂等键；补码、付款、驳回、作废用版本号裁决，不允许自动重试。
 * 收款码与付款截图都走私有内容路由，页面自行生成预览，不暴露对象键。
 */
export function createProxyNodeRenewalsApi(client: AxiosInstance) {
  const path = (id: string) => `proxy-node-renewals/${encodeURIComponent(id)}`
  const read = (signal: AbortSignal) => ({ errorPresentation: 'local' as const, signal })
  const write = (signal: AbortSignal) => ({ ...read(signal), retry: false as const })
  const upload = (file: File) => {
    const body = new FormData()
    // 流式解析器要求 mediaType 先于 file。
    body.append('mediaType', 'IMAGE')
    body.append('file', file)
    return body
  }
  return {
    listSelf: (query: ProxyNodeRenewalListSelfQuery, signal: AbortSignal) =>
      client.get<ProxyNodeRenewalPageDto>('proxy-node-renewals/me', { ...read(signal), params: query }),
    getSelf: (id: string, signal: AbortSignal) =>
      client.get<ProxyNodeRenewalDto>(`proxy-node-renewals/me/${encodeURIComponent(id)}`, read(signal)),
    eligibleNodes: (signal: AbortSignal) =>
      client.get<EligibleProxyNodeDto[]>('proxy-node-renewals/eligible-nodes', read(signal)),
    create: (data: CreateProxyNodeRenewalDto, idempotencyKey: string) =>
      client.post<ProxyNodeRenewalDto>('proxy-node-renewals', data, {
        errorPresentation: 'local',
        retry: false,
        headers: { 'Idempotency-Key': idempotencyKey },
      }),
    withdraw: (id: string, data: { expectedVersion: number }, signal: AbortSignal) =>
      client.post<ProxyNodeRenewalDto>(`${path(id)}/withdrawals`, data, write(signal)),
    list: (query: ProxyNodeRenewalListQuery, signal: AbortSignal) =>
      client.get<ProxyNodeRenewalPageDto>('proxy-node-renewals', { ...read(signal), params: query }),
    get: (id: string, signal: AbortSignal) =>
      client.get<ProxyNodeRenewalDto>(path(id), read(signal)),
    uploadPaymentCode: (file: File, signal: AbortSignal) =>
      client.post<ProxyNodeRenewalMediaUploadDto>('proxy-node-renewals/payment-code-uploads', upload(file), write(signal)),
    supplementPaymentCode: (id: string, data: SupplementProxyNodeRenewalPaymentCodeDto, signal: AbortSignal) =>
      client.post<ProxyNodeRenewalDto>(`${path(id)}/payment-code`, data, write(signal)),
    uploadProof: (id: string, file: File, signal: AbortSignal) =>
      client.post<ProxyNodeRenewalMediaUploadDto>(`${path(id)}/payment-proofs`, upload(file), write(signal)),
    pay: (id: string, data: PayProxyNodeRenewalDto, signal: AbortSignal) =>
      client.post<ProxyNodeRenewalDto>(`${path(id)}/payments`, data, write(signal)),
    reject: (id: string, data: RejectProxyNodeRenewalDto, signal: AbortSignal) =>
      client.post<ProxyNodeRenewalDto>(`${path(id)}/rejections`, data, write(signal)),
    void: (id: string, data: VoidProxyNodeRenewalDto, signal: AbortSignal) =>
      client.post<ProxyNodeRenewalDto>(`${path(id)}/voids`, data, write(signal)),
  }
}

const proxyNodeRenewalsApi = createProxyNodeRenewalsApi(api)
export default proxyNodeRenewalsApi
