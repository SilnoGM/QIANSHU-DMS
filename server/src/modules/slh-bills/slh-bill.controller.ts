import { Body, Controller, Get, Head, Headers, HttpCode, Param, Post, Query, Req, Res, StreamableFile } from '@nestjs/common'
import { ApiOperation, ApiBody, ApiConsumes, ApiHeader, ApiTags } from '@nestjs/swagger'
import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../openapi/contract-metadata'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { RequirePermissions } from '../auth/decorators/auth.decorators'
import type { SalesOrderDocumentMultipartRequest } from '../sales-orders/documents/sales-order-document-multipart.parser'
import { SLH_BILL_SOURCE_MIME, SlhBillSourceFileService, type SlhBillSourceContent } from './slh-bill-source-file.service'
import { SlhBillService } from './slh-bill.service'
import { SlhBillQueryService } from './slh-bill-query.service'
import {
  SlhBillDto, SlhBillIdDto, SlhBillImportCreateDto, SlhBillImportPreviewDto, SlhBillLineListQueryDto,
  SlhBillLinePageDto, SlhBillListQueryDto, SlhBillMediaAssetDto, SlhBillPageDto, SlhBillStagedFileDto,
  SlhBillStatusCountsDto, SlhBillStatusCountsQueryDto,
} from './slh-bill.dto'

