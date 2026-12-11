import type { AxiosInstance } from 'axios'
import type {
  CreateSalesOrderRequestDto,
  FactoryShipmentResultDto,
  PurchaseCorrectionContextDto,
  PurchaseCorrectionRequestDto,
  PurchaseCorrectionResultDto,
  SalesOrderCalendarDto,
  SalesOrderCloseoutDto,
  SalesOrderDeliveryReceiptRequestDto,
  SalesOrderDetailDto,
  SalesOrderEditContextDto,
  SalesOrderFactoryShipmentContextDto,
  SalesOrderFactoryShipmentRequestDto,
  SalesOrderFundChangePageDto,
  SalesOrderInfoUpdateRequestDto,
  SalesOrderIssuerOptionsDto,
  SalesOrderPageDto,
  SalesOrderPaymentRequestDto,
  SalesOrderPaymentTermsRequestDto,
  SalesOrderPaymentVoidRequestDto,
  SalesOrderPendingPurchaseProductsDto,
  SalesOrderProductEditContextDto,
  SalesOrderProductOptionsDto,
  SalesOrderProductsUpdateRequestDto,
  SalesOrderProductsUpdateResultDto,
  SalesOrdersCalendarData,
  SalesOrdersGetFundChangesData,
  SalesOrdersGetProductEditOptionsData,
  SalesOrdersListData,
  SalesOrdersProductOptionsData,
  SalesOrdersStatusCountsData,
  SalesOrderStatusCountsDto,
  SalesOrderStatusRequestDto,
  SalesOrderTemporaryDocumentDto,
  SalesOrderTerminationContextDto,
  SalesOrderTerminationRequestDto,
  SalesOrderTerminationReversalContextDto,
  SalesOrderTerminationReversalRequestDto,
  SalesOrderTerminationReversalResultDto,
  SalesOrderWarehouseReceiptContextDto,
  SalesOrderWarehouseReceiptRequestDto,
  SalesOrderWarehouseReceiptResultDto,
} from '../generated/types.gen'

import api from '../index'

export type SalesOrderListQuery = NonNullable<SalesOrdersListData['query']>
export type SalesOrderCalendarQuery = NonNullable<SalesOrdersCalendarData['query']>
export type SalesOrderFundChangeQuery = NonNullable<SalesOrdersGetFundChangesData['query']>
export type SalesOrderProductOptionsQuery = NonNullable<
  SalesOrdersProductOptionsData['query']
>
export type SalesOrderStatusCountsQuery = NonNullable<
  SalesOrdersStatusCountsData['query']
>
export type SalesOrderProductEditOptionsQuery = NonNullable<
  SalesOrdersGetProductEditOptionsData['query']
>
export type SalesOrderCurrency = 'TWD' | 'MYR'

/**
 * 销售订单 API 适配只负责传输契约。正式保存使用内存幂等 Key 并禁止自动重试；
 * 临时凭证上传没有订单身份，也不得因为上传动作提前触发订单编号派发。
 */
