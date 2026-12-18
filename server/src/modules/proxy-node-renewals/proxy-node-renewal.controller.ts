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
  PROXY_NODE_RENEWAL_PERMISSION_CREATE,
  PROXY_NODE_RENEWAL_PERMISSION_PAY,
  PROXY_NODE_RENEWAL_PERMISSION_READ,
  PROXY_NODE_RENEWAL_PERMISSION_READ_SELF,
} from './proxy-node-renewal.contract'
import {
  CreateProxyNodeRenewalDto,
  EligibleProxyNodeDto,
  PayProxyNodeRenewalDto,
  ProxyNodeRenewalDto,
  ProxyNodeRenewalIdDto,
  ProxyNodeRenewalListQueryDto,
  ProxyNodeRenewalMediaUploadDto,
  ProxyNodeRenewalPageDto,
  ProxyNodeRenewalVersionDto,
  RejectProxyNodeRenewalDto,
  SupplementProxyNodeRenewalPaymentCodeDto,
  VoidProxyNodeRenewalDto,
} from './proxy-node-renewal.dto'
import {
  ProxyNodeRenewalDocumentService,
  type ProxyNodeRenewalMediaContent,
} from './proxy-node-renewal-document.service'
import { ProxyNodeRenewalQueryService } from './proxy-node-renewal-query.service'
import { ProxyNodeRenewalService, type ProxyNodeRenewalCommandContext } from './proxy-node-renewal.service'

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

