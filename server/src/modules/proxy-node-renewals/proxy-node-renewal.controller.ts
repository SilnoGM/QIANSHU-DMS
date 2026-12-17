import { Body, Controller, Get, Head, Headers, HttpCode, Param, Post, Query, Req, Res, StreamableFile } from '@nestjs/common'
import { ApiBody, ApiConsumes, ApiHeader, ApiTags } from '@nestjs/swagger'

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
  @Get('me')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ_SELF)
  @ApiContractResponse({ status: 200, type: ProxyNodeRenewalPageDto })
  @contract('proxy_node_renewals_list_self')
  listOwn(@Query() query: ProxyNodeRenewalListQueryDto, @Req() request: object) {
    return this.queries.listOwn(actorUserId(request), query)
  }

  @Get('me/:id')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ_SELF)
  @ApiContractResponse({ status: 200, type: ProxyNodeRenewalDto })
  @contract('proxy_node_renewals_get_self', false, [notFound])
  getOwn(@Param() params: ProxyNodeRenewalIdDto, @Req() request: object) {
    return this.queries.getOwn(actorUserId(request), params.id)
  }

  @Get('me/:id/qr-content')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ_SELF)
  @contract('proxy_node_renewals_get_qr_self', false, [notFound, mediaNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: 'Private payment QR bytes.', content: IMAGE_CONTENT })
  async getOwnQr(@Param() params: ProxyNodeRenewalIdDto, @Req() request: object, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.qrAssetOwn(actorUserId(request), params.id)
    return deliver(await this.documents.content(asset, 'GET', 'PROXY_NODE_RENEWAL_QR_UNAVAILABLE'), response)
  }

  @Head('me/:id/qr-content')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ_SELF)
  @contract('proxy_node_renewals_head_qr_self', false, [notFound, mediaNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: 'Private payment QR headers.' })
  async headOwnQr(@Param() params: ProxyNodeRenewalIdDto, @Req() request: object, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.qrAssetOwn(actorUserId(request), params.id)
    return deliver(await this.documents.content(asset, 'HEAD', 'PROXY_NODE_RENEWAL_QR_UNAVAILABLE'), response)
  }

  @Get('me/:id/payment-proof-content')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ_SELF)
  @contract('proxy_node_renewals_get_payment_proof_self', false, [notFound, mediaNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: 'Private payment proof bytes.', content: IMAGE_CONTENT })
  async getOwnProof(@Param() params: ProxyNodeRenewalIdDto, @Req() request: object, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.proofAssetOwn(actorUserId(request), params.id)
    return deliver(await this.documents.content(asset, 'GET', 'PROXY_NODE_RENEWAL_PROOF_UNAVAILABLE'), response)
  }

  @Head('me/:id/payment-proof-content')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ_SELF)
  @contract('proxy_node_renewals_head_payment_proof_self', false, [notFound, mediaNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: 'Private payment proof headers.' })
  async headOwnProof(@Param() params: ProxyNodeRenewalIdDto, @Req() request: object, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.proofAssetOwn(actorUserId(request), params.id)
    return deliver(await this.documents.content(asset, 'HEAD', 'PROXY_NODE_RENEWAL_PROOF_UNAVAILABLE'), response)
  }

  /** 可提交续费的本人节点摘要：只含续费所需字段，不含密码或专用链接。 */
  @Get('eligible-nodes')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_CREATE)
  @ApiContractResponse({ status: 200, type: [EligibleProxyNodeDto] })
  @contract('proxy_node_renewals_list_eligible_nodes')
  eligibleNodes(@Req() request: object) {
    return this.queries.eligibleNodes(actorUserId(request))
  }

  @Post()
  @HttpCode(201)
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_CREATE)
  @ApiHeader({ name: 'Idempotency-Key', required: true, schema: { type: 'string', format: 'uuid' } })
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
  @Post('payment-code-uploads')
  @HttpCode(201)
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_PAY)
  @ApiConsumes('multipart/form-data')
  @ApiBody({ schema: { type: 'object', required: ['mediaType', 'file'], additionalProperties: false, properties: { mediaType: { type: 'string', enum: ['IMAGE'] }, file: { type: 'string', format: 'binary' } } } })
  @ApiContractResponse({ status: 201, type: ProxyNodeRenewalMediaUploadDto })
  @contract('proxy_node_renewals_upload_payment_code', true, [
    { status: 422, codes: ['VALIDATION_FAILED', 'PROXY_NODE_RENEWAL_QR_INVALID', 'PROXY_NODE_RENEWAL_QR_TOO_LARGE'] },
    { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
  ])
  uploadPaymentCode(@Req() request: SalesOrderDocumentMultipartRequest) {
    return this.documents.stageQr(actorUserId(request), request)
  }

  @Post(':id/withdrawals')
  @HttpCode(200)
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_CREATE)
  @ApiContractResponse({ status: 200, type: ProxyNodeRenewalDto })
  @contract('proxy_node_renewals_withdraw', true, [notFound, ...transitionErrors])
  withdraw(@Param() params: ProxyNodeRenewalIdDto, @Body() body: ProxyNodeRenewalVersionDto, @Req() request: object) {
    return this.commands.withdraw(context(request), params.id, body.expectedVersion)
  }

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
  @Get()
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ)
  @ApiContractResponse({ status: 200, type: ProxyNodeRenewalPageDto })
  @contract('proxy_node_renewals_list')
  list(@Query() query: ProxyNodeRenewalListQueryDto) {
    return this.queries.list(query)
  }

  @Get(':id')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ)
  @ApiContractResponse({ status: 200, type: ProxyNodeRenewalDto })
  @contract('proxy_node_renewals_get', false, [notFound])
  get(@Param() params: ProxyNodeRenewalIdDto) {
    return this.queries.getAll(params.id)
  }

  @Get(':id/qr-content')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ)
  @contract('proxy_node_renewals_get_qr', false, [notFound, mediaNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: 'Private payment QR bytes.', content: IMAGE_CONTENT })
  async getQr(@Param() params: ProxyNodeRenewalIdDto, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.qrAsset(params.id)
    return deliver(await this.documents.content(asset, 'GET', 'PROXY_NODE_RENEWAL_QR_UNAVAILABLE'), response)
  }

  @Head(':id/qr-content')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ)
  @contract('proxy_node_renewals_head_qr', false, [notFound, mediaNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: 'Private payment QR headers.' })
  async headQr(@Param() params: ProxyNodeRenewalIdDto, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.qrAsset(params.id)
    return deliver(await this.documents.content(asset, 'HEAD', 'PROXY_NODE_RENEWAL_QR_UNAVAILABLE'), response)
  }

  @Get(':id/payment-proof-content')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ)
  @contract('proxy_node_renewals_get_payment_proof', false, [notFound, mediaNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: 'Private payment proof bytes.', content: IMAGE_CONTENT })
  async getProof(@Param() params: ProxyNodeRenewalIdDto, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.proofAsset(params.id)
    return deliver(await this.documents.content(asset, 'GET', 'PROXY_NODE_RENEWAL_PROOF_UNAVAILABLE'), response)
  }

  @Head(':id/payment-proof-content')
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_READ)
  @contract('proxy_node_renewals_head_payment_proof', false, [notFound, mediaNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: 'Private payment proof headers.' })
  async headProof(@Param() params: ProxyNodeRenewalIdDto, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.proofAsset(params.id)
    return deliver(await this.documents.content(asset, 'HEAD', 'PROXY_NODE_RENEWAL_PROOF_UNAVAILABLE'), response)
  }

  @Post(':id/payment-proofs')
  @HttpCode(201)
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_PAY)
  @ApiConsumes('multipart/form-data')
  @ApiBody({ schema: { type: 'object', required: ['mediaType', 'file'], additionalProperties: false, properties: { mediaType: { type: 'string', enum: ['IMAGE'] }, file: { type: 'string', format: 'binary' } } } })
  @ApiContractResponse({ status: 201, type: ProxyNodeRenewalMediaUploadDto })
  @contract('proxy_node_renewals_upload_payment_proof', true, [notFound, ...proofErrors])
  uploadProof(@Param() params: ProxyNodeRenewalIdDto, @Req() request: SalesOrderDocumentMultipartRequest) {
    return this.documents.stageProof(actorUserId(request), params.id, request)
  }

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

  @Post(':id/rejections')
  @HttpCode(200)
  @RequirePermissions(PROXY_NODE_RENEWAL_PERMISSION_PAY)
  @ApiContractResponse({ status: 200, type: ProxyNodeRenewalDto })
  @contract('proxy_node_renewals_reject', true, [notFound, ...transitionErrors, { status: 422, codes: ['VALIDATION_FAILED', 'PROXY_NODE_RENEWAL_VALIDATION_FAILED'] }])
  reject(@Param() params: ProxyNodeRenewalIdDto, @Body() body: RejectProxyNodeRenewalDto, @Req() request: object) {
    return this.commands.reject(context(request), params.id, body)
  }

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
