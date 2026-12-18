import { Body, Controller, Get, Head, Headers, HttpCode, Param, Post, Query, Req, Res, StreamableFile } from '@nestjs/common'
import { ApiOperation, ApiBody, ApiConsumes, ApiHeader, ApiTags } from '@nestjs/swagger'

import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../openapi/contract-metadata'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { RequirePermissions } from '../auth/decorators/auth.decorators'
import type { SalesOrderDocumentMultipartRequest } from '../sales-orders/documents/sales-order-document-multipart.parser'
import {
  OPERATING_MISC_EXPENSE_PERMISSION_CREATE,
  OPERATING_MISC_EXPENSE_PERMISSION_READ,
  OPERATING_MISC_EXPENSE_PERMISSION_VOID,
} from './operating-misc-expense.contract'
import {
  CreateOperatingMiscExpenseDto,
  OperatingMiscExpenseDto,
  OperatingMiscExpenseIdDto,
  OperatingMiscExpenseListQueryDto,
  OperatingMiscExpenseMediaUploadDto,
  OperatingMiscExpenseOptionsDto,
  OperatingMiscExpensePageDto,
  VoidOperatingMiscExpenseDto,
} from './operating-misc-expense.dto'
import {
  OperatingMiscExpenseDocumentService,
  type OperatingMiscExpenseMediaContent,
} from './operating-misc-expense-document.service'
import { OperatingMiscExpenseQueryService } from './operating-misc-expense-query.service'
import { OperatingMiscExpenseService, type OperatingMiscExpenseCommandContext } from './operating-misc-expense.service'

function contract(operationId: string, mutation = false, errors: ApiContractErrorOptions[] = []) {
  return ApiApplicationContract({
    operationId,
    session: 'required',
    authorization: true,
    csrf: mutation,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED', ...(mutation ? ['CSRF_REJECTED'] : [])] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
      ...errors,
    ],
  })
}