const notFound: ApiContractErrorOptions = { status: 404, codes: ['PROXY_NODE_RENEWAL_NOT_FOUND'] }
const mediaNotFound: ApiContractErrorOptions = {
  status: 404,
  codes: ['PROXY_NODE_RENEWAL_QR_UNAVAILABLE', 'PROXY_NODE_RENEWAL_PROOF_UNAVAILABLE'],
}
const transitionErrors: ApiContractErrorOptions[] = [
  { status: 409, codes: ['PROXY_NODE_RENEWAL_STATE_CHANGED', 'PROXY_NODE_RENEWAL_STATUS_NOT_ALLOWED'] },
]
const proofErrors: ApiContractErrorOptions[] = [
  { status: 409, codes: ['PROXY_NODE_RENEWAL_STATE_CHANGED', 'PROXY_NODE_RENEWAL_STATUS_NOT_ALLOWED', 'PROXY_NODE_RENEWAL_PROOF_UNAVAILABLE'] },
  { status: 422, codes: ['VALIDATION_FAILED', 'PROXY_NODE_RENEWAL_PROOF_INVALID', 'PROXY_NODE_RENEWAL_PROOF_TOO_LARGE'] },
  { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
]

function context(request: object): ProxyNodeRenewalCommandContext {
  return { actorUserId: getRequestAuthContext(request).userId, requestId: getRequestId(request) }
}

function actorUserId(request: object): string {
  return getRequestAuthContext(request).userId
}

interface ContentResponse { status(value: number): unknown, setHeader(name: string, value: string): unknown }

function deliver(result: ProxyNodeRenewalMediaContent, response: ContentResponse) {
  response.status(200)
  for (const [name, value] of Object.entries(result.headers)) response.setHeader(name, value)
  return result.stream ? new StreamableFile(result.stream) : undefined
}

const IMAGE_CONTENT = Object.fromEntries(
  ['image/jpeg', 'image/png', 'image/webp'].map(mime => [mime, { schema: { type: 'string', format: 'binary' } }]),
)

@ApiTags('proxy-node-renewals')
@Controller('proxy-node-renewals')
export class ProxyNodeRenewalController {
  constructor(
    private readonly commands: ProxyNodeRenewalService,
    private readonly queries: ProxyNodeRenewalQueryService,
    private readonly documents: ProxyNodeRenewalDocumentService,
  ) {}

  // 运营侧：固定只看本人。子路由必须声明在 `:id` 之前。
  @ApiOperation({
    summary: '查询我的代理节点续费列表',
    description: '分页查询我的代理节点续费，支持接口声明的筛选、分页与排序条件。',
  })
  @Get('me')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ_SELF)
  @ApiContractResponse({ status: 200, type: ProxyNodeRenewalPageDto })
  @contract('proxy_node_renewals_list_self')
  listOwn(@Query() query: ProxyNodeRenewalListQueryDto, @Req() request: object) {
    return this.queries.listOwn(actorUserId(request), query)
  }

  @ApiOperation({
    summary: '查询我的代理节点续费详情',
    description: '按请求标识查询我的代理节点续费详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get('me/:id')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ_SELF)
  @ApiContractResponse({ status: 200, type: ProxyNodeRenewalDto })
  @contract('proxy_node_renewals_get_self', false, [notFound])
  getOwn(@Param() params: ProxyNodeRenewalIdDto, @Req() request: object) {
    return this.queries.getOwn(actorUserId(request), params.id)
  }

  @ApiOperation({
    summary: '查询我的代理节点续费收款码详情',
    description: '按请求标识查询我的代理节点续费收款码详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get('me/:id/qr-content')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ_SELF)
  @contract('proxy_node_renewals_get_qr_self', false, [notFound, mediaNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: '私有收款码图片内容。', content: IMAGE_CONTENT })
  async getOwnQr(@Param() params: ProxyNodeRenewalIdDto, @Req() request: object, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.qrAssetOwn(actorUserId(request), params.id)
    return deliver(await this.documents.content(asset, 'GET', 'PROXY_NODE_RENEWAL_QR_UNAVAILABLE'), response)
  }

  @ApiOperation({
    summary: '读取我的代理节点续费收款码响应头',
    description: '读取我的代理节点续费收款码的响应头信息，不返回响应体。',
  })
  @Head('me/:id/qr-content')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ_SELF)
  @contract('proxy_node_renewals_head_qr_self', false, [notFound, mediaNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: '收款码响应头信息，不返回响应体。' })
  async headOwnQr(@Param() params: ProxyNodeRenewalIdDto, @Req() request: object, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.qrAssetOwn(actorUserId(request), params.id)
    return deliver(await this.documents.content(asset, 'HEAD', 'PROXY_NODE_RENEWAL_QR_UNAVAILABLE'), response)
  }

  @ApiOperation({
    summary: '查询我的代理节点续费付款凭证详情',
    description: '按请求标识查询我的代理节点续费付款凭证详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get('me/:id/payment-proof-content')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ_SELF)
  @contract('proxy_node_renewals_get_payment_proof_self', false, [notFound, mediaNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: '私有付款凭证图片内容。', content: IMAGE_CONTENT })
  async getOwnProof(@Param() params: ProxyNodeRenewalIdDto, @Req() request: object, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.proofAssetOwn(actorUserId(request), params.id)
    return deliver(await this.documents.content(asset, 'GET', 'PROXY_NODE_RENEWAL_PROOF_UNAVAILABLE'), response)
  }

  @ApiOperation({
    summary: '读取我的代理节点续费付款凭证响应头',
    description: '读取我的代理节点续费付款凭证的响应头信息，不返回响应体。',
  })
  @Head('me/:id/payment-proof-content')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ_SELF)
  @contract('proxy_node_renewals_head_payment_proof_self', false, [notFound, mediaNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: '付款凭证响应头信息，不返回响应体。' })
  async headOwnProof(@Param() params: ProxyNodeRenewalIdDto, @Req() request: object, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.proofAssetOwn(actorUserId(request), params.id)
    return deliver(await this.documents.content(asset, 'HEAD', 'PROXY_NODE_RENEWAL_PROOF_UNAVAILABLE'), response)
  }

  /** 可提交续费的本人节点摘要：只含续费所需字段，不含密码或专用链接。 */
  @ApiOperation({
    summary: '查询代理节点续费可选节点列表',
    description: '分页查询代理节点续费可选节点，支持接口声明的筛选、分页与排序条件。',
  })
  @Get('eligible-nodes')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_CREATE)
  @ApiContractResponse({ status: 200, type: [EligibleProxyNodeDto] })
  @contract('proxy_node_renewals_list_eligible_nodes')
  eligibleNodes(@Req() request: object) {
    return this.queries.eligibleNodes(actorUserId(request))
  }

  @ApiOperation({
    summary: '创建代理节点续费',
    description: '创建代理节点续费；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post()
  @HttpCode(201)
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_CREATE)
  @ApiHeader({ name: 'Idempotency-Key', required: true, schema: { type: 'string', format: 'uuid', example: '00000000-0000-4000-8000-000000000001' }, description: '幂等请求标识（UUID）；相同重试复用同一值。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiContractResponse({ status: 201, type: ProxyNodeRenewalDto })
  @contract('proxy_node_renewals_create', true, [
    {
      status: 409,
      codes: [
        'PROXY_NODE_RENEWAL_ACCOUNT_UNAVAILABLE',
        'PROXY_NODE_RENEWAL_NODE_UNAVAILABLE',
        'PROXY_NODE_RENEWAL_ALREADY_ACTIVE',
        'PROXY_NODE_RENEWAL_NUMBER_UNAVAILABLE',
        'PROXY_NODE_RENEWAL_IDEMPOTENCY_CONFLICT',
      ],
    },
    { status: 422, codes: ['VALIDATION_FAILED', 'PROXY_NODE_RENEWAL_VALIDATION_FAILED'] },
  ])
  create(@Body() body: CreateProxyNodeRenewalDto, @Headers('idempotency-key') key: unknown, @Req() request: object) {
    return this.commands.submit(context(request), body, key)
  }

  /** 管理员补收款码的图片暂存：复用付款权限，与补码提交同一媒体用途。 */
  @ApiOperation({
    summary: '上传代理节点续费收款码',
    description: '上传代理节点续费收款码文件；服务端校验文件类型与大小后返回媒体资产信息。',
  })
  @Post('payment-code-uploads')
  @HttpCode(201)
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_PAY)
  @ApiConsumes('multipart/form-data')
  @ApiBody({ schema: { type: 'object', required: ['mediaType', 'file'], additionalProperties: false, properties: { mediaType: { type: 'string', enum: ['IMAGE'], description: '上传媒体类型。', example: 'IMAGE' }, file: { type: 'string', format: 'binary', description: '上传文件内容。' } } } })
  @ApiContractResponse({ status: 201, type: ProxyNodeRenewalMediaUploadDto })
  @contract('proxy_node_renewals_upload_payment_code', true, [
    { status: 422, codes: ['VALIDATION_FAILED', 'PROXY_NODE_RENEWAL_QR_INVALID', 'PROXY_NODE_RENEWAL_QR_TOO_LARGE'] },
    { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
  ])
  uploadPaymentCode(@Req() request: SalesOrderDocumentMultipartRequest) {
    return this.documents.stageQr(actorUserId(request), request)
  }

  @ApiOperation({
    summary: '撤回代理节点续费',
    description: '撤回代理节点续费，仅允许在业务规则允许的阶段执行。',
  })
  @Post(':id/withdrawals')
  @HttpCode(200)
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_CREATE)
  @ApiContractResponse({ status: 200, type: ProxyNodeRenewalDto })
  @contract('proxy_node_renewals_withdraw', true, [notFound, ...transitionErrors])
  withdraw(@Param() params: ProxyNodeRenewalIdDto, @Body() body: ProxyNodeRenewalVersionDto, @Req() request: object) {
    return this.commands.withdraw(context(request), params.id, body.expectedVersion)
  }

  @ApiOperation({
    summary: '补充静态节点续费收款码',
    description: '管理员上传并保存续费收款码，使申请转入待付款。',
  })
  @Post(':id/payment-code')
  @HttpCode(200)
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_PAY)
  @ApiContractResponse({ status: 200, type: ProxyNodeRenewalDto })
  @contract('proxy_node_renewals_supplement_payment_code', true, [
    notFound,
    {
      status: 409,
      codes: [
        'PROXY_NODE_RENEWAL_STATE_CHANGED',
        'PROXY_NODE_RENEWAL_STATUS_NOT_ALLOWED',
        'PROXY_NODE_RENEWAL_QR_INVALID',
        'PROXY_NODE_RENEWAL_QR_UNAVAILABLE',
      ],
    },
    { status: 422, codes: ['VALIDATION_FAILED', 'PROXY_NODE_RENEWAL_QR_INVALID'] },
    { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
  ])
  supplementPaymentCode(
    @Param() params: ProxyNodeRenewalIdDto,
    @Body() body: SupplementProxyNodeRenewalPaymentCodeDto,
    @Req() request: object,
  ) {
    return this.commands.supplementPaymentCode(context(request), params.id, body)
  }

  // 财务侧：全量列表与详情；本人权限码不能读取这里，反之亦然。
  @ApiOperation({
    summary: '查询代理节点续费列表',
    description: '分页查询代理节点续费，支持接口声明的筛选、分页与排序条件。',
  })
  @Get()
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ)
  @ApiContractResponse({ status: 200, type: ProxyNodeRenewalPageDto })
  @contract('proxy_node_renewals_list')
  list(@Query() query: ProxyNodeRenewalListQueryDto) {
    return this.queries.list(query)
  }

  @ApiOperation({
    summary: '查询代理节点续费详情',
    description: '按请求标识查询代理节点续费详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ)
  @ApiContractResponse({ status: 200, type: ProxyNodeRenewalDto })
  @contract('proxy_node_renewals_get', false, [notFound])
  get(@Param() params: ProxyNodeRenewalIdDto) {
    return this.queries.getAll(params.id)
  }

  @ApiOperation({
    summary: '查询代理节点续费收款码详情',
    description: '按请求标识查询代理节点续费收款码详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id/qr-content')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ)
  @contract('proxy_node_renewals_get_qr', false, [notFound, mediaNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: '私有收款码图片内容。', content: IMAGE_CONTENT })
  async getQr(@Param() params: ProxyNodeRenewalIdDto, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.qrAsset(params.id)
    return deliver(await this.documents.content(asset, 'GET', 'PROXY_NODE_RENEWAL_QR_UNAVAILABLE'), response)
  }

  @ApiOperation({
    summary: '读取代理节点续费收款码响应头',
    description: '读取代理节点续费收款码的响应头信息，不返回响应体。',
  })
  @Head(':id/qr-content')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ)
  @contract('proxy_node_renewals_head_qr', false, [notFound, mediaNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: '收款码响应头信息，不返回响应体。' })
  async headQr(@Param() params: ProxyNodeRenewalIdDto, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.qrAsset(params.id)
    return deliver(await this.documents.content(asset, 'HEAD', 'PROXY_NODE_RENEWAL_QR_UNAVAILABLE'), response)
  }

  @ApiOperation({
    summary: '查询代理节点续费付款凭证详情',
    description: '按请求标识查询代理节点续费付款凭证详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id/payment-proof-content')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ)
  @contract('proxy_node_renewals_get_payment_proof', false, [notFound, mediaNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: '私有付款凭证图片内容。', content: IMAGE_CONTENT })
  async getProof(@Param() params: ProxyNodeRenewalIdDto, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.proofAsset(params.id)
    return deliver(await this.documents.content(asset, 'GET', 'PROXY_NODE_RENEWAL_PROOF_UNAVAILABLE'), response)
  }

  @ApiOperation({
    summary: '读取代理节点续费付款凭证响应头',
    description: '读取代理节点续费付款凭证的响应头信息，不返回响应体。',
  })
  @Head(':id/payment-proof-content')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ)
  @contract('proxy_node_renewals_head_payment_proof', false, [notFound, mediaNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: '付款凭证响应头信息，不返回响应体。' })
  async headProof(@Param() params: ProxyNodeRenewalIdDto, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.proofAsset(params.id)
    return deliver(await this.documents.content(asset, 'HEAD', 'PROXY_NODE_RENEWAL_PROOF_UNAVAILABLE'), response)
  }

  @ApiOperation({
    summary: '上传代理节点续费付款凭证',
    description: '上传代理节点续费付款凭证文件；服务端校验文件类型与大小后返回媒体资产信息。',
  })
  @Post(':id/payment-proofs')
  @HttpCode(201)
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_PAY)
  @ApiConsumes('multipart/form-data')
  @ApiBody({ schema: { type: 'object', required: ['mediaType', 'file'], additionalProperties: false, properties: { mediaType: { type: 'string', enum: ['IMAGE'], description: '上传媒体类型。', example: 'IMAGE' }, file: { type: 'string', format: 'binary', description: '上传文件内容。' } } } })
  @ApiContractResponse({ status: 201, type: ProxyNodeRenewalMediaUploadDto })
  @contract('proxy_node_renewals_upload_payment_proof', true, [notFound, ...proofErrors])
  uploadProof(@Param() params: ProxyNodeRenewalIdDto, @Req() request: SalesOrderDocumentMultipartRequest) {
    return this.documents.stageProof(actorUserId(request), params.id, request)
  }

  @ApiOperation({
    summary: '确认静态节点续费付款',
    description: '回填续费花费与付款凭证并生成资金分摊。',
  })
  @Post(':id/payments')
  @HttpCode(200)
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_PAY)
  @ApiContractResponse({ status: 200, type: ProxyNodeRenewalDto })
  @contract('proxy_node_renewals_pay', true, [
    notFound,
    ...transitionErrors,
    { status: 409, codes: ['PROXY_NODE_RENEWAL_ACCOUNT_UNAVAILABLE', 'PROXY_NODE_RENEWAL_POSTING_UNAVAILABLE', 'PROXY_NODE_RENEWAL_PROOF_UNAVAILABLE'] },
    { status: 422, codes: ['VALIDATION_FAILED', 'PROXY_NODE_RENEWAL_VALIDATION_FAILED'] },
    { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
  ])
  pay(@Param() params: ProxyNodeRenewalIdDto, @Body() body: PayProxyNodeRenewalDto, @Req() request: object) {
    return this.commands.pay(context(request), params.id, body)
  }

  @ApiOperation({
    summary: '驳回代理节点续费',
    description: '驳回代理节点续费，要求填写原因并推进至对应驳回状态。',
  })
  @Post(':id/rejections')
  @HttpCode(200)
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_PAY)
  @ApiContractResponse({ status: 200, type: ProxyNodeRenewalDto })
  @contract('proxy_node_renewals_reject', true, [notFound, ...transitionErrors, { status: 422, codes: ['VALIDATION_FAILED', 'PROXY_NODE_RENEWAL_VALIDATION_FAILED'] }])
  reject(@Param() params: ProxyNodeRenewalIdDto, @Body() body: RejectProxyNodeRenewalDto, @Req() request: object) {
    return this.commands.reject(context(request), params.id, body)
  }

  @ApiOperation({
    summary: '作废代理节点续费',
    description: '作废代理节点续费，按业务规则校验并保留操作留痕。',
  })
  @Post(':id/voids')
  @HttpCode(200)
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_PAY)
  @ApiContractResponse({ status: 200, type: ProxyNodeRenewalDto })
  @contract('proxy_node_renewals_void', true, [
    notFound,
    ...transitionErrors,
    { status: 409, codes: ['PROXY_NODE_RENEWAL_POSTING_UNAVAILABLE'] },
    { status: 422, codes: ['VALIDATION_FAILED', 'PROXY_NODE_RENEWAL_VALIDATION_FAILED'] },
  ])
  void(@Param() params: ProxyNodeRenewalIdDto, @Body() body: VoidProxyNodeRenewalDto, @Req() request: object) {
    return this.commands.void(context(request), params.id, body)
  }
}
