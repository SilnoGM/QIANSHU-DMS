import type { AxiosInstance } from 'axios'
import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- Web API 契约测试使用 Node.js 内置 runner。
import test from 'node:test'

import { createDailyOperationsReportsApi } from '../../src/api/modules/daily-operations-reports'

interface Call {
  readonly config?: unknown
  readonly method: 'get'
  readonly url: string
}

function createRecorder(calls: Call[]): AxiosInstance {
  return {
    get(url: string, config?: unknown) {
      calls.push({ config, method: 'get', url })
      return Promise.resolve({ data: {} })
    },
  } as unknown as AxiosInstance
}

test('日常运营报表接口固定使用 GET、AbortSignal、query 与局部呈错', async () => {
  const calls: Call[] = []
  const api = createDailyOperationsReportsApi(createRecorder(calls))
  const controller = new AbortController()
  const query = {
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
    granularity: 'day' as const,
    issuerUserId: '00000000-0000-4000-8000-000000000001',
  }

  await api.overview(query, controller.signal)
  await api.issuerOptions(controller.signal)

  assert.deepEqual(calls, [
    {
      config: {
        errorPresentation: 'local',
        params: query,
        signal: controller.signal,
      },
      method: 'get',
      url: 'daily-operations-reports/overview',
    },
    {
      config: {
        errorPresentation: 'local',
        signal: controller.signal,
      },
      method: 'get',
      url: 'daily-operations-reports/issuer-options',
    },
  ])
})
