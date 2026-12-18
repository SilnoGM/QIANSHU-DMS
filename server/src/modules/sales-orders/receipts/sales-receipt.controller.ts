import { Body, Controller, Get, Head, Headers, HttpCode, HttpStatus, Param, Post, Query, Req, Res, StreamableFile, applyDecorators } from '@nestjs/common'
import { ApiOperation, ApiHeader, ApiTags } from '@nestjs/swagger'
import { getRequestId } from '../../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../../openapi/api-contract.decorator'
import { ApiContractResponse } from '../../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../../auth/auth-context'
import { RequirePermissions } from '../../auth/decorators/auth.decorators'
import { CurrentUserId, resolveDataScopeActor } from '../../auth/decorators/current-user-id.decorator'
import { SalesReceiptActionDto, SalesReceiptApprovalContextDto, SalesReceiptApproveDto, SalesReceiptCancelDto, SalesReceiptIdDto, SalesReceiptListQueryDto, SalesReceiptOrderIdDto, SalesReceiptOrderRequestIdDto, SalesReceiptOrderVoucherIdDto, SalesReceiptRejectDto, SalesReceiptRequestCreateDto, SalesReceiptRequestDetailDto, SalesReceiptRequestPageDto } from '../dto/sales-receipt.dto'
import { SalesReceiptService } from './sales-receipt.service'
import { SalesReceiptQueryService } from './sales-receipt-query.service'
import { SalesReceiptVoucherService } from './sales-receipt-voucher.service'
import type { SalesOrderDocumentContentResponse } from '../documents/sales-order-document.service'

function contract(operationId: string, mutation = false) {
  return ApiApplicationContract({ operationId, session: 'required', authorization: true, csrf: mutation, badRequest: true, resourceLocator: true, conflict: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED', ...(mutation ? ['CSRF_REJECTED'] : [])] },
      { status: 404, codes: ['SALES_RECEIPT_NOT_FOUND', 'SALES_ORDER_NOT_FOUND', 'SALES_ORDER_DOCUMENT_NOT_FOUND'] },
      { status: 409, codes: ['SALES_RECEIPT_STATE_CHANGED', 'SALES_RECEIPT_CONTEXT_CHANGED', 'SALES_RECEIPT_IDEMPOTENCY_CONFLICT', 'SALES_RECEIPT_REVERSAL_CONFLICT', 'SALES_RECEIPT_NUMBERING_UNAVAILABLE', 'SALES_RECEIPT_NUMBER_CONFLICT'] },
      { status: 422, codes: ['VALIDATION_FAILED', 'SALES_ORDER_CANCELLED', 'SALES_ORDER_COMPLETED', 'SALES_ORDER_PAYMENT_AMOUNT_INVALID', 'SALES_ORDER_AMOUNT_INVALID', 'SALES_ORDER_PAYMENT_METHOD_UNAVAILABLE', 'SALES_ORDER_DOCUMENT_UNAVAILABLE', 'SALES_RECEIPT_AMOUNT_EXCEEDS_AVAILABLE', 'SALES_RECEIPT_RATE_UNAVAILABLE', 'SALES_RECEIPT_CNY_AMOUNT_INVALID', 'SALES_RECEIPT_POSTING_UNAVAILABLE', 'SALES_RECEIPT_VOUCHER_NOT_IMAGE', 'SALES_RECEIPT_VOUCHER_SEND_UNAVAILABLE'] },
      { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
    ] })
}
function context(request: object) { return { actorUserId: getRequestAuthContext(request).userId, requestId: getRequestId(request) } }
interface ContentResponse { setHeader(name: string, value: string): unknown, status(status: number): unknown }
function contentResult(result: SalesOrderDocumentContentResponse, response: ContentResponse) {
  response.status(result.status)
  for (const [key, value] of Object.entries(result.headers)) response.setHeader(key, value)
  return result.stream ? new StreamableFile(result.stream) : undefined
}
function voucherContract(operationId: string, head = false) {
  return applyDecorators(contract(operationId), ApiContractResponse({ status: 200, ...(head ? { description: '收款凭证响应头信息，不返回响应体。' } : { content: { 'image/jpeg': { schema: { type: 'string', format: 'binary' } }, 'image/png': { schema: { type: 'string', format: 'binary' } }, 'image/webp': { schema: { type: 'string', format: 'binary' } }, 'application/pdf': { schema: { type: 'string', format: 'binary' } } } }) }), ApiContractResponse({ status: 304, description: '凭证 ETag 匹配，内容未修改。' }))
}

