import { Body, Controller, Get, Head, Headers, HttpCode, Param, Post, Query, Req, Res, StreamableFile } from '@nestjs/common'
import { ApiOperation, ApiBody, ApiConsumes, ApiHeader, ApiTags } from '@nestjs/swagger'

import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../openapi/contract-metadata'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { RequirePermissions } from '../auth/decorators/auth.decorators'
import { CurrentUserId, resolveDataScopeActor } from '../auth/decorators/current-user-id.decorator'
import type { SalesOrderDocumentMultipartRequest } from '../sales-orders/documents/sales-order-document-multipart.parser'
import {
  FUND_WITHDRAWAL_PERMISSION_CREATE,
  FUND_WITHDRAWAL_PERMISSION_REVIEW,
} from './fund-withdrawal.contract'
import {
  ApproveFundWithdrawalDto,
  CreateFundWithdrawalDto,
  FundWithdrawalDto,
  FundWithdrawalIdDto,
  FundWithdrawalListQueryDto,
  FundWithdrawalPageDto,
  FundWithdrawalProofUploadDto,
  RejectFundWithdrawalDto,
} from './fund-withdrawal.dto'
import {
  FundWithdrawalDocumentService,
  type FundWithdrawalProofContent,
} from './fund-withdrawal-document.service'
import { FundWithdrawalQueryService } from './fund-withdrawal-query.service'
import {
  FundWithdrawalService,
  type FundWithdrawalCommandContext,
} from './fund-withdrawal.service'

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

