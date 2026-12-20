import type { AxiosInstance } from 'axios'
import type {
  CreateOperatingMiscExpenseDto,
  OperatingMiscExpenseDto,
  OperatingMiscExpenseMediaUploadDto,
  OperatingMiscExpenseOptionsDto,
  OperatingMiscExpensePageDto,
  VoidOperatingMiscExpenseDto,
} from '../generated/types.gen'
import api from '../index'

export interface OperatingMiscExpenseListQuery {
  readonly page?: number
  readonly pageSize?: number
  readonly status?: OperatingMiscExpenseDto['status'] | 'ALL'
  readonly category?: OperatingMiscExpenseDto['category']
  readonly keyword?: string
}

/**
 * 运营杂费 API。创建带幂等键；作废用版本号裁决，不允许自动重试。
 * 付款截图走私有内容路由，页面自行生成预览，不暴露对象键。
 */
export function createOperatingMiscExpensesApi(client: AxiosInstance) {
  const path = (id: string) => `operating-misc-expenses/${encodeURIComponent(id)}`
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
    options: (signal: AbortSignal) =>
      client.get<OperatingMiscExpenseOptionsDto>('operating-misc-expenses/options', read(signal)),
    list: (query: OperatingMiscExpenseListQuery, signal: AbortSignal) =>
      client.get<OperatingMiscExpensePageDto>('operating-misc-expenses', { ...read(signal), params: query }),
    get: (id: string, signal: AbortSignal) =>
      client.get<OperatingMiscExpenseDto>(path(id), read(signal)),
    uploadProof: (file: File, signal: AbortSignal) =>
      client.post<OperatingMiscExpenseMediaUploadDto>('operating-misc-expenses/payment-proof-uploads', upload(file), write(signal)),
    create: (data: CreateOperatingMiscExpenseDto, idempotencyKey: string) =>
      client.post<OperatingMiscExpenseDto>('operating-misc-expenses', data, {
        errorPresentation: 'local',
        retry: false,
        headers: { 'Idempotency-Key': idempotencyKey },
      }),
    void: (id: string, data: VoidOperatingMiscExpenseDto, signal: AbortSignal) =>
      client.post<OperatingMiscExpenseDto>(`${path(id)}/voids`, data, write(signal)),
  }
}

const operatingMiscExpensesApi = createOperatingMiscExpensesApi(api)
export default operatingMiscExpensesApi
