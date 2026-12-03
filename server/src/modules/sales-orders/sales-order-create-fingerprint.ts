import { createHash } from 'node:crypto'

import {
  salesOrderValidationFailure,
} from './domain/sales-order-errors'
import {
  isCanonicalSalesOrderActorId,
  type NormalizedSalesOrderCreateCommand,
} from './sales-order-command.normalizer'

export const SALES_ORDER_CREATE_FINGERPRINT_VERSION =
  'sales-order.create.v2' as const
export const SALES_ORDER_NUMBERING_RULE_CODE = 'SALES_ORDER' as const
export const SALES_ORDER_NUMBERING_CONSUMER_CODE = 'SALES_ORDER.CREATE' as const

function serializeSalesOrderCreateFingerprint(
  actorUserId: string,
  payload: NormalizedSalesOrderCreateCommand,
): string {
  // 逐字段重建可审计序列，不依赖调用方对象 key 顺序或 locale 排序。
  return JSON.stringify({
    version: SALES_ORDER_CREATE_FINGERPRINT_VERSION,
    ruleCode: SALES_ORDER_NUMBERING_RULE_CODE,
    consumerCode: SALES_ORDER_NUMBERING_CONSUMER_CODE,
    actorUserId,
    payload: {
      orderDate: payload.orderDate,
      currencyCode: payload.currencyCode,
      customer: {
        name: payload.customer.name,
        phone: payload.customer.phone,
        countryRegionId: payload.customer.countryRegionId,
        provinceStateId: payload.customer.provinceStateId,
        cityId: payload.customer.cityId,
        addressDetail: payload.customer.addressDetail,
        // 选填字段只在填写时进入序列化：旧请求（未填）的指纹与 v2 完全一致，
        // 部署窗口内的在途重试不会因为新增字段被误判成不同请求。
        ...(payload.customer.fbName === null
          ? {}
          : { fbName: payload.customer.fbName }),
        ...(payload.customer.lineName === null
          ? {}
          : { lineName: payload.customer.lineName }),
      },
      lines: payload.lines.map(line => line.lineType === 'CATALOG'
        ? {
            lineNumber: line.lineNumber,
            lineType: line.lineType,
            productId: line.productId,
            // 选填备注同样只在填写时进入序列化：未填（null）的旧请求指纹保持不变，
            // 部署窗口内的在途重试不会被误判成不同请求。
            ...(line.description === null
              ? {}
              : { description: line.description }),
            actualUnitPriceAmount: line.actualUnitPriceAmount,
            quantity: line.quantity,
            lineTotalAmount: line.lineTotalAmount,
          }
        : {
            lineNumber: line.lineNumber,
            lineType: line.lineType,
            name: line.name,
            description: line.description,
            actualUnitPriceAmount: line.actualUnitPriceAmount,
            quantity: line.quantity,
            lineTotalAmount: line.lineTotalAmount,
          }),
      lineSubtotalAmount: payload.lineSubtotalAmount,
      agreedTotalAmount: payload.agreedTotalAmount,
      depositDueAmount: payload.depositDueAmount,
      balanceDueAmount: payload.balanceDueAmount,
      issuanceVoucher: {
        mediaAssetId: payload.issuanceVoucher.mediaAssetId,
      },
      remark: payload.remark,
      // 开关只在开启时进入序列化：新订单请求（缺省或 false）的指纹保持 v2 不变，
      // 部署窗口内的在途重试不会被误判成不同请求；补发配件单则与之区分。
      ...(payload.isReplacementParts ? { isReplacementParts: true } : {}),
    },
  })
}

export function calculateSalesOrderCreateFingerprint(
  actorUserId: unknown,
  payload: NormalizedSalesOrderCreateCommand,
): string {
  if (!isCanonicalSalesOrderActorId(actorUserId)) {
    return salesOrderValidationFailure(
      'actorUserId',
      '必须是规范的小写 UUID v4',
    )
  }
  return createHash('sha256')
    .update(Buffer.from(
      serializeSalesOrderCreateFingerprint(actorUserId, payload),
      'utf8',
    ))
    .digest('hex')
}

export function hashSalesOrderIdempotencyKey(key: string): Buffer {
  return createHash('sha256').update(Buffer.from(key, 'utf8')).digest()
}