@ApiTags('sales-receipt-requests')
@Controller('sales-receipt-requests')
export class SalesReceiptController {
  constructor(private readonly commands: SalesReceiptService, private readonly queries: SalesReceiptQueryService, private readonly vouchers: SalesReceiptVoucherService) {}
  @ApiOperation({
    summary: '查询销售收款列表',
    description: '分页查询销售收款，支持接口声明的筛选、分页与排序条件。',
  })
  @Get() @RequirePermissions('sales-receipts:read') @ApiContractResponse({ status: 200, type: SalesReceiptRequestPageDto }) @contract('sales_receipts_list')
  list(@Query() query: SalesReceiptListQueryDto, @CurrentUserId() actorUserId: string = resolveDataScopeActor()) { return this.queries.list(query, undefined, actorUserId) }
  @ApiOperation({
    summary: '查询销售收款详情',
    description: '按请求标识查询销售收款详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id') @RequirePermissions('sales-receipts:read') @ApiContractResponse({ status: 200, type: SalesReceiptRequestDetailDto }) @contract('sales_receipts_get')
  detail(@Param() params: SalesReceiptIdDto, @CurrentUserId() actorUserId: string = resolveDataScopeActor()) { return this.queries.getById(params.id, actorUserId) }
  @ApiOperation({
    summary: '查询销售收款审批上下文',
    description: '返回销售收款审批操作所需的上下文与可选项。',
  })
  @Get(':id/approval-context') @RequirePermissions('sales-receipts:read', 'sales-receipts:review') @ApiContractResponse({ status: 200, type: SalesReceiptApprovalContextDto }) @contract('sales_receipts_approval_context')
  preview(@Param() params: SalesReceiptIdDto, @Req() request: object) { return this.commands.approvalContext(context(request), params.id) }
  @ApiOperation({
    summary: '发送销售收款凭证',
    description: '发送销售收款凭证，按渠道配置执行并记录投递结果。',
  })
  @Post(':id/send-voucher') @HttpCode(HttpStatus.OK) @RequirePermissions('sales-receipts:review') @ApiContractResponse({ status: 200, type: SalesReceiptRequestDetailDto }) @contract('sales_receipts_send_voucher', true)
  sendVoucher(@Param() params: SalesReceiptIdDto, @Body() body: SalesReceiptActionDto, @Req() request: object) { return this.commands.sendVoucher(context(request), params.id, body) }
  @ApiOperation({
    summary: '跳过销售收款凭证',
    description: '跳过销售收款凭证当前步骤，按流程规则记录原因。',
  })
  @Post(':id/skip-voucher') @HttpCode(HttpStatus.OK) @RequirePermissions('sales-receipts:review') @ApiContractResponse({ status: 200, type: SalesReceiptRequestDetailDto }) @contract('sales_receipts_skip_voucher', true)
  skipVoucher(@Param() params: SalesReceiptIdDto, @Body() body: SalesReceiptActionDto, @Req() request: object) { return this.commands.skipVoucher(context(request), params.id, body) }
  @ApiOperation({
    summary: '重开销售收款凭证',
    description: '重开销售收款凭证，按状态机与权限校验后恢复处理。',
  })
  @Post(':id/reopen-voucher') @HttpCode(HttpStatus.OK) @RequirePermissions('sales-receipts:review') @ApiContractResponse({ status: 200, type: SalesReceiptRequestDetailDto }) @contract('sales_receipts_reopen_voucher', true)
  reopenVoucher(@Param() params: SalesReceiptIdDto, @Body() body: SalesReceiptActionDto, @Req() request: object) { return this.commands.reopenVoucher(context(request), params.id, body) }
  @ApiOperation({
    summary: '确认销售收款',
    description: '确认销售收款，按业务规则推进状态并返回最新结果。',
  })
  @Post(':id/confirm') @HttpCode(HttpStatus.OK) @RequirePermissions('sales-receipts:review') @ApiContractResponse({ status: 200, type: SalesReceiptRequestDetailDto }) @contract('sales_receipts_confirm', true)
  confirm(@Param() params: SalesReceiptIdDto, @Body() body: SalesReceiptActionDto, @Req() request: object) { return this.commands.confirm(context(request), params.id, body) }
  @ApiOperation({
    summary: '审批销售收款',
    description: '审批销售收款，按当前状态与权限要求推进业务流转。',
  })
  @Post(':id/approve') @HttpCode(HttpStatus.OK) @RequirePermissions('sales-receipts:review') @ApiContractResponse({ status: 200, type: SalesReceiptRequestDetailDto }) @contract('sales_receipts_approve', true)
  approve(@Param() params: SalesReceiptIdDto, @Body() body: SalesReceiptApproveDto, @Req() request: object) { return this.commands.approve(context(request), params.id, body) }
  @ApiOperation({
    summary: '驳回销售收款',
    description: '驳回销售收款，要求填写原因并推进至对应驳回状态。',
  })
  @Post(':id/reject') @HttpCode(HttpStatus.OK) @RequirePermissions('sales-receipts:review') @ApiContractResponse({ status: 200, type: SalesReceiptRequestDetailDto }) @contract('sales_receipts_reject', true)
  reject(@Param() params: SalesReceiptIdDto, @Body() body: SalesReceiptRejectDto, @Req() request: object) { return this.commands.reject(context(request), params.id, body) }
  @ApiOperation({
    summary: '查询销售收款凭证详情',
    description: '按请求标识查询销售收款凭证详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id/voucher') @RequirePermissions('sales-receipts:read') @voucherContract('sales_receipts_get_voucher')
  async voucher(@Param() params: SalesReceiptIdDto, @CurrentUserId() actorUserId: string = resolveDataScopeActor(), @Headers('if-none-match') tag: unknown, @Res({ passthrough: true }) response: ContentResponse) { return contentResult(await this.vouchers.resolveContent(params.id, undefined, tag, 'GET', actorUserId), response) }
  @ApiOperation({
    summary: '读取销售收款凭证响应头',
    description: '读取销售收款凭证的响应头信息，不返回响应体。',
  })
  @Head(':id/voucher') @RequirePermissions('sales-receipts:read') @voucherContract('sales_receipts_head_voucher', true)
  async headVoucher(@Param() params: SalesReceiptIdDto, @CurrentUserId() actorUserId: string = resolveDataScopeActor(), @Headers('if-none-match') tag: unknown, @Res({ passthrough: true }) response: ContentResponse) { contentResult(await this.vouchers.resolveContent(params.id, undefined, tag, 'HEAD', actorUserId), response) }
}

@ApiTags('sales-orders')
@Controller('sales-orders')
export class SalesReceiptOrderController {
  constructor(private readonly commands: SalesReceiptService, private readonly queries: SalesReceiptQueryService, private readonly vouchers: SalesReceiptVoucherService) {}
  @ApiOperation({
    summary: '提交销售订单收款申请',
    description: '提交销售订单收款申请，校验必填信息并推进至待审核或待处理状态。',
  })
  @Post(':salesOrderId/receipt-requests') @HttpCode(HttpStatus.CREATED) @RequirePermissions('sales-orders:payment', 'sales-orders:document') @ApiHeader({ name: 'Idempotency-Key', required: true, schema: { type: 'string', format: 'uuid', example: '00000000-0000-4000-8000-000000000001' }, description: '幂等请求标识（UUID）；相同重试复用同一值。', example: '00000000-0000-4000-8000-000000000001' }) @ApiContractResponse({ status: 201, type: SalesReceiptRequestDetailDto }) @contract('sales_orders_submit_receipt_request', true)
  submit(@Param() params: SalesReceiptOrderIdDto, @Body() body: SalesReceiptRequestCreateDto, @Headers('idempotency-key') key: unknown, @Req() request: object) { return this.commands.submit(context(request), params.salesOrderId, body, key) }
  @ApiOperation({
    summary: '查询销售订单收款申请列表',
    description: '分页查询销售订单收款申请，支持接口声明的筛选、分页与排序条件。',
  })
  @Get(':salesOrderId/receipt-requests') @RequirePermissions('sales-orders:read') @ApiContractResponse({ status: 200, type: SalesReceiptRequestPageDto }) @contract('sales_orders_list_receipt_requests')
  list(@Param() params: SalesReceiptOrderIdDto, @Query() query: SalesReceiptListQueryDto, @CurrentUserId() actorUserId: string = resolveDataScopeActor()) { return this.queries.list(query, params.salesOrderId, actorUserId) }
  @ApiOperation({
    summary: '取消销售订单收款申请',
    description: '取消销售订单收款申请，按业务规则校验允许取消的状态。',
  })
  @Post(':salesOrderId/receipt-requests/:requestId/cancel') @HttpCode(HttpStatus.OK) @RequirePermissions('sales-orders:payment', 'sales-orders:document') @ApiContractResponse({ status: 200, type: SalesReceiptRequestDetailDto }) @contract('sales_orders_cancel_receipt_request', true)
  cancel(@Param() params: SalesReceiptOrderRequestIdDto, @Body() body: SalesReceiptCancelDto, @Req() request: object) { return this.commands.cancel(context(request), params.salesOrderId, params.requestId, body) }
  @ApiOperation({
    summary: '查询销售订单收款凭证详情',
    description: '按请求标识查询销售订单收款凭证详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':salesOrderId/receipt-requests/:requestId/voucher') @RequirePermissions('sales-orders:read') @voucherContract('sales_orders_get_receipt_voucher')
  async voucher(@Param() params: SalesReceiptOrderVoucherIdDto, @CurrentUserId() actorUserId: string = resolveDataScopeActor(), @Headers('if-none-match') tag: unknown, @Res({ passthrough: true }) response: ContentResponse) { return contentResult(await this.vouchers.resolveContent(params.requestId, params.salesOrderId, tag, 'GET', actorUserId), response) }
  @ApiOperation({
    summary: '读取销售订单收款凭证响应头',
    description: '读取销售订单收款凭证的响应头信息，不返回响应体。',
  })
  @Head(':salesOrderId/receipt-requests/:requestId/voucher') @RequirePermissions('sales-orders:read') @voucherContract('sales_orders_head_receipt_voucher', true)
  async headVoucher(@Param() params: SalesReceiptOrderVoucherIdDto, @CurrentUserId() actorUserId: string = resolveDataScopeActor(), @Headers('if-none-match') tag: unknown, @Res({ passthrough: true }) response: ContentResponse) { contentResult(await this.vouchers.resolveContent(params.requestId, params.salesOrderId, tag, 'HEAD', actorUserId), response) }
}