const notFound: ApiContractErrorOptions = { status: 404, codes: ['OPERATING_MISC_EXPENSE_NOT_FOUND'] }
const proofNotFound: ApiContractErrorOptions = {
  status: 404,
  codes: ['OPERATING_MISC_EXPENSE_NOT_FOUND', 'OPERATING_MISC_EXPENSE_PROOF_UNAVAILABLE'],
}
const transitionErrors: ApiContractErrorOptions[] = [
  { status: 409, codes: ['OPERATING_MISC_EXPENSE_STATE_CHANGED', 'OPERATING_MISC_EXPENSE_STATUS_NOT_ALLOWED'] },
]
const proofErrors: ApiContractErrorOptions[] = [
  { status: 422, codes: ['VALIDATION_FAILED', 'OPERATING_MISC_EXPENSE_PROOF_INVALID', 'OPERATING_MISC_EXPENSE_PROOF_TOO_LARGE'] },
  { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
]

function context(request: object): OperatingMiscExpenseCommandContext {
  return { actorUserId: getRequestAuthContext(request).userId, requestId: getRequestId(request) }
}

function actorUserId(request: object): string {
  return getRequestAuthContext(request).userId
}

interface ContentResponse { status(value: number): unknown, setHeader(name: string, value: string): unknown }

function deliver(result: OperatingMiscExpenseMediaContent, response: ContentResponse) {
  response.status(200)
  for (const [name, value] of Object.entries(result.headers)) response.setHeader(name, value)
  return result.stream ? new StreamableFile(result.stream) : undefined
}

const IMAGE_CONTENT = Object.fromEntries(
  ['image/jpeg', 'image/png', 'image/webp'].map(mime => [mime, { schema: { type: 'string', format: 'binary' } }]),
)

@ApiTags('operating-misc-expenses')
@Controller('operating-misc-expenses')
export class OperatingMiscExpenseController {
  constructor(
    private readonly commands: OperatingMiscExpenseService,
    private readonly queries: OperatingMiscExpenseQueryService,
    private readonly documents: OperatingMiscExpenseDocumentService,
  ) {}

  /** 新建表单所需的类别映射、可选结算方式与结算对象候选用户。 */
  @ApiOperation({
    summary: '查询运营杂项费用选项',
    description: '查询运营杂项费用可选项，供表单与筛选器使用。',
  })
  @Get('options')
  @RequirePermissions(OPERATING_MISC_EXPENSE_PERMISSION_CREATE)
  @ApiContractResponse({ status: 200, type: OperatingMiscExpenseOptionsDto })
  @contract('operating_misc_expenses_options')
  options() {
    return this.queries.options()
  }

  @ApiOperation({
    summary: '查询运营杂项费用列表',
    description: '分页查询运营杂项费用，支持接口声明的筛选、分页与排序条件。',
  })
  @Get()
  @RequirePermissions(OPERATING_MISC_EXPENSE_PERMISSION_READ)
  @ApiContractResponse({ status: 200, type: OperatingMiscExpensePageDto })
  @contract('operating_misc_expenses_list')
  list(@Query() query: OperatingMiscExpenseListQueryDto) {
    return this.queries.list(query)
  }

  @ApiOperation({
    summary: '查询运营杂项费用详情',
    description: '按请求标识查询运营杂项费用详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id')
  @RequirePermissions(OPERATING_MISC_EXPENSE_PERMISSION_READ)
  @ApiContractResponse({ status: 200, type: OperatingMiscExpenseDto })
  @contract('operating_misc_expenses_get', false, [notFound])
  get(@Param() params: OperatingMiscExpenseIdDto) {
    return this.queries.get(params.id)
  }

  @ApiOperation({
    summary: '查询运营杂项费用付款凭证详情',
    description: '按请求标识查询运营杂项费用付款凭证详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id/payment-proof-content')
  @RequirePermissions(OPERATING_MISC_EXPENSE_PERMISSION_READ)
  @contract('operating_misc_expenses_get_payment_proof', false, [proofNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: '私有付款凭证图片内容。', content: IMAGE_CONTENT })
  async getProof(@Param() params: OperatingMiscExpenseIdDto, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.proofAsset(params.id)
    return deliver(await this.documents.content(asset, 'GET'), response)
  }

  @ApiOperation({
    summary: '读取运营杂项费用付款凭证响应头',
    description: '读取运营杂项费用付款凭证的响应头信息，不返回响应体。',
  })
  @Head(':id/payment-proof-content')
  @RequirePermissions(OPERATING_MISC_EXPENSE_PERMISSION_READ)
  @contract('operating_misc_expenses_head_payment_proof', false, [proofNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: '付款凭证响应头信息，不返回响应体。' })
  async headProof(@Param() params: OperatingMiscExpenseIdDto, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.proofAsset(params.id)
    return deliver(await this.documents.content(asset, 'HEAD'), response)
  }

  @ApiOperation({
    summary: '上传运营杂项费用付款凭证',
    description: '上传运营杂项费用付款凭证文件；服务端校验文件类型与大小后返回媒体资产信息。',
  })
  @Post('payment-proof-uploads')
  @HttpCode(201)
  @RequirePermissions(OPERATING_MISC_EXPENSE_PERMISSION_CREATE)
  @ApiConsumes('multipart/form-data')
  @ApiBody({ schema: { type: 'object', required: ['mediaType', 'file'], additionalProperties: false, properties: { mediaType: { type: 'string', enum: ['IMAGE'], description: '上传媒体类型。', example: 'IMAGE' }, file: { type: 'string', format: 'binary', description: '上传文件内容。' } } } })
  @ApiContractResponse({ status: 201, type: OperatingMiscExpenseMediaUploadDto })
  @contract('operating_misc_expenses_upload_payment_proof', true, proofErrors)
  uploadPaymentProof(@Req() request: SalesOrderDocumentMultipartRequest) {
    return this.documents.stageProof(actorUserId(request), request)
  }

  @ApiOperation({
    summary: '创建运营杂项费用',
    description: '创建运营杂项费用；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post()
  @HttpCode(201)
  @RequirePermissions(OPERATING_MISC_EXPENSE_PERMISSION_CREATE)
  @ApiHeader({ name: 'Idempotency-Key', required: true, schema: { type: 'string', format: 'uuid', example: '00000000-0000-4000-8000-000000000001' }, description: '幂等请求标识（UUID）；相同重试复用同一值。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiContractResponse({ status: 201, type: OperatingMiscExpenseDto })
  @contract('operating_misc_expenses_create', true, [
    {
      status: 409,
      codes: [
        'OPERATING_MISC_EXPENSE_ACCOUNT_UNAVAILABLE',
        'OPERATING_MISC_EXPENSE_POSTING_UNAVAILABLE',
        'OPERATING_MISC_EXPENSE_PROOF_UNAVAILABLE',
        'OPERATING_MISC_EXPENSE_NUMBER_UNAVAILABLE',
        'OPERATING_MISC_EXPENSE_IDEMPOTENCY_CONFLICT',
        'OPERATING_MISC_EXPENSE_CONFLICT',
      ],
    },
    { status: 422, codes: ['VALIDATION_FAILED', 'OPERATING_MISC_EXPENSE_VALIDATION_FAILED'] },
    { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
  ])
  create(@Body() body: CreateOperatingMiscExpenseDto, @Headers('idempotency-key') key: unknown, @Req() request: object) {
    return this.commands.create(context(request), body, key)
  }

  @ApiOperation({
    summary: '作废运营杂项费用',
    description: '作废运营杂项费用，按业务规则校验并保留操作留痕。',
  })
  @Post(':id/voids')
  @HttpCode(200)
  @RequirePermissions(OPERATING_MISC_EXPENSE_PERMISSION_VOID)
  @ApiContractResponse({ status: 200, type: OperatingMiscExpenseDto })
  @contract('operating_misc_expenses_void', true, [
    notFound,
    ...transitionErrors,
    { status: 409, codes: ['OPERATING_MISC_EXPENSE_POSTING_UNAVAILABLE'] },
    { status: 422, codes: ['VALIDATION_FAILED', 'OPERATING_MISC_EXPENSE_VALIDATION_FAILED'] },
  ])
  void(@Param() params: OperatingMiscExpenseIdDto, @Body() body: VoidOperatingMiscExpenseDto, @Req() request: object) {
    return this.commands.void(context(request), params.id, body)
  }
}