function contract(operationId: string, mutation = false, errors: ApiContractErrorOptions[] = []) {
  return ApiApplicationContract({ operationId, session: 'required', authorization: true, csrf: mutation, badRequest: true, validation: true, privateNoStore: true,
    errors: [{ status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED', ...(mutation ? ['CSRF_REJECTED'] : [])] }, { status: 422, codes: ['VALIDATION_FAILED'] }, ...errors] })
}
const notFound: ApiContractErrorOptions = { status: 404, codes: ['SLH_BILL_NOT_FOUND', 'SLH_BILL_SOURCE_FILE_UNAVAILABLE'] }
const importErrors: ApiContractErrorOptions[] = [
  { status: 409, codes: ['SLH_BILL_CONFLICT', 'SLH_BILL_STATE_CHANGED', 'SLH_BILL_IDEMPOTENCY_CONFLICT', 'SLH_BILL_DUPLICATE_PERIOD', 'SLH_BILL_NUMBERING_UNAVAILABLE', 'SLH_BILL_RATE_UNAVAILABLE', 'SLH_BILL_CHARGE_DIFFERENCES_UNACKNOWLEDGED', 'SLH_BILL_SUPERSEDE_HAS_SETTLEMENTS', 'SLH_BILL_CREDIT_ORIGINAL_NOT_READY', 'SLH_BILL_POSTED_CORRECTION_UNACKNOWLEDGED'] },
  { status: 422, codes: ['VALIDATION_FAILED', 'SLH_BILL_CONTENT_INVALID', 'SLH_BILL_SOURCE_FILE_INVALID', 'SLH_BILL_SOURCE_FILE_UNAVAILABLE', 'SLH_BILL_CREDIT_LINK_REQUIRED', 'SLH_BILL_CREDIT_LINK_INVALID'] },
  { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
]
function context(request: object) { return { actorUserId: getRequestAuthContext(request).userId, requestId: getRequestId(request) } }
interface ContentResponse { status(value: number): unknown, setHeader(name: string, value: string): unknown }
function deliver(result: SlhBillSourceContent, response: ContentResponse) {
  response.status(200)
  for (const [name, value] of Object.entries(result.headers)) response.setHeader(name, value)
  return result.stream ? new StreamableFile(result.stream) : undefined
}

@ApiTags('slh-bills')
@Controller('slh-bills')
export class SlhBillController {
  constructor(
    private readonly commands: SlhBillService,
    private readonly queries: SlhBillQueryService,
    private readonly sourceFiles: SlhBillSourceFileService,
  ) {}

  @ApiOperation({
    summary: '查询顺联航账单列表',
    description: '分页查询顺联航账单，支持接口声明的筛选、分页与排序条件。',
  })
  @Get() @RequirePermissions('slh-bills:read') @ApiContractResponse({ status: 200, type: SlhBillPageDto }) @contract('slh_bills_list')
  list(@Query() query: SlhBillListQueryDto) { return this.queries.list(query) }

  // 必须排在 `:id` 之前，否则会被当成账单主键。
  @ApiOperation({
    summary: '查询顺联航账单状态统计',
    description: '按状态统计顺联航账单数量，返回各状态计数。',
  })
  @Get('status-counts') @RequirePermissions('slh-bills:read') @ApiContractResponse({ status: 200, type: SlhBillStatusCountsDto }) @contract('slh_bills_status_counts')
  statusCounts(@Query() query: SlhBillStatusCountsQueryDto) { return this.queries.statusCounts(query) }

  @ApiOperation({
    summary: '查询顺联航账单详情',
    description: '按请求标识查询顺联航账单详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id') @RequirePermissions('slh-bills:read') @ApiContractResponse({ status: 200, type: SlhBillDto }) @contract('slh_bills_get', false, [notFound])
  detail(@Param() params: SlhBillIdDto) { return this.queries.get(params.id) }

  @ApiOperation({
    summary: '查询顺联航账单行',
    description: '返回指定顺联航账单的明细行列表。',
  })
  @Get(':id/lines') @RequirePermissions('slh-bills:read') @ApiContractResponse({ status: 200, type: SlhBillLinePageDto }) @contract('slh_bills_lines', false, [notFound])
  lines(@Param() params: SlhBillIdDto, @Query() query: SlhBillLineListQueryDto) { return this.queries.lines({ ...query, id: params.id }) }

  @ApiOperation({
    summary: '上传顺联航账单来源文件',
    description: '上传顺联航账单来源文件文件；服务端校验文件类型与大小后返回媒体资产信息。',
  })
  @Post('source-file-uploads') @HttpCode(201) @RequirePermissions('slh-bills:create') @ApiConsumes('multipart/form-data')
  @ApiBody({ schema: { type: 'object', required: ['mediaType', 'file'], additionalProperties: false, properties: { mediaType: { type: 'string', enum: ['DOCUMENT'], description: '上传媒体类型。', example: 'DOCUMENT' }, file: { type: 'string', format: 'binary', description: '上传文件内容。' } } } })
  @ApiContractResponse({ status: 201, type: SlhBillStagedFileDto }) @contract('slh_bills_upload_source_file', true, importErrors)
  uploadSourceFile(@Req() request: SalesOrderDocumentMultipartRequest) { return this.sourceFiles.upload(context(request).actorUserId, request) }

  @ApiOperation({
    summary: '预览顺联航账单导入',
    description: '预览顺联航账单导入内容，用于操作前确认结果。',
  })
  @Post('import-preview') @HttpCode(200) @RequirePermissions('slh-bills:create') @ApiContractResponse({ status: 200, type: SlhBillImportPreviewDto }) @contract('slh_bills_import_preview', true, importErrors)
  preview(@Body() input: SlhBillMediaAssetDto, @Req() request: object) { return this.commands.preview(context(request), input) }

  @ApiOperation({
    summary: '创建顺联航账单',
    description: '创建顺联航账单；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post() @HttpCode(201) @RequirePermissions('slh-bills:create') @ApiHeader({ name: 'Idempotency-Key', required: true, schema: { type: 'string', format: 'uuid', example: '00000000-0000-4000-8000-000000000001' }, description: '幂等请求标识（UUID）；相同重试复用同一值。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiContractResponse({ status: 201, type: SlhBillDto }) @contract('slh_bills_create', true, importErrors)
  create(@Body() input: SlhBillImportCreateDto, @Headers('idempotency-key') key: unknown, @Req() request: object) { return this.commands.create(context(request), input, key) }

  @ApiOperation({
    summary: '查询顺联航账单来源文件详情',
    description: '按请求标识查询顺联航账单来源文件详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id/source-file') @RequirePermissions('slh-bills:read') @contract('slh_bills_get_source_file', false, [notFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: '私有对账单 XLSX 文件内容。', content: { [SLH_BILL_SOURCE_MIME]: { schema: { type: 'string', format: 'binary' } } } })
  async sourceFile(@Param() params: SlhBillIdDto, @Res({ passthrough: true }) response: ContentResponse) {
    return deliver(await this.sourceFiles.content(await this.commands.sourceFile(params.id), 'GET'), response)
  }

  @ApiOperation({
    summary: '读取顺联航账单来源文件响应头',
    description: '读取顺联航账单来源文件的响应头信息，不返回响应体。',
  })
  @Head(':id/source-file') @RequirePermissions('slh-bills:read') @contract('slh_bills_head_source_file', false, [notFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: '对账单响应头信息，不返回响应体。' })
  async headSourceFile(@Param() params: SlhBillIdDto, @Res({ passthrough: true }) response: ContentResponse) {
    deliver(await this.sourceFiles.content(await this.commands.sourceFile(params.id), 'HEAD'), response)
  }
}
