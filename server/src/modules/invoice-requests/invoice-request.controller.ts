import { Body, Controller, Get, Head, Headers, HttpCode, Param, Patch, Post, Query, Req, Res, StreamableFile } from '@nestjs/common'
import { ApiOperation, ApiBody, ApiConsumes, ApiHeader, ApiQuery, ApiTags } from '@nestjs/swagger'
import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../openapi/contract-metadata'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { RequireAnyPermissions, RequirePermissions } from '../auth/decorators/auth.decorators'
import { CurrentUserId, resolveDataScopeActor } from '../auth/decorators/current-user-id.decorator'
import type { SalesOrderDocumentMultipartRequest } from '../sales-orders/documents/sales-order-document-multipart.parser'
import { InvoiceRequestDocumentService, type InvoiceRequestDocumentContent } from './invoice-request-document.service'
import {
  InvoiceRequestBatchSettleDto, InvoiceRequestBatchSettleResultDto,
  InvoiceRequestCancelDto, InvoiceRequestDto, InvoiceRequestIdDto, InvoiceRequestListQueryDto, InvoiceRequestNotifyDto,
  InvoiceRequestPageDto, InvoiceRequestResubmitDto, InvoiceRequestReturnDto, InvoiceRequestSalesOrderLinkDto, InvoiceRequestSettleDto, InvoiceRequestStatusCountsDto,
  InvoiceRequestStatusCountsQueryDto, InvoiceRequestSubmitDto,
} from './invoice-request.dto'
import { InvoiceRequestImportBatchDto, InvoiceRequestImportBatchResultDto } from './invoice-request-import.dto'
import { InvoiceRequestImportService } from './invoice-request-import.service'
import { InvoiceRequestQueryService } from './invoice-request-query.service'
import { INVOICE_DOCUMENT_VARIANT_NAMES } from './invoice-request.logic'
import { InvoiceRequestService, type InvoiceRequestCommandContext } from './invoice-request.service'

function contract(operationId: string, mutation = false, errors: ApiContractErrorOptions[] = []) {
  return ApiApplicationContract({
    operationId, session: 'required', authorization: true, csrf: mutation, badRequest: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED', 'INVOICE_REQUEST_OWNER_ONLY', ...(mutation ? ['CSRF_REJECTED'] : [])] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
      ...errors,
    ],
  })
}