export function createSalesOrdersApi(client: AxiosInstance) {
  return {
    list: (query: SalesOrderListQuery, signal: AbortSignal) =>
      client.get<SalesOrderPageDto>('sales-orders', {
        errorPresentation: 'local',
        params: query,
        signal,
      }),
    calendar: (query: SalesOrderCalendarQuery, signal: AbortSignal) =>
      client.get<SalesOrderCalendarDto>('sales-orders/calendar', {
        errorPresentation: 'local',
        params: query,
        signal,
      }),
    statusCounts: (query: SalesOrderStatusCountsQuery, signal: AbortSignal) =>
      client.get<SalesOrderStatusCountsDto>('sales-orders/status-counts', {
        errorPresentation: 'local',
        params: query,
        signal,
      }),
    issuerOptions: (signal: AbortSignal) =>
      client.get<SalesOrderIssuerOptionsDto>('sales-orders/issuer-options', {
        errorPresentation: 'local',
        signal,
      }),
    productOptions: (
      query: SalesOrderProductOptionsQuery,
      signal: AbortSignal,
    ) => client.get<SalesOrderProductOptionsDto>('sales-orders/product-options', {
      errorPresentation: 'local',
      params: query,
      signal,
    }),
    pendingPurchaseProducts: (salesOrderId: string, signal: AbortSignal) =>
      client.get<SalesOrderPendingPurchaseProductsDto>(
        `sales-orders/${encodeURIComponent(salesOrderId)}/pending-purchase-products`,
        { errorPresentation: 'local', signal },
      ),
    productEditContext: (salesOrderId: string, signal: AbortSignal) =>
      client.get<SalesOrderProductEditContextDto>(
        `sales-orders/${encodeURIComponent(salesOrderId)}/product-edit-context`,
        { errorPresentation: 'local', signal },
      ),
    editContext: (salesOrderId: string, signal: AbortSignal) =>
      client.get<SalesOrderEditContextDto>(
        `sales-orders/${encodeURIComponent(salesOrderId)}/edit-context`,
        { errorPresentation: 'local', signal },
      ),
    updateInfo: (
      salesOrderId: string,
      data: SalesOrderInfoUpdateRequestDto,
      signal: AbortSignal,
    ) => client.patch<SalesOrderEditContextDto>(
      `sales-orders/${encodeURIComponent(salesOrderId)}/info`,
      data,
      // 订单信息一次原子保存并携带版本号，但没有幂等键；网络结果未知时禁止自动重放。
      { errorPresentation: 'local', retry: false, signal },
    ),
    factoryShipmentContext: (salesOrderId: string, signal: AbortSignal) =>
      client.get<SalesOrderFactoryShipmentContextDto>(
        `sales-orders/${encodeURIComponent(salesOrderId)}/factory-shipment-context`,
        { errorPresentation: 'local', signal },
      ),
    factoryShipment: (
      salesOrderId: string,
      data: SalesOrderFactoryShipmentRequestDto,
      signal: AbortSignal,
    ) => client.post<FactoryShipmentResultDto>(
      `sales-orders/${encodeURIComponent(salesOrderId)}/factory-shipments`,
      data,
      { errorPresentation: 'local', retry: false, signal },
    ),
    warehouseReceiptContext: (salesOrderId: string, signal: AbortSignal) =>
      client.get<SalesOrderWarehouseReceiptContextDto>(
        `sales-orders/${encodeURIComponent(salesOrderId)}/warehouse-receipt-context`,
        { errorPresentation: 'local', signal },
      ),
    warehouseReceipt: (
      salesOrderId: string,
      data: SalesOrderWarehouseReceiptRequestDto,
      signal: AbortSignal,
    ) => client.post<SalesOrderWarehouseReceiptResultDto>(
      `sales-orders/${encodeURIComponent(salesOrderId)}/warehouse-receipts`,
      data,
      { errorPresentation: 'local', retry: false, signal },
    ),
    productEditOptions: (
      salesOrderId: string,
      query: SalesOrderProductEditOptionsQuery,
      signal: AbortSignal,
    ) => client.get<SalesOrderProductOptionsDto>(
      `sales-orders/${encodeURIComponent(salesOrderId)}/product-edit-options`,
      { errorPresentation: 'local', params: query, signal },
    ),
    updateProducts: (
      salesOrderId: string,
      data: SalesOrderProductsUpdateRequestDto,
      signal: AbortSignal,
    ) => client.patch<SalesOrderProductsUpdateResultDto>(
      `sales-orders/${encodeURIComponent(salesOrderId)}/products`,
      data,
      {
        // 产品修改携带版本号但没有幂等操作键；网络结果未知时禁止自动重放。
        errorPresentation: 'local',
        retry: false,
        signal,
      },
    ),
    uploadTemporaryDocument: (
      file: File,
      signal: AbortSignal,
      /**
       * 出单凭证、收款凭证与签收单共用本入口，且全部只允许图片。
       * 用途只决定对象池；缺省＝出单凭证。
       */
      purpose?: 'PAYMENT_VOUCHER' | 'DELIVERY_RECEIPT',
    ) => {
      const body = new FormData()
      // Server 的流式 parser 要求 mediaType field 位于单个 file part 之前。
      body.append('mediaType', 'IMAGE')
      if (purpose !== undefined) {
        body.append('purpose', purpose)
      }
      body.append('file', file, file.name)
      return client.post<SalesOrderTemporaryDocumentDto>(
        'sales-orders/document-uploads',
        body,
        {
          errorPresentation: 'local',
          retry: false,
          signal,
        },
      )
    },
    create: (
      data: CreateSalesOrderRequestDto,
      idempotencyKey: string,
      signal: AbortSignal,
    ) => client.post<SalesOrderDetailDto>('sales-orders', data, {
      errorPresentation: 'local',
      headers: { 'Idempotency-Key': idempotencyKey },
      retry: false,
      signal,
    }),
    getById: (salesOrderId: string, signal: AbortSignal) =>
      client.get<SalesOrderDetailDto>(
        `sales-orders/${encodeURIComponent(salesOrderId)}`,
        { errorPresentation: 'local', signal },
      ),
    /** 结单核算：销售/采购/收款/结算四段一次取回，只读。 */
    closeout: (salesOrderId: string, signal: AbortSignal) =>
      client.get<SalesOrderCloseoutDto>(
        `sales-orders/${encodeURIComponent(salesOrderId)}/closeout`,
        { errorPresentation: 'local', signal },
      ),
    /** 资金账户变更：按销售单归集资金批次，只读。 */
    fundChanges: (
      salesOrderId: string,
      query: SalesOrderFundChangeQuery,
      signal: AbortSignal,
    ) => client.get<SalesOrderFundChangePageDto>(
      `sales-orders/${encodeURIComponent(salesOrderId)}/fund-changes`,
      { errorPresentation: 'local', params: query, signal },
    ),
    updatePaymentTerms: (
      salesOrderId: string,
      data: SalesOrderPaymentTermsRequestDto,
      signal: AbortSignal,
    ) => client.patch<SalesOrderDetailDto>(
      `sales-orders/${encodeURIComponent(salesOrderId)}/payment-terms`,
      data,
      { errorPresentation: 'local', retry: false, signal },
    ),
    updateOrderStatus: (
      salesOrderId: string,
      data: SalesOrderStatusRequestDto,
      signal: AbortSignal,
    ) => client.patch<SalesOrderDetailDto>(
      `sales-orders/${encodeURIComponent(salesOrderId)}/order-status`,
      data,
      // 取消不是幂等操作：网络结果未知时禁止自动重放，避免重复提交。
      { errorPresentation: 'local', retry: false, signal },
    ),
    terminationContext: (salesOrderId: string, signal: AbortSignal) =>
      client.get<SalesOrderTerminationContextDto>(
        `sales-orders/${encodeURIComponent(salesOrderId)}/termination-context`,
        { errorPresentation: 'local', signal },
      ),
    terminate: (
      salesOrderId: string,
      data: SalesOrderTerminationRequestDto,
      signal: AbortSignal,
    ) => client.post<SalesOrderDetailDto>(
      `sales-orders/${encodeURIComponent(salesOrderId)}/termination`,
      data,
      { errorPresentation: 'local', retry: false, signal },
    ),
    terminationReversalContext: (salesOrderId: string, signal: AbortSignal) =>
      client.get<SalesOrderTerminationReversalContextDto>(
        `sales-orders/${encodeURIComponent(salesOrderId)}/termination-reversal-context`,
        { errorPresentation: 'local', signal },
      ),
    reverseTermination: (
      salesOrderId: string,
      data: SalesOrderTerminationReversalRequestDto,
      idempotencyKey: string,
      signal: AbortSignal,
    ) => client.post<SalesOrderTerminationReversalResultDto>(
      `sales-orders/${encodeURIComponent(salesOrderId)}/termination-reversals`,
      data,
      {
        errorPresentation: 'local',
        headers: { 'Idempotency-Key': idempotencyKey },
        retry: false,
        signal,
      },
    ),
    purchaseCorrectionContext: (salesOrderId: string, signal: AbortSignal) =>
      client.get<PurchaseCorrectionContextDto>(
        `purchase-order-corrections/context/${encodeURIComponent(salesOrderId)}`,
        { errorPresentation: 'local', signal },
      ),
    applyPurchaseCorrection: (
      data: PurchaseCorrectionRequestDto,
      idempotencyKey: string,
      signal: AbortSignal,
    ) => client.post<PurchaseCorrectionResultDto>(
      'purchase-order-corrections',
      data,
      {
        errorPresentation: 'local',
        headers: { 'Idempotency-Key': idempotencyKey },
        retry: false,
        signal,
      },
    ),
    recordPayment: (
      salesOrderId: string,
      data: SalesOrderPaymentRequestDto,
      signal: AbortSignal,
    ) => client.post<SalesOrderDetailDto>(
      `sales-orders/${encodeURIComponent(salesOrderId)}/payments`,
      data,
      { errorPresentation: 'local', retry: false, signal },
    ),
    voidPayment: (
      salesOrderId: string,
      paymentId: string,
      data: SalesOrderPaymentVoidRequestDto,
      signal: AbortSignal,
    ) => client.post<SalesOrderDetailDto>(
      `sales-orders/${encodeURIComponent(salesOrderId)}/payments/${encodeURIComponent(paymentId)}/void`,
      data,
      { errorPresentation: 'local', retry: false, signal },
    ),
    submitDeliveryReceipt: (
      salesOrderId: string,
      data: SalesOrderDeliveryReceiptRequestDto,
      signal: AbortSignal,
    ) => client.post<SalesOrderDetailDto>(
      `sales-orders/${encodeURIComponent(salesOrderId)}/delivery-receipts`,
      data,
      { errorPresentation: 'local', retry: false, signal },
    ),
  }
}

export default createSalesOrdersApi(api)
