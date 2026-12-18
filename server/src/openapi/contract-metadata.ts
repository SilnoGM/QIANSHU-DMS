export type ApiSessionRequirement = 'none' | 'optional' | 'required'
export type ApiAuthScheme = 'cookie' | 'bearer'

export const API_CONTRACT_ERROR_STATUSES = [
  400,
  401,
  403,
  404,
  409,
  413,
  415,
  422,
  429,
  500,
  503,
] as const

export type ApiContractErrorStatus =
  (typeof API_CONTRACT_ERROR_STATUSES)[number]

export interface ApiContractErrorMetadata {
  status: ApiContractErrorStatus
  codes: string[]
}

export interface ApiContractErrorOptions {
  status: ApiContractErrorStatus
  codes: readonly string[]
}

export interface QianshuContractMetadata {
  kind: 'health' | 'application'
  authentication: boolean
  authorization: boolean
  resourceLocator: boolean
  conflict: boolean
  validation: boolean
  session?: ApiSessionRequirement
  auth?: ApiAuthScheme
  csrf?: boolean
  privateNoStore?: boolean
  retry?: boolean
  errors?: ApiContractErrorMetadata[]
}

export interface ApiApplicationContractOptions {
  operationId: string
  /** 面向调用方的简短中文操作摘要；新增操作必须提供。 */
  summary?: string
  /** 面向调用方的中文业务说明；不写入 x-qianshu-contract 扩展。 */
  description?: string
  badRequest?: boolean
  authentication?: boolean
  authorization?: boolean
  resourceLocator?: boolean
  conflict?: boolean
  validation?: boolean
  session?: ApiSessionRequirement
  auth?: ApiAuthScheme
  csrf?: boolean
  privateNoStore?: boolean
  retry?: boolean
  errors?: readonly ApiContractErrorOptions[]
}