const notFound: ApiContractErrorOptions = { status: 404, codes: ['INVOICE_REQUEST_NOT_FOUND', 'INVOICE_REQUEST_DOCUMENT_REQUIRED'] }
const submitErrors: ApiContractErrorOptions[] = [
  { status: 409, codes: ['INVOICE_REQUEST_DUPLICATE_SUSPECTED', 'INVOICE_REQUEST_CONFLICT', 'INVOICE_REQUEST_NUMBER_UNAVAILABLE', 'INVOICE_REQUEST_STATE_CHANGED'] },
  { status: 422, codes: ['VALIDATION_FAILED', 'INVOICE_REQUEST_TOTAL_MISMATCH', 'INVOICE_REQUEST_SALES_ORDER_INVALID'] },
]
const transitionErrors: ApiContractErrorOptions[] = [
  { status: 409, codes: ['INVOICE_REQUEST_STATE_CHANGED', 'INVOICE_REQUEST_STATUS_NOT_ALLOWED'] },
]
const documentErrors: ApiContractErrorOptions[] = [
  { status: 409, codes: ['INVOICE_REQUEST_STATE_CHANGED', 'INVOICE_REQUEST_STATUS_NOT_ALLOWED', 'INVOICE_REQUEST_DOCUMENT_EXISTS'] },
  { status: 422, codes: ['VALIDATION_FAILED', 'INVOICE_REQUEST_DOCUMENT_INVALID', 'INVOICE_REQUEST_DOCUMENT_TOO_LARGE', 'INVOICE_REQUEST_DOCUMENT_UNAVAILABLE'] },
  { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
]
const settleErrors: ApiContractErrorOptions[] = [
  { status: 409, codes: ['INVOICE_REQUEST_STATE_CHANGED', 'INVOICE_REQUEST_STATUS_NOT_ALLOWED', 'INVOICE_REQUEST_RATE_CHANGED', 'INVOICE_REQUEST_RATE_UNAVAILABLE', 'INVOICE_REQUEST_POSTING_ACCOUNT_UNAVAILABLE', 'INVOICE_REQUEST_POSTING_UNAVAILABLE'] },
  { status: 422, codes: ['VALIDATION_FAILED', 'INVOICE_REQUEST_SETTLE_WAIT_PERIOD', 'INVOICE_REQUEST_DOCUMENT_REQUIRED'] },
]
const batchSettleErrors: ApiContractErrorOptions[] = [
  { status: 409, codes: ['INVOICE_REQUEST_BATCH_SETTLE_INVALID', 'INVOICE_REQUEST_RATE_CHANGED', 'INVOICE_REQUEST_RATE_UNAVAILABLE', 'INVOICE_REQUEST_POSTING_ACCOUNT_UNAVAILABLE', 'INVOICE_REQUEST_POSTING_UNAVAILABLE'] },
]

function context(request: object): InvoiceRequestCommandContext {
  return { actorUserId: getRequestAuthContext(request).userId, requestId: getRequestId(request) }
}
interface ContentResponse { status(value: number): unknown, setHeader(name: string, value: string): unknown }
function deliver(result: InvoiceRequestDocumentContent, response: ContentResponse) {
  response.status(200)
  for (const [name, value] of Object.entries(result.headers)) response.setHeader(name, value)
  return result.stream ? new StreamableFile(result.stream) : undefined
}

@ApiTags('invoice-requests')
@Controller('invoice-requests')
export class InvoiceRequestController {
  constructor(
    private readonly commands: InvoiceRequestService,
    private readonly queries: InvoiceRequestQueryService,
    private readonly documents: InvoiceRequestDocumentService,
    private readonly imports: InvoiceRequestImportService,
  ) {}

  @ApiOperation({
    summary: '查询开票申请列表',
    description: '分页查询开票申请，支持接口声明的筛选、分页与排序条件。',
  })
  @Get() @RequirePermissions('invoice-requests:read') @ApiContractResponse({ status: 200, type: InvoiceRequestPageDto })
  @contract('invoice_requests_list')
  list(@Query() query: InvoiceRequestListQueryDto, @CurrentUserId() actorUserId: string = resolveDataScopeActor()) { return this.queries.list(actorUserId, query) }

  // 必须排在 `:id` 之前，否则会被当成单据主键。
  @ApiOperation({
    summary: '查询开票申请状态统计',
    description: '按状态统计开票申请数量，返回各状态计数。',
  })
  @Get('status-counts') @RequirePermissions('invoice-requests:read') @ApiContractResponse({ status: 200, type: InvoiceRequestStatusCountsDto })
  @contract('invoice_requests_status_counts')
  statusCounts(@Query() query: InvoiceRequestStatusCountsQueryDto, @CurrentUserId() actorUserId: string = resolveDataScopeActor()) { return this.queries.statusCounts(actorUserId, query) }

  @ApiOperation({
    summary: '查询开票申请详情',
    description: '按请求标识查询开票申请详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id') @RequirePermissions('invoice-requests:read')
  @ApiContractResponse({ status: 200, type: InvoiceRequestDto, description: '详情。跨提交人权限的视角额外返回全库疑似重复提示（duplicateSuspected / duplicateSuspects），仅提示不阻断。' })
  @contract('invoice_requests_get', false, [notFound])
  detail(@Param() params: InvoiceRequestIdDto, @CurrentUserId() actorUserId: string = resolveDataScopeActor()) { return this.queries.get(actorUserId, params.id) }

  @ApiOperation({
    summary: '创建开票申请',
    description: '创建开票申请；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post() @HttpCode(201) @RequirePermissions('invoice-requests:create')
  @ApiHeader({ name: 'Idempotency-Key', required: true, schema: { type: 'string', format: 'uuid', example: '00000000-0000-4000-8000-000000000001' }, description: '幂等请求标识（UUID）；相同重试复用同一值。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiContractResponse({ status: 201, type: InvoiceRequestDto }) @contract('invoice_requests_create', true, submitErrors)
  create(@Body() input: InvoiceRequestSubmitDto, @Headers('idempotency-key') key: unknown, @Req() request: object) { return this.commands.submit(context(request), input, key) }

  /**
   * 代导入历史单据：逐条独立事务，失败只影响本条（回执里带 sourceRef 与错误码）。
   * 归属写到 ownerUserId，操作人记在 submitted_on_behalf_by_user_id，全程不发通知。
   */
  @ApiOperation({
    summary: '导入开票申请',
    description: '导入开票申请数据，按导入规则校验并返回处理结果。',
  })
  @Post('imports') @HttpCode(201) @RequirePermissions('invoice-requests:import')
  @ApiContractResponse({ status: 201, type: InvoiceRequestImportBatchResultDto, description: '逐条回执；单条失败不影响其他条，整体仍返回 201。' })
  @contract('invoice_requests_import', true)
  importBatch(@Body() input: InvoiceRequestImportBatchDto, @Req() request: object) {
    return this.imports.importBatch(context(request), input)
  }

  @ApiOperation({
    summary: '重新提交开票申请',
    description: '重新提交开票申请，复用或更新原申请并重新进入审核。',
  })
  @Post(':id/resubmissions') @HttpCode(200) @RequirePermissions('invoice-requests:create')
  @ApiContractResponse({ status: 200, type: InvoiceRequestDto }) @contract('invoice_requests_resubmit', true, [notFound, ...submitErrors, ...transitionErrors])
  resubmit(@Param() params: InvoiceRequestIdDto, @Body() input: InvoiceRequestResubmitDto, @Req() request: object) { return this.commands.resubmit(context(request), params.id, input) }

  @ApiOperation({
    summary: '关联开票申请销售单',
    description: '设置、修改或清空开票申请的关联销售单；只能关联开票申请人本人出单的销售单，不校验双方金额。',
  })
  @Patch(':id/sales-order') @RequireAnyPermissions('invoice-requests:create', 'invoice-requests:read-all')
  @ApiContractResponse({ status: 200, type: InvoiceRequestDto })
  @contract('invoice_requests_link_sales_order', true, [notFound, ...transitionErrors, { status: 422, codes: ['VALIDATION_FAILED', 'INVOICE_REQUEST_SALES_ORDER_INVALID'] }])
  linkSalesOrder(@Param() params: InvoiceRequestIdDto, @Body() input: InvoiceRequestSalesOrderLinkDto, @Req() request: object) { return this.commands.linkSalesOrder(context(request), params.id, input) }

  @ApiOperation({
    summary: '退回开票申请',
    description: '退回开票申请，要求说明原因并回退至允许的前序状态。',
  })
  @Post(':id/returns') @HttpCode(200) @RequirePermissions('invoice-requests:return')
  @ApiContractResponse({ status: 200, type: InvoiceRequestDto }) @contract('invoice_requests_return', true, [notFound, ...transitionErrors])
  returnForCorrection(@Param() params: InvoiceRequestIdDto, @Body() input: InvoiceRequestReturnDto, @Req() request: object) { return this.commands.returnForCorrection(context(request), params.id, input) }

  @ApiOperation({
    summary: '通知开票申请',
    description: '触发开票申请通知，按事件模板与渠道配置投递。',
  })
  @Post(':id/notifications') @HttpCode(200) @RequirePermissions('invoice-requests:review')
  @ApiContractResponse({ status: 200, type: InvoiceRequestDto }) @contract('invoice_requests_notify', true, [notFound, ...transitionErrors])
  notify(@Param() params: InvoiceRequestIdDto, @Body() input: InvoiceRequestNotifyDto, @Req() request: object) { return this.commands.notify(context(request), params.id, input) }

  @ApiOperation({
    summary: '取消开票申请',
    description: '取消开票申请，按业务规则校验允许取消的状态。',
  })
  @Post(':id/cancellations') @HttpCode(200) @RequirePermissions('invoice-requests:cancel')
  @ApiContractResponse({ status: 200, type: InvoiceRequestDto }) @contract('invoice_requests_cancel', true, [notFound, ...transitionErrors])
  cancel(@Param() params: InvoiceRequestIdDto, @Body() input: InvoiceRequestCancelDto, @Req() request: object) { return this.commands.cancel(context(request), params.id, input) }

  @ApiOperation({
    summary: '结算开票申请',
    description: '结算开票申请，按金额、币种与分摊口径写入结算结果。',
  })
  @Post(':id/settlements') @HttpCode(200) @RequirePermissions('invoice-requests:settle')
  @ApiContractResponse({ status: 200, type: InvoiceRequestDto }) @contract('invoice_requests_settle', true, [notFound, ...settleErrors])
  settle(@Param() params: InvoiceRequestIdDto, @Body() input: InvoiceRequestSettleDto, @Req() request: object) { return this.commands.settle(context(request), params.id, input) }

  /**
   * 批量结算：一次最多 50 张，整批共用一份汇率，单事务全有或全无。
   * 任一张不可结算时整批拒绝，fieldErrors.invalidItems 逐张给出原因。
   */
  @ApiOperation({
    summary: '结算开票申请批次',
    description: '结算开票申请批次，按金额、币种与分摊口径写入结算结果。',
  })
  @Post('batch-settlements') @HttpCode(200) @RequirePermissions('invoice-requests:settle')
  @ApiContractResponse({ status: 200, type: InvoiceRequestBatchSettleResultDto })
  @contract('invoice_requests_batch_settle', true, batchSettleErrors)
  batchSettle(@Body() input: InvoiceRequestBatchSettleDto, @Req() request: object) { return this.commands.batchSettle(context(request), input) }

  @ApiOperation({
    summary: '上传开票申请单据',
    description: '上传开票申请单据文件；服务端校验文件类型与大小后返回媒体资产信息。',
  })
  @Post(':id/document-uploads') @HttpCode(201) @RequirePermissions('invoice-requests:document') @ApiConsumes('multipart/form-data')
  @ApiBody({ schema: { type: 'object', required: ['mediaType', 'file'], additionalProperties: false, properties: { mediaType: { type: 'string', enum: ['IMAGE'], description: '上传媒体类型。', example: 'IMAGE' }, file: { type: 'string', format: 'binary', description: '上传文件内容。' } } } })
  @ApiContractResponse({ status: 201, type: InvoiceRequestDto }) @contract('invoice_requests_upload_document', true, [notFound, ...documentErrors])
  uploadDocument(@Param() params: InvoiceRequestIdDto, @Req() request: SalesOrderDocumentMultipartRequest) {
    return this.upload(params.id, request)
  }

  @ApiOperation({
    summary: '查询开票申请单据详情',
    description: '按请求标识查询开票申请单据详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id/document') @RequirePermissions('invoice-requests:read') @contract('invoice_requests_get_document', false, [notFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiQuery({ name: 'variant', required: false, description: '派生呈现变体：thumb（列表缩略图，webp）。按需派生并由浏览器长期私有缓存。', schema: { type: 'string', enum: [...INVOICE_DOCUMENT_VARIANT_NAMES], example: 'thumb' } })
  @ApiContractResponse({ status: 200, description: '私有发票照片内容。', content: Object.fromEntries(['image/jpeg', 'image/png', 'image/webp'].map(mime => [mime, { schema: { type: 'string', format: 'binary' } }])) })
  async document(@Param() params: InvoiceRequestIdDto, @Query('variant') variant: unknown, @CurrentUserId() actorUserId: string = resolveDataScopeActor(), @Res({ passthrough: true }) response: ContentResponse) {
    return deliver(await this.documents.content(await this.queries.documentAsset(actorUserId, params.id), 'GET', variant), response)
  }

  @ApiOperation({
    summary: '读取开票申请单据响应头',
    description: '读取开票申请单据的响应头信息，不返回响应体。',
  })
  @Head(':id/document') @RequirePermissions('invoice-requests:read') @contract('invoice_requests_head_document', false, [notFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiQuery({ name: 'variant', required: false, description: '派生呈现变体：thumb（列表缩略图，webp）。按需派生并由浏览器长期私有缓存。', schema: { type: 'string', enum: [...INVOICE_DOCUMENT_VARIANT_NAMES], example: 'thumb' } })
  @ApiContractResponse({ status: 200, description: '发票照片响应头信息，不返回响应体。' })
  async headDocument(@Param() params: InvoiceRequestIdDto, @Query('variant') variant: unknown, @CurrentUserId() actorUserId: string = resolveDataScopeActor(), @Res({ passthrough: true }) response: ContentResponse) {
    return deliver(await this.documents.content(await this.queries.documentAsset(actorUserId, params.id), 'HEAD', variant), response)
  }

  /**
   * 上传以 multipart 承载，媒体文件必须最后由「解析器 → 暂存」这一条链路接管，
   * 所以单据 id 与请求体在同一个方法里串起来。
   */
  private async upload(id: string, request: SalesOrderDocumentMultipartRequest): Promise<InvoiceRequestDto> {
    const commandContext = context(request)
    const staged = await this.documents.stage(commandContext.actorUserId, request)
    return await this.commands.uploadDocument(commandContext, id, staged.mediaAssetId)
  }
}
