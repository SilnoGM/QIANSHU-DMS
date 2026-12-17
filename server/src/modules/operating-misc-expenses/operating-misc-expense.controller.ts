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
  @Get('options')
  @RequirePermissions(OPERATING_MISC_EXPENSE_PERMISSION_CREATE)
  @ApiContractResponse({ status: 200, type: OperatingMiscExpenseOptionsDto })
  @contract('operating_misc_expenses_options')
  options() {
    return this.queries.options()
  }

  @Get()
  @RequirePermissions(OPERATING_MISC_EXPENSE_PERMISSION_READ)
  @ApiContractResponse({ status: 200, type: OperatingMiscExpensePageDto })
  @contract('operating_misc_expenses_list')
  list(@Query() query: OperatingMiscExpenseListQueryDto) {
    return this.queries.list(query)
  }

  @Get(':id')
  @RequirePermissions(OPERATING_MISC_EXPENSE_PERMISSION_READ)
  @ApiContractResponse({ status: 200, type: OperatingMiscExpenseDto })
  @contract('operating_misc_expenses_get', false, [notFound])
  get(@Param() params: OperatingMiscExpenseIdDto) {
    return this.queries.get(params.id)
  }

  @Get(':id/payment-proof-content')
  @RequirePermissions(OPERATING_MISC_EXPENSE_PERMISSION_READ)
  @contract('operating_misc_expenses_get_payment_proof', false, [proofNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: 'Private payment proof bytes.', content: IMAGE_CONTENT })
  async getProof(@Param() params: OperatingMiscExpenseIdDto, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.proofAsset(params.id)
    return deliver(await this.documents.content(asset, 'GET'), response)
  }

  @Head(':id/payment-proof-content')
  @RequirePermissions(OPERATING_MISC_EXPENSE_PERMISSION_READ)
  @contract('operating_misc_expenses_head_payment_proof', false, [proofNotFound, { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }])
  @ApiContractResponse({ status: 200, description: 'Private payment proof headers.' })
  async headProof(@Param() params: OperatingMiscExpenseIdDto, @Res({ passthrough: true }) response: ContentResponse) {
    const asset = await this.queries.proofAsset(params.id)
    return deliver(await this.documents.content(asset, 'HEAD'), response)
  }

  @Post('payment-proof-uploads')
  @HttpCode(201)
  @RequirePermissions(OPERATING_MISC_EXPENSE_PERMISSION_CREATE)
  @ApiConsumes('multipart/form-data')
  @ApiBody({ schema: { type: 'object', required: ['mediaType', 'file'], additionalProperties: false, properties: { mediaType: { type: 'string', enum: ['IMAGE'] }, file: { type: 'string', format: 'binary' } } } })
  @ApiContractResponse({ status: 201, type: OperatingMiscExpenseMediaUploadDto })
  @contract('operating_misc_expenses_upload_payment_proof', true, proofErrors)
  uploadPaymentProof(@Req() request: SalesOrderDocumentMultipartRequest) {
    return this.documents.stageProof(actorUserId(request), request)
  }

  @Post()
  @HttpCode(201)
  @RequirePermissions(OPERATING_MISC_EXPENSE_PERMISSION_CREATE)
  @ApiHeader({ name: 'Idempotency-Key', required: true, schema: { type: 'string', format: 'uuid' } })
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
