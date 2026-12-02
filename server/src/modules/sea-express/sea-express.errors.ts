import { HttpStatus } from '@nestjs/common'

import { ApiException } from '../../infrastructure/http/api.exception'

export const SEA_EXPRESS_ERROR_CODES = {
  NOT_FOUND: 'SEA_EXPRESS_ROW_NOT_FOUND',
  STATE_CHANGED: 'SEA_EXPRESS_STATE_CHANGED',
  STATUS_NOT_ALLOWED: 'SEA_EXPRESS_STATUS_NOT_ALLOWED',
  SHIPMENT_NOT_FOUND: 'SEA_EXPRESS_SHIPMENT_NOT_FOUND',
  SHIPMENT_NOT_RECEIVED: 'SEA_EXPRESS_SHIPMENT_NOT_RECEIVED',
  WAREHOUSE_NOT_ALLOWED: 'SEA_EXPRESS_WAREHOUSE_NOT_ALLOWED',
  ALREADY_DISPATCHED: 'SEA_EXPRESS_ALREADY_DISPATCHED',
  STORAGE_POOL: 'SEA_EXPRESS_SHIPMENT_IN_STORAGE',
  VALIDATION_FAILED: 'SEA_EXPRESS_VALIDATION_FAILED',
} as const

export type SeaExpressErrorCode = (typeof SEA_EXPRESS_ERROR_CODES)[keyof typeof SEA_EXPRESS_ERROR_CODES]

export function seaExpressFailure(code: SeaExpressErrorCode, message: string, status: number = HttpStatus.UNPROCESSABLE_ENTITY): never {
  throw new ApiException(status, code, message)
}