const notFound: ApiContractErrorOptions = { status: 404, codes: ['FUND_WITHDRAWAL_NOT_FOUND'] }
const transitionErrors: ApiContractErrorOptions[] = [
  { status: 409, codes: ['FUND_WITHDRAWAL_STATE_CHANGED', 'FUND_WITHDRAWAL_STATUS_NOT_ALLOWED'] },
]
const proofErrors: ApiContractErrorOptions[] = [
  { status: 409, codes: ['FUND_WITHDRAWAL_STATE_CHANGED', 'FUND_WITHDRAWAL_STATUS_NOT_ALLOWED', 'FUND_WITHDRAWAL_PAYMENT_PROOF_UNAVAILABLE'] },
  { status: 422, codes: ['VALIDATION_FAILED', 'FUND_WITHDRAWAL_PAYMENT_PROOF_INVALID', 'FUND_WITHDRAWAL_PAYMENT_PROOF_TOO_LARGE'] },
  { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
]
const approveErrors: ApiContractErrorOptions[] = [
  { status: 409, codes: ['FUND_WITHDRAWAL_STATE_CHANGED', 'FUND_WITHDRAWAL_STATUS_NOT_ALLOWED', 'FUND_WITHDRAWAL_ACCOUNT_UNAVAILABLE', 'FUND_WITHDRAWAL_POSTING_UNAVAILABLE', 'FUND_WITHDRAWAL_PAYMENT_PROOF_UNAVAILABLE'] },
  { status: 422, codes: ['VALIDATION_FAILED', 'FUND_WITHDRAWAL_PAYMENT_PROOF_REQUIRED'] },
  { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
]

function context(request: object): FundWithdrawalCommandContext {
  return { actorUserId: getRequestAuthContext(request).userId, requestId: getRequestId(request) }
}

function actorUserId(request: object): string {
  return getRequestAuthContext(request).userId
}

interface ContentResponse { status(value: number): unknown, setHeader(name: string, value: string): unknown }

function deliver(result: FundWithdrawalProofContent, response: ContentResponse) {
  response.status(200)
  for (const [name, value] of Object.entries(result.headers)) response.setHeader(name, value)
  return result.stream ? new StreamableFile(result.stream) : undefined
}

@ApiTags('fund-withdrawals')
@Controller('fund-withdrawals')
export class FundWithdrawalController {
  constructor(
    private readonly commands: FundWithdrawalService,
    private readonly queries: FundWithdrawalQueryService,
    private readonly documents: FundWithdrawalDocumentService,
  ) {}

  @ApiOperation({
    summary: '查询我的资金提现列表',
    description: '分页查询我的资金提现，支持接口声明的筛选、分页与排序条件。',
  })
  @Get('me')
  @RequirePermissions(FUND_WITHDRAWAL_PERMISSION_CREATE)
  @ApiContractResponse({ status: 200, type: FundWithdrawalPageDto })
  @contract('fund_withdrawals_list_self')
  listOwn(@Query() query: FundWithdrawalListQueryDto, @Req() request: object) {
    return this.queries.listOwn(actorUserId(request), query)
  }

  @ApiOperation({
    summary: '查询我的资金提现详情',
    description: '按请求标识查询我的资金提现详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get('me/:id')
  @RequirePermissions(FUND_WITHDRAWAL_PERMISSION_CREATE)
  @ApiContractResponse({ status: 200, type: FundWithdrawalDto })
  @contract('fund_withdrawals_get_self', false, [notFound])
  getOwn(@Param() params: FundWithdrawalIdDto, @Req() request: object) {
    return this.queries.getOwn(actorUserId(request), params.id)
  }

  @ApiOperation({
    summary: '查询我的资金提现付款凭证详情',
    description: '按请求标识查询我的资金提现付款凭证详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get('me/:id/payment-proof')
  @RequirePermissions(FUND_WITHDRAWAL_PERMISSION_CREATE)
  @contract('fund_withdrawals_get_payment_proof_self', false, [notFound, { status: 404, codes: ['FUND_WITHDRAWAL_PAYMENT_PROOF_UNAVAILABLE'] }, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: '私有付款凭证图片内容。', content: Object.fromEntries(['image/jpeg', 'image/png', 'image/webp'].map(mime => [mime, { schema: { type: 'string', format: 'binary' } }])) })
  async getOwnPaymentProof(@Param() params: FundWithdrawalIdDto, @Req() request: object, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.proofAssetOwn(actorUserId(request), params.id)
    return deliver(await this.documents.content(asset, 'GET'), response)
  }

  @ApiOperation({
    summary: '读取我的资金提现付款凭证响应头',
    description: '读取我的资金提现付款凭证的响应头信息，不返回响应体。',
  })
  @Head('me/:id/payment-proof')
  @RequirePermissions(FUND_WITHDRAWAL_PERMISSION_CREATE)
  @contract('fund_withdrawals_head_payment_proof_self', false, [notFound, { status: 404, codes: ['FUND_WITHDRAWAL_PAYMENT_PROOF_UNAVAILABLE'] }, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: '付款凭证响应头信息，不返回响应体。' })
  async headOwnPaymentProof(@Param() params: FundWithdrawalIdDto, @Req() request: object, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.proofAssetOwn(actorUserId(request), params.id)
    return deliver(await this.documents.content(asset, 'HEAD'), response)
  }

  @ApiOperation({
    summary: '查询资金提现列表',
    description: '分页查询资金提现，支持接口声明的筛选、分页与排序条件。',
  })
  @Get()
  @RequirePermissions(FUND_WITHDRAWAL_PERMISSION_REVIEW)
  @ApiContractResponse({ status: 200, type: FundWithdrawalPageDto })
  @contract('fund_withdrawals_list')
  list(@Query() query: FundWithdrawalListQueryDto, @CurrentUserId() actorUserId: string = resolveDataScopeActor()) {
    return this.queries.listReview(query, actorUserId)
  }

  @ApiOperation({
    summary: '查询资金提现详情',
    description: '按请求标识查询资金提现详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id')
  @RequirePermissions(FUND_WITHDRAWAL_PERMISSION_REVIEW)
  @ApiContractResponse({ status: 200, type: FundWithdrawalDto })
  @contract('fund_withdrawals_get', false, [notFound])
  get(@Param() params: FundWithdrawalIdDto, @CurrentUserId() actorUserId: string = resolveDataScopeActor()) {
    return this.queries.getReview(params.id, actorUserId)
  }

  @ApiOperation({
    summary: '查询资金提现付款凭证详情',
    description: '按请求标识查询资金提现付款凭证详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id/payment-proof')
  @RequirePermissions(FUND_WITHDRAWAL_PERMISSION_REVIEW)
  @contract('fund_withdrawals_get_payment_proof', false, [notFound, { status: 404, codes: ['FUND_WITHDRAWAL_PAYMENT_PROOF_UNAVAILABLE'] }, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: '私有付款凭证图片内容。', content: Object.fromEntries(['image/jpeg', 'image/png', 'image/webp'].map(mime => [mime, { schema: { type: 'string', format: 'binary' } }])) })
  async getPaymentProof(@Param() params: FundWithdrawalIdDto, @CurrentUserId() actorUserId: string = resolveDataScopeActor(), @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.proofAssetReview(params.id, actorUserId)
    return deliver(await this.documents.content(asset, 'GET'), response)
  }

  @ApiOperation({
    summary: '读取资金提现付款凭证响应头',
    description: '读取资金提现付款凭证的响应头信息，不返回响应体。',
  })
  @Head(':id/payment-proof')
  @RequirePermissions(FUND_WITHDRAWAL_PERMISSION_REVIEW)
  @contract('fund_withdrawals_head_payment_proof', false, [notFound, { status: 404, codes: ['FUND_WITHDRAWAL_PAYMENT_PROOF_UNAVAILABLE'] }, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: '付款凭证响应头信息，不返回响应体。' })
  async headPaymentProof(@Param() params: FundWithdrawalIdDto, @CurrentUserId() actorUserId: string = resolveDataScopeActor(), @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.proofAssetReview(params.id, actorUserId)
    return deliver(await this.documents.content(asset, 'HEAD'), response)
  }

  @ApiOperation({
    summary: '创建资金提现',
    description: '创建资金提现；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post()
  @HttpCode(201)
  @RequirePermissions(FUND_WITHDRAWAL_PERMISSION_CREATE)
  @ApiHeader({ name: 'Idempotency-Key', required: true, schema: { type: 'string', format: 'uuid', example: '00000000-0000-4000-8000-000000000001' }, description: '幂等请求标识（UUID）；相同重试复用同一值。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiContractResponse({ status: 201, type: FundWithdrawalDto })
  @contract('fund_withdrawals_create', true, [
    { status: 409, codes: ['FUND_WITHDRAWAL_ACCOUNT_UNAVAILABLE', 'FUND_WITHDRAWAL_NUMBER_UNAVAILABLE', 'FUND_WITHDRAWAL_IDEMPOTENCY_CONFLICT'] },
    { status: 422, codes: ['VALIDATION_FAILED', 'FUND_WITHDRAWAL_AMOUNT_INVALID'] },
  ])
  create(@Body() body: CreateFundWithdrawalDto, @Headers('idempotency-key') key: unknown, @Req() request: object) {
    return this.commands.submit(context(request), body, key)
  }

  @ApiOperation({
    summary: '上传资金提现付款凭证',
    description: '上传资金提现付款凭证文件；服务端校验文件类型与大小后返回媒体资产信息。',
  })
  @Post(':id/payment-proofs')
  @RequirePermissions(FUND_WITHDRAWAL_PERMISSION_REVIEW)
  @ApiConsumes('multipart/form-data')
  @ApiBody({ schema: { type: 'object', required: ['mediaType', 'file'], additionalProperties: false, properties: { mediaType: { type: 'string', enum: ['IMAGE'], description: '上传媒体类型。', example: 'IMAGE' }, file: { type: 'string', format: 'binary', description: '上传文件内容。' } } } })
  @ApiContractResponse({ status: 201, type: FundWithdrawalProofUploadDto })
  @contract('fund_withdrawals_upload_payment_proof', true, [notFound, ...proofErrors])
  async uploadPaymentProof(@Param() params: FundWithdrawalIdDto, @Req() request: SalesOrderDocumentMultipartRequest) {
    return this.documents.stage(actorUserId(request), params.id, request)
  }

  @ApiOperation({
    summary: '驳回资金提现',
    description: '驳回资金提现，要求填写原因并推进至对应驳回状态。',
  })
  @Post(':id/rejections')
  @HttpCode(200)
  @RequirePermissions(FUND_WITHDRAWAL_PERMISSION_REVIEW)
  @ApiContractResponse({ status: 200, type: FundWithdrawalDto })
  @contract('fund_withdrawals_reject', true, [notFound, ...transitionErrors, { status: 422, codes: ['VALIDATION_FAILED', 'FUND_WITHDRAWAL_VALIDATION_FAILED'] }])
  reject(@Param() params: FundWithdrawalIdDto, @Body() body: RejectFundWithdrawalDto, @Req() request: object) {
    return this.commands.reject(context(request), params.id, body)
  }

  @ApiOperation({
    summary: '审批资金提现',
    description: '审批资金提现，按当前状态与权限要求推进业务流转。',
  })
  @Post(':id/approvals')
  @HttpCode(200)
  @RequirePermissions(FUND_WITHDRAWAL_PERMISSION_REVIEW)
  @ApiContractResponse({ status: 200, type: FundWithdrawalDto })
  @contract('fund_withdrawals_approve', true, [notFound, ...approveErrors])
  approve(@Param() params: FundWithdrawalIdDto, @Body() body: ApproveFundWithdrawalDto, @Req() request: object) {
    return this.commands.approve(context(request), params.id, body)
  }
}
