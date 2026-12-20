import {
  Body,
  Controller,
  Delete,
  Get,
  Head,
  Headers,
  HttpCode,
  HttpStatus,
  Param,
  Patch,
  Post,
  Query,
  Req,
  Res,
  StreamableFile,
} from '@nestjs/common'
import { ApiBody, ApiConsumes, ApiHeader, ApiTags } from '@nestjs/swagger'

import { ImmutableMediaContentCache } from '../../infrastructure/http/private-no-store.interceptor'
import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { CurrentUserId, resolveDataScopeActor } from '../auth/decorators/current-user-id.decorator'
import { RequireAnyPermissions, RequirePermissions } from '../auth/decorators/auth.decorators'
import { ApiProductMediaContentContract } from '../products/media/product-media-content.contract'
import { PurchaseOrderShippingMarkResolutionDto, PurchaseOrderShippingMarkResolutionQueryDto } from '../purchase-shipping-marks/purchase-shipping-mark-resolution.dto'
import { PurchaseShippingMarkResolverService } from '../purchase-shipping-marks/purchase-shipping-mark-resolver.service'
import {
  applyProductMediaContentResponse,
  type ProductMediaContentHttpResponse,
} from '../products/media/product-media-content.http'
import type {
  PurchaseOrderDocumentMultipartRequest,
} from './documents/purchase-order-document-multipart.parser'
import {
  PurchaseOrderDocumentService,
  type PurchaseOrderDocumentContentResponse,
  type PurchaseOrderTemporaryDocument,
} from './documents/purchase-order-document.service'
import { CreatePurchaseOrderRequestDto } from './dto/purchase-order-create.dto'
import {
  PurchaseOrderDocumentAttachRequestDto,
  PurchaseOrderDocumentUploadRequestDto,
  PurchaseOrderTemporaryDocumentDto,
} from './dto/purchase-order-document.dto'
import {
  PurchaseOrderAmountRevisionRequestDto,
  PurchaseOrderFulfillmentStatusRequestDto,
  PurchaseOrderPaymentRequestDto,
  PurchaseOrderPaymentVoidRequestDto,
  PurchaseOrderRejectRequestDto,
  PurchaseOrderReviewRequestDto,
  PurchaseOrderPrepareReviewShippingMarksRequestDto,
  PurchaseOrderStatusRequestDto,
} from './dto/purchase-order-mutation.dto'
import {
  PurchaseOrderDocumentIdParamDto,
  PurchaseOrderIdParamDto,
  PurchaseOrderLineProductImageParamDto,
  PurchaseOrderListQueryDto,
  PurchaseOrderPaymentIdParamDto,
  PurchaseOrderProductImageParamDto,
  PurchaseOrderProductOptionsQueryDto,
  PurchaseOrderSourceSalesOrderIdParamDto,
  PurchaseOrderSourceSalesOrderLinesQueryDto,
  PurchaseOrderSourceSalesOrderLineImageParamDto,
  PurchaseOrderSourceSalesOrdersQueryDto,
  PurchaseOrderStatusCountsQueryDto,
} from './dto/purchase-order-query.dto'
import {
  PurchaseOrderDetailDto,
  PurchaseOrderPageDto,
  PurchaseOrderProductOptionsDto,
  PurchaseOrderSourceSalesOrderLinesDto,
  PurchaseOrderSourceSalesOrdersDto,
  PurchaseOrderStatusCountsDto,
} from './dto/purchase-order-response.dto'
import { PurchaseOrderCommandService } from './purchase-order-command.service'
import { parsePurchaseOrderIdempotencyKey } from './purchase-order-command.normalizer'
import { PurchaseOrderMutationService } from './purchase-order-mutation.service'
import { PurchaseOrderProductImageService } from './products/purchase-order-product-image.service'
import {
  PurchaseOrderQueryService,
  type PurchaseOrderDetail,
  type PurchaseOrderPage,
  type PurchaseOrderStatusCounts,
} from './purchase-order-query.service'
import { PurchaseOrderSourceQueryService } from './purchase-order-source-query.service'

const COMMON_FORBIDDEN_ERRORS = [
  'FORBIDDEN',
  'PASSWORD_CHANGE_REQUIRED',
] as const
const COMMON_MUTATION_FORBIDDEN_ERRORS = [
  'CSRF_REJECTED',
  ...COMMON_FORBIDDEN_ERRORS,
] as const

function mutationContext(request: object) {
  return {
    actorUserId: getRequestAuthContext(request).userId,
    requestId: getRequestId(request),
  }
}

interface PurchaseOrderDocumentHttpResponse {
  setHeader(name: string, value: string): unknown
  status(statusCode: number): unknown
}

function applyDocumentContentResponse(
  response: PurchaseOrderDocumentHttpResponse,
  result: PurchaseOrderDocumentContentResponse,
): void {
  response.status(result.status)
  for (const [name, value] of Object.entries(result.headers)) {
    response.setHeader(name, value)
  }
}

@ApiTags('purchase-orders')
@Controller('purchase-orders')
export class PurchaseOrdersController {
  constructor(
    private readonly queries: PurchaseOrderQueryService,
    private readonly sourceQueries: PurchaseOrderSourceQueryService,
    private readonly commands: PurchaseOrderCommandService,
    private readonly mutations: PurchaseOrderMutationService,
    private readonly documents: PurchaseOrderDocumentService,
    private readonly productImages: PurchaseOrderProductImageService,
    private readonly shippingMarks: PurchaseShippingMarkResolverService,
  ) {}

  @Get()
  @RequirePermissions('purchase-orders:read')
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseOrderPageDto })
  @ApiApplicationContract({
    summary: '查询采购订单列表',
    description: '分页查询采购订单，支持接口声明的筛选、分页与排序条件。',
    operationId: 'purchase_orders_list',
    session: 'required', authorization: true, badRequest: true,
    validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_FORBIDDEN_ERRORS] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
    ],
  })
  list(
    @Query() query: PurchaseOrderListQueryDto,
    @CurrentUserId() actorUserId: string = resolveDataScopeActor(),
  ): Promise<PurchaseOrderPage> {
    return this.queries.list(query, actorUserId)
  }

  @Get('status-counts')
  @RequirePermissions('purchase-orders:read')
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseOrderStatusCountsDto })
  @ApiApplicationContract({
    summary: '查询采购订单状态统计',
    description: '按状态统计采购订单数量，返回各状态计数。',
    operationId: 'purchase_orders_status_counts',
    session: 'required',
    authorization: true,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_FORBIDDEN_ERRORS] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
    ],
  })
  statusCounts(
    @Query() query: PurchaseOrderStatusCountsQueryDto,
    @CurrentUserId() actorUserId: string = resolveDataScopeActor(),
  ): Promise<PurchaseOrderStatusCounts> {
    return this.queries.statusCounts(query, actorUserId)
  }

  @Get('shipping-mark-resolution')
  @RequirePermissions('purchase-orders:create')
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseOrderShippingMarkResolutionDto })
  @ApiApplicationContract({
    summary: '查询采购订单唛头决议',
    description: '解析采购订单货件的最终唛头并返回来源说明。',
    operationId: 'purchase_orders_shipping_mark_resolution',
    session: 'required', authorization: true, badRequest: true,
    validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_FORBIDDEN_ERRORS] },
      { status: 409, codes: ['PURCHASE_ORDER_STATE_CHANGED'] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
    ],
  })
  shippingMarkResolution(
    @Query() query: PurchaseOrderShippingMarkResolutionQueryDto,
  ): Promise<PurchaseOrderShippingMarkResolutionDto> {
    return this.shippingMarks.read(query)
  }

  @Get('product-options')
  @RequirePermissions('purchase-orders:create')
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseOrderProductOptionsDto })
  @ApiApplicationContract({
    summary: '查询采购订单产品选项',
    description: '查询采购订单产品可选项，供表单与筛选器使用。',
    operationId: 'purchase_orders_product_options',
    session: 'required', authorization: true, badRequest: true,
    validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_FORBIDDEN_ERRORS] },
      { status: 409, codes: ['PURCHASE_ORDER_STATE_CHANGED'] },
      { status: 422, codes: ['PURCHASE_ORDER_SUPPLIER_UNAVAILABLE', 'VALIDATION_FAILED'] },
    ],
  })
  productOptions(
    @Query() query: PurchaseOrderProductOptionsQueryDto,
  ): ReturnType<PurchaseOrderSourceQueryService['productOptions']> {
    return this.sourceQueries.productOptions(query)
  }

  @Head('product-options/:productId/main-image/:productMediaId/content')
  @ImmutableMediaContentCache()
  @RequirePermissions('purchase-orders:create')
  @ApiProductMediaContentContract('HEAD', {
    operationId: 'purchase_orders_head_product_option_main_image',
        summary: '读取采购订单产品选项主图片响应头',
        operationDescription: '读取采购订单产品选项主图片的响应头信息，不返回响应体。',
    notFoundCode: 'PURCHASE_ORDER_PRODUCT_IMAGE_NOT_FOUND',
    description: '授权访问的采购订单产品选项主图。',
  })
  async headProductOptionMainImage(
    @Param() params: PurchaseOrderProductImageParamDto,
    @Headers('if-none-match') ifNoneMatch: unknown,
    @Headers('range') range: unknown,
    @Query('variant') variant: unknown,
    @Res({ passthrough: true }) response: ProductMediaContentHttpResponse,
  ): Promise<void> {
    const result = await this.productImages.resolve(
      params.productId,
      params.productMediaId,
      ifNoneMatch,
      range,
      'HEAD',
      variant,
    )
    applyProductMediaContentResponse(response, result)
  }

  @Get('product-options/:productId/main-image/:productMediaId/content')
  @ImmutableMediaContentCache()
  @RequirePermissions('purchase-orders:create')
  @ApiProductMediaContentContract('GET', {
    operationId: 'purchase_orders_get_product_option_main_image',
        summary: '查询采购订单产品选项主图片详情',
        operationDescription: '按请求标识查询采购订单产品选项主图片详情；受登录身份、操作权限与数据范围约束。',
    notFoundCode: 'PURCHASE_ORDER_PRODUCT_IMAGE_NOT_FOUND',
    description: '授权访问的采购订单产品选项主图。',
  })
  async getProductOptionMainImage(
    @Param() params: PurchaseOrderProductImageParamDto,
    @Headers('if-none-match') ifNoneMatch: unknown,
    @Headers('range') range: unknown,
    @Query('variant') variant: unknown,
    @Res({ passthrough: true }) response: ProductMediaContentHttpResponse,
  ): Promise<StreamableFile | undefined> {
    const result = await this.productImages.resolve(
      params.productId,
      params.productMediaId,
      ifNoneMatch,
      range,
      'GET',
      variant,
    )
    applyProductMediaContentResponse(response, result)
    return result.stream === undefined
      ? undefined
      : new StreamableFile(result.stream)
  }

  @Get('source-sales-orders')
  @RequirePermissions('purchase-orders:create')
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseOrderSourceSalesOrdersDto })
  @ApiApplicationContract({
    summary: '查询采购订单来源销售订单',
    description: '返回创建采购单可选的来源销售订单。',
    operationId: 'purchase_orders_source_sales_orders',
    session: 'required', authorization: true, badRequest: true,
    validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_FORBIDDEN_ERRORS] },
      { status: 409, codes: ['PURCHASE_ORDER_STATE_CHANGED'] },
      { status: 422, codes: [
        'PURCHASE_ORDER_PRODUCT_MODE_INVALID',
        'PURCHASE_ORDER_SUPPLIER_SOURCE_INVALID',
        'PURCHASE_ORDER_SUPPLIER_UNAVAILABLE',
        'VALIDATION_FAILED',
      ] },
    ],
  })
  sourceSalesOrders(
    @Query() query: PurchaseOrderSourceSalesOrdersQueryDto,
    @CurrentUserId() actorUserId: string = resolveDataScopeActor(),
  ): ReturnType<PurchaseOrderSourceQueryService['salesOrders']> {
    return this.sourceQueries.salesOrders(query, actorUserId)
  }

  @Get('source-sales-orders/:salesOrderId/lines')
  @RequirePermissions('purchase-orders:create')
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseOrderSourceSalesOrderLinesDto })
  @ApiApplicationContract({
    summary: '查询采购订单来源销售订单行',
    description: '返回来源销售订单下可选的产品行。',
    operationId: 'purchase_orders_source_sales_order_lines',
    session: 'required', authorization: true, badRequest: true,
    resourceLocator: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_FORBIDDEN_ERRORS] },
      { status: 404, codes: ['PURCHASE_ORDER_SOURCE_ORDER_NOT_FOUND'] },
      { status: 409, codes: ['PURCHASE_ORDER_STATE_CHANGED'] },
      { status: 422, codes: [
        'PURCHASE_ORDER_PRODUCT_MODE_INVALID',
        'PURCHASE_ORDER_SUPPLIER_SOURCE_INVALID',
        'PURCHASE_ORDER_SUPPLIER_UNAVAILABLE',
        'VALIDATION_FAILED',
      ] },
    ],
  })
  sourceSalesOrderLines(
    @Param() params: PurchaseOrderSourceSalesOrderIdParamDto,
    @Query() query: PurchaseOrderSourceSalesOrderLinesQueryDto,
    @CurrentUserId() actorUserId: string = resolveDataScopeActor(),
  ): ReturnType<PurchaseOrderSourceQueryService['salesOrderLines']> {
    return this.sourceQueries.salesOrderLines(params.salesOrderId, query, actorUserId)
  }

  @Head('source-sales-orders/:salesOrderId/lines/:lineId/main-image/:productMediaId/content')
  @ImmutableMediaContentCache()
  @RequirePermissions('purchase-orders:create')
  @ApiProductMediaContentContract('HEAD', {
    operationId: 'purchase_orders_head_source_sales_order_line_main_image',
        summary: '读取采购订单来源销售订单行主图片响应头',
        operationDescription: '读取采购订单来源销售订单行主图片的响应头信息，不返回响应体。',
    notFoundCode: 'PURCHASE_ORDER_PRODUCT_IMAGE_NOT_FOUND',
    description: '授权访问的采购来源销售订单行主图。',
  })
  async headSourceSalesOrderLineMainImage(
    @Param() params: PurchaseOrderSourceSalesOrderLineImageParamDto,
    @CurrentUserId() actorUserId: string = resolveDataScopeActor(),
    @Headers('if-none-match') ifNoneMatch: unknown,
    @Headers('range') range: unknown,
    @Query('variant') variant: unknown,
    @Res({ passthrough: true }) response: ProductMediaContentHttpResponse,
  ): Promise<void> {
    const result = await this.productImages.resolveSourceLinePreview(
      params.salesOrderId,
      params.lineId,
      params.productMediaId,
      ifNoneMatch,
      range,
      'HEAD',
      variant,
      actorUserId,
    )
    applyProductMediaContentResponse(response, result)
  }

  @Get('source-sales-orders/:salesOrderId/lines/:lineId/main-image/:productMediaId/content')
  @ImmutableMediaContentCache()
  @RequirePermissions('purchase-orders:create')
  @ApiProductMediaContentContract('GET', {
    operationId: 'purchase_orders_get_source_sales_order_line_main_image',
        summary: '查询采购订单来源销售订单行主图片详情',
        operationDescription: '按请求标识查询采购订单来源销售订单行主图片详情；受登录身份、操作权限与数据范围约束。',
    notFoundCode: 'PURCHASE_ORDER_PRODUCT_IMAGE_NOT_FOUND',
    description: '授权访问的采购来源销售订单行主图。',
  })
  async getSourceSalesOrderLineMainImage(
    @Param() params: PurchaseOrderSourceSalesOrderLineImageParamDto,
    @CurrentUserId() actorUserId: string = resolveDataScopeActor(),
    @Headers('if-none-match') ifNoneMatch: unknown,
    @Headers('range') range: unknown,
    @Query('variant') variant: unknown,
    @Res({ passthrough: true }) response: ProductMediaContentHttpResponse,
  ): Promise<StreamableFile | undefined> {
    const result = await this.productImages.resolveSourceLinePreview(
      params.salesOrderId,
      params.lineId,
      params.productMediaId,
      ifNoneMatch,
      range,
      'GET',
      variant,
      actorUserId,
    )
    applyProductMediaContentResponse(response, result)
    return result.stream === undefined
      ? undefined
      : new StreamableFile(result.stream)
  }

  @Head(':purchaseOrderId/lines/:lineId/main-image/:productMediaId/content')
  @ImmutableMediaContentCache()
  @RequireAnyPermissions('purchase-orders:read', 'purchase-orders:payment')
  @ApiProductMediaContentContract('HEAD', {
    operationId: 'purchase_orders_head_product_preview_main_image',
        summary: '读取采购订单产品预览主图片响应头',
        operationDescription: '读取采购订单产品预览主图片的响应头信息，不返回响应体。',
    notFoundCode: 'PURCHASE_ORDER_PRODUCT_IMAGE_NOT_FOUND',
    description: '授权访问的采购订单列表产品预览图。',
  })
  async headProductPreviewMainImage(
    @Param() params: PurchaseOrderLineProductImageParamDto,
    @CurrentUserId() actorUserId: string = resolveDataScopeActor(),
    @Headers('if-none-match') ifNoneMatch: unknown,
    @Headers('range') range: unknown,
    @Query('variant') variant: unknown,
    @Res({ passthrough: true }) response: ProductMediaContentHttpResponse,
  ): Promise<void> {
    const result = await this.productImages.resolveListPreview(
      params.purchaseOrderId,
      params.lineId,
      params.productMediaId,
      ifNoneMatch,
      range,
      'HEAD',
      variant,
      actorUserId,
    )
    applyProductMediaContentResponse(response, result)
  }

  @Get(':purchaseOrderId/lines/:lineId/main-image/:productMediaId/content')
  @ImmutableMediaContentCache()
  @RequireAnyPermissions('purchase-orders:read', 'purchase-orders:payment')
  @ApiProductMediaContentContract('GET', {
    operationId: 'purchase_orders_get_product_preview_main_image',
        summary: '查询采购订单产品预览主图片详情',
        operationDescription: '按请求标识查询采购订单产品预览主图片详情；受登录身份、操作权限与数据范围约束。',
    notFoundCode: 'PURCHASE_ORDER_PRODUCT_IMAGE_NOT_FOUND',
    description: '授权访问的采购订单列表产品预览图。',
  })
  async getProductPreviewMainImage(
    @Param() params: PurchaseOrderLineProductImageParamDto,
    @CurrentUserId() actorUserId: string = resolveDataScopeActor(),
    @Headers('if-none-match') ifNoneMatch: unknown,
    @Headers('range') range: unknown,
    @Query('variant') variant: unknown,
    @Res({ passthrough: true }) response: ProductMediaContentHttpResponse,
  ): Promise<StreamableFile | undefined> {
    const result = await this.productImages.resolveListPreview(
      params.purchaseOrderId,
      params.lineId,
      params.productMediaId,
      ifNoneMatch,
      range,
      'GET',
      variant,
      actorUserId,
    )
    applyProductMediaContentResponse(response, result)
    return result.stream === undefined
      ? undefined
      : new StreamableFile(result.stream)
  }

  @Post('document-uploads')
  @RequirePermissions('purchase-orders:document')
  @HttpCode(HttpStatus.CREATED)
  @ApiConsumes('multipart/form-data')
  @ApiBody({ type: PurchaseOrderDocumentUploadRequestDto })
  @ApiContractResponse({ status: HttpStatus.CREATED, type: PurchaseOrderTemporaryDocumentDto })
  @ApiApplicationContract({
    summary: '上传采购订单临时单据',
    description: '上传采购订单临时单据文件；服务端校验文件类型与大小后返回媒体资产信息。',
    operationId: 'purchase_orders_upload_temporary_document',
    session: 'required', authorization: true, csrf: true, badRequest: true,
    validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_MUTATION_FORBIDDEN_ERRORS] },
      { status: 422, codes: [
        'PURCHASE_ORDER_DOCUMENT_CONTENT_INVALID',
        'PURCHASE_ORDER_DOCUMENT_CONTENT_TOO_LARGE',
        'PURCHASE_ORDER_DOCUMENT_CONTENT_UNSUPPORTED',
        'PURCHASE_ORDER_DOCUMENT_MULTIPART_INVALID',
      ] },
      { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
    ],
  })
  uploadTemporaryDocument(
    @Req() request: PurchaseOrderDocumentMultipartRequest,
  ): Promise<PurchaseOrderTemporaryDocument> {
    return this.documents.uploadTemporary(mutationContext(request), request)
  }

  @Post()
  @RequirePermissions('purchase-orders:create')
  @HttpCode(HttpStatus.CREATED)
  @ApiHeader({
    description: '幂等请求标识（UUID）；相同重试复用同一值。',
    example: '00000000-0000-4000-8000-000000000001',
    name: 'Idempotency-Key',
    required: true,
    schema: {
      type: 'string', format: 'uuid',
      pattern: '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$', example: '00000000-0000-4000-8000-000000000001'
    },
  })
  @ApiContractResponse({ status: HttpStatus.CREATED, type: PurchaseOrderDetailDto })
  @ApiApplicationContract({
    summary: '创建采购订单',
    description: '创建采购订单；请求字段按 DTO 校验，成功后返回创建结果。',
    operationId: 'purchase_orders_create',
    session: 'required', authorization: true, csrf: true, badRequest: true,
    conflict: true, validation: true, privateNoStore: true,
    errors: [
      { status: 413, codes: ['PAYLOAD_TOO_LARGE'] },
      { status: 403, codes: [...COMMON_MUTATION_FORBIDDEN_ERRORS] },
      { status: 404, codes: ['PURCHASE_ORDER_NOT_FOUND'] },
      { status: 409, codes: [
        'PURCHASE_ORDER_CREATE_IDEMPOTENCY_CONFLICT',
        'PURCHASE_ORDER_NUMBER_CONFLICT',
        'PURCHASE_ORDER_NUMBERING_UNAVAILABLE',
        'PURCHASE_SHIPMENT_NUMBER_CONFLICT',
        'PURCHASE_SHIPMENT_NUMBERING_UNAVAILABLE',
        'PURCHASE_ORDER_SHIPPING_MARK_CONTEXT_CHANGED',
        'PURCHASE_ORDER_SHIPPING_MARK_UNAVAILABLE',
        'PURCHASE_ORDER_STATE_CHANGED',
      ] },
      { status: 422, codes: [
        'PAYMENT_RECIPIENT_INVALID', 'PAYMENT_RECIPIENT_IMAGE_UNAVAILABLE',
        'PURCHASE_ORDER_CURRENCY_UNAVAILABLE',
        'PURCHASE_ORDER_CUSTOM_PRICES_INVALID',
        'PURCHASE_ORDER_CUSTOM_SUPPLIER_INVALID',
        'PURCHASE_ORDER_LINE_MODE_MISMATCH',
        'PURCHASE_ORDER_PAYMENT_TERMS_MISMATCH',
        'PURCHASE_ORDER_PRODUCT_MODE_INVALID',
        'PURCHASE_ORDER_PRODUCT_COST_UNAVAILABLE',
        'PURCHASE_ORDER_PRODUCT_SNAPSHOT_INVALID',
        'PURCHASE_ORDER_PRODUCT_SUPPLIER_MISMATCH',
        'PURCHASE_ORDER_PRODUCT_UNAVAILABLE',
        'PURCHASE_ORDER_SOURCE_LINE_INVALID',
        'PURCHASE_ORDER_SOURCE_ORDER_INVALID',
        'PURCHASE_ORDER_SOURCE_QUANTITY_EXCEEDED',
        'PURCHASE_ORDER_SUPPLIER_UNAVAILABLE',
        'PURCHASE_ORDER_SUPPLIER_SOURCE_INVALID',
        'PURCHASE_ORDER_TOTAL_MISMATCH',
        'VALIDATION_FAILED',
      ] },
      { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
    ],
  })
  async create(
    @Body() dto: CreatePurchaseOrderRequestDto,
    @Req() request: object,
    @Headers('idempotency-key') rawIdempotencyKey: unknown,
  ): Promise<PurchaseOrderDetail> {
    const context = mutationContext(request)
    const purchaseOrderId = await this.commands.create({
      ...context,
      idempotencyKey: parsePurchaseOrderIdempotencyKey(rawIdempotencyKey),
    }, dto)
    return this.queries.getById(purchaseOrderId, context.actorUserId)
  }

  @Get(':purchaseOrderId')
  @RequireAnyPermissions('purchase-orders:read', 'purchase-orders:payment')
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseOrderDetailDto })
  @ApiApplicationContract({
    summary: '查询采购订单标识详情',
    description: '按请求标识查询采购订单标识详情；受登录身份、操作权限与数据范围约束。',
    operationId: 'purchase_orders_get_by_id',
    session: 'required', authorization: true, badRequest: true,
    resourceLocator: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_FORBIDDEN_ERRORS] },
      { status: 404, codes: ['PURCHASE_ORDER_NOT_FOUND'] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
    ],
  })
  getById(
    @Param() params: PurchaseOrderIdParamDto,
    @CurrentUserId() actorUserId: string = resolveDataScopeActor(),
  ): Promise<PurchaseOrderDetail> {
    return this.queries.getById(params.purchaseOrderId, actorUserId)
  }

  @Post(':purchaseOrderId/prepare-review-shipping-marks')
  @RequirePermissions('purchase-orders:review')
  @HttpCode(HttpStatus.OK)
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseOrderDetailDto })
  @ApiApplicationContract({
    summary: '准备采购订单审核发运唛头',
    description: '准备采购订单审核发运唛头，校验前置条件并返回所需信息。',
    operationId: 'purchase_orders_prepare_review_shipping_marks',
    session: 'required', authorization: true, csrf: true, badRequest: true,
    resourceLocator: true, conflict: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_MUTATION_FORBIDDEN_ERRORS] },
      { status: 404, codes: ['PURCHASE_ORDER_NOT_FOUND'] },
      { status: 409, codes: ['PURCHASE_ORDER_STATE_CHANGED', 'PURCHASE_ORDER_SHIPPING_MARK_UNAVAILABLE'] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
    ],
  })
  prepareReviewShippingMarks(
    @Param() params: PurchaseOrderIdParamDto,
    @Body() dto: PurchaseOrderPrepareReviewShippingMarksRequestDto,
    @Req() request: object,
  ): Promise<PurchaseOrderDetail> {
    return this.mutations.prepareReviewShippingMarks(mutationContext(request), params.purchaseOrderId, dto)
  }

  @Post(':purchaseOrderId/review')
  @RequirePermissions('purchase-orders:review')
  @HttpCode(HttpStatus.OK)
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseOrderDetailDto })
  @ApiApplicationContract({
    summary: '审核采购订单',
    description: '按审核结果推进采购单状态并记录审核人、原因与时间。',
    operationId: 'purchase_orders_review',
    session: 'required', authorization: true, csrf: true, badRequest: true,
    resourceLocator: true, conflict: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_MUTATION_FORBIDDEN_ERRORS] },
      { status: 404, codes: ['PURCHASE_ORDER_NOT_FOUND'] },
      { status: 409, codes: ['PURCHASE_ORDER_STATE_CHANGED', 'PURCHASE_ORDER_SHIPPING_MARK_UNAVAILABLE'] },
      { status: 422, codes: ['VALIDATION_FAILED', 'PURCHASE_ORDER_IMAGE_REQUIRED', 'PURCHASE_ORDER_IMAGE_STALE', 'PURCHASE_ORDER_IMAGE_UNAVAILABLE', 'PURCHASE_ORDER_DOCUMENT_ALREADY_EXISTS', 'PURCHASE_ORDER_IMAGE_NOT_ALLOWED', 'PURCHASE_ORDER_IMAGE_MARKS_REQUIRED'] },
      { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
    ],
  })
  review(
    @Param() params: PurchaseOrderIdParamDto,
    @Body() dto: PurchaseOrderReviewRequestDto,
    @Req() request: object,
  ): Promise<PurchaseOrderDetail> {
    return this.mutations.review(mutationContext(request), params.purchaseOrderId, dto)
  }

  @Post(':purchaseOrderId/reject')
  @RequirePermissions('purchase-orders:review')
  @HttpCode(HttpStatus.OK)
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseOrderDetailDto })
  @ApiApplicationContract({
    summary: '驳回采购订单',
    description: '驳回采购订单，要求填写原因并推进至对应驳回状态。',
    operationId: 'purchase_orders_reject',
    session: 'required', authorization: true, csrf: true, badRequest: true,
    resourceLocator: true, conflict: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_MUTATION_FORBIDDEN_ERRORS] },
      { status: 404, codes: ['PURCHASE_ORDER_NOT_FOUND'] },
      { status: 409, codes: ['PURCHASE_ORDER_STATE_CHANGED'] },
      { status: 422, codes: [
        'PURCHASE_ORDER_CANCEL_HAS_PAYMENTS',
        'PURCHASE_ORDER_STATUS_TRANSITION_INVALID',
        'VALIDATION_FAILED',
      ] },
    ],
  })
  reject(
    @Param() params: PurchaseOrderIdParamDto,
    @Body() dto: PurchaseOrderRejectRequestDto,
    @Req() request: object,
  ): Promise<PurchaseOrderDetail> {
    return this.mutations.reject(mutationContext(request), params.purchaseOrderId, dto)
  }

  @Patch(':purchaseOrderId/order-status')
  @RequireAnyPermissions('purchase-orders:update', 'purchase-orders:review')
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseOrderDetailDto })
  @ApiApplicationContract({
    summary: '更新采购订单状态',
    description: '更新采购订单状态；并发写操作按接口要求携带版本号，并返回更新后的数据。',
    operationId: 'purchase_orders_update_order_status',
    session: 'required', authorization: true, csrf: true, badRequest: true,
    resourceLocator: true, conflict: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_MUTATION_FORBIDDEN_ERRORS] },
      { status: 404, codes: ['PURCHASE_ORDER_NOT_FOUND'] },
      { status: 422, codes: [
        'PURCHASE_ORDER_CANCEL_HAS_PAYMENTS',
        'PURCHASE_ORDER_STATUS_TRANSITION_INVALID',
        'VALIDATION_FAILED',
      ] },
    ],
  })
  updateOrderStatus(
    @Param() params: PurchaseOrderIdParamDto,
    @Body() dto: PurchaseOrderStatusRequestDto,
    @Req() request: object,
  ): Promise<PurchaseOrderDetail> {
    return this.mutations.updateOrderStatus(
      mutationContext(request), params.purchaseOrderId, dto,
    )
  }

  @Patch(':purchaseOrderId/fulfillment-status')
  @RequirePermissions('purchase-orders:update')
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseOrderDetailDto })
  @ApiApplicationContract({
    summary: '更新采购订单履约状态',
    description: '更新采购订单履约状态；并发写操作按接口要求携带版本号，并返回更新后的数据。',
    operationId: 'purchase_orders_update_fulfillment_status',
    session: 'required', authorization: true, csrf: true, badRequest: true,
    resourceLocator: true, conflict: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_MUTATION_FORBIDDEN_ERRORS] },
      { status: 404, codes: ['PURCHASE_ORDER_NOT_FOUND'] },
      { status: 409, codes: ['PURCHASE_WAREHOUSE_RECEIPT_STATE_CHANGED'] },
      { status: 422, codes: [
        'PURCHASE_WAREHOUSE_RECEIPT_NOT_ALLOWED',
        'PURCHASE_WAREHOUSE_RECEIPT_TARGET_INVALID',
        'PURCHASE_WAREHOUSE_RECEIPT_TIME_FUTURE',
        'PURCHASE_WAREHOUSE_RECEIPT_TIME_BEFORE_SHIPMENT',
        'PURCHASE_ORDER_CANCELLED',
        'PURCHASE_ORDER_FULFILLMENT_TRANSITION_INVALID',
        'PURCHASE_ORDER_STATUS_TRANSITION_INVALID',
        'VALIDATION_FAILED',
      ] },
    ],
  })
  updateFulfillmentStatus(
    @Param() params: PurchaseOrderIdParamDto,
    @Body() dto: PurchaseOrderFulfillmentStatusRequestDto,
    @Req() request: object,
  ): Promise<PurchaseOrderDetail> {
    return this.mutations.updateFulfillmentStatus(
      mutationContext(request), params.purchaseOrderId, dto,
    )
  }

  @Post(':purchaseOrderId/payments')
  @RequirePermissions('purchase-orders:payment')
  @HttpCode(HttpStatus.CREATED)
  @ApiContractResponse({ status: HttpStatus.CREATED, type: PurchaseOrderDetailDto })
  @ApiApplicationContract({
    summary: '记录采购订单付款',
    description: '登记采购付款并更新付款状态与凭证信息。',
    operationId: 'purchase_orders_record_payment',
    session: 'required', authorization: true, csrf: true, badRequest: true,
    resourceLocator: true, conflict: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_MUTATION_FORBIDDEN_ERRORS] },
      { status: 409, codes: ['PURCHASE_PAYABLE_STATE_CHANGED', 'PURCHASE_PAYABLE_IDEMPOTENCY_CONFLICT', 'PAYMENT_RECIPIENT_STATE_CHANGED'] },
      { status: 404, codes: ['PURCHASE_ORDER_NOT_FOUND'] },
      { status: 422, codes: [
        'PAYMENT_RECIPIENT_UNAVAILABLE', 'PAYMENT_RECIPIENT_IMAGE_UNAVAILABLE',
        'PURCHASE_PAYABLE_NOT_AVAILABLE', 'PURCHASE_PAYABLE_POSTING_UNAVAILABLE',
        'PURCHASE_ORDER_CANCELLED',
        'PURCHASE_ORDER_DOCUMENT_UNAVAILABLE',
        'PURCHASE_ORDER_PAYMENT_AMOUNT_INVALID',
        'PURCHASE_ORDER_PAYMENT_EXCEEDS_TOTAL',
        'PURCHASE_ORDER_PAYMENT_METHOD_UNAVAILABLE',
        'PURCHASE_ORDER_STATUS_TRANSITION_INVALID',
        'VALIDATION_FAILED',
      ] },
    ],
  })
  recordPayment(
    @Param() params: PurchaseOrderIdParamDto,
    @Body() dto: PurchaseOrderPaymentRequestDto,
    @Req() request: object,
  ): Promise<PurchaseOrderDetail> {
    return this.mutations.recordPayment(
      mutationContext(request), params.purchaseOrderId, dto,
    )
  }

  @Post(':purchaseOrderId/payments/:paymentId/void')
  @RequirePermissions('purchase-orders:payment')
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseOrderDetailDto })
  @ApiApplicationContract({
    summary: '作废采购订单付款',
    description: '作废采购订单付款，按业务规则校验并保留操作留痕。',
    operationId: 'purchase_orders_void_payment',
    session: 'required', authorization: true, csrf: true, badRequest: true,
    resourceLocator: true, conflict: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_MUTATION_FORBIDDEN_ERRORS] },
      { status: 409, codes: ['PURCHASE_PAYABLE_STATE_CHANGED', 'PURCHASE_PAYABLE_IDEMPOTENCY_CONFLICT'] },
      { status: 404, codes: [
        'PURCHASE_ORDER_NOT_FOUND', 'PURCHASE_ORDER_PAYMENT_NOT_FOUND',
      ] },
      { status: 422, codes: [
        'PURCHASE_PAYABLE_NOT_AVAILABLE', 'PURCHASE_PAYABLE_POSTING_UNAVAILABLE',
        'PURCHASE_ORDER_PAYMENT_ALREADY_VOIDED', 'VALIDATION_FAILED',
      ] },
    ],
  })
  voidPayment(
    @Param() params: PurchaseOrderPaymentIdParamDto,
    @Body() dto: PurchaseOrderPaymentVoidRequestDto,
    @Req() request: object,
  ): Promise<PurchaseOrderDetail> {
    return this.mutations.voidPayment(
      mutationContext(request), params.purchaseOrderId, params.paymentId, dto,
    )
  }

  @Post(':purchaseOrderId/amount-revisions')
  @RequirePermissions('purchase-orders:price-revision')
  @HttpCode(HttpStatus.OK)
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseOrderDetailDto })
  @ApiApplicationContract({
    summary: '修订采购订单金额',
    description: '修订采购订单金额，保留版本变更并返回最新结果。',
    operationId: 'purchase_orders_revise_amount',
    session: 'required', authorization: true, csrf: true, badRequest: true,
    resourceLocator: true, conflict: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_MUTATION_FORBIDDEN_ERRORS] },
      { status: 404, codes: ['PURCHASE_ORDER_NOT_FOUND'] },
      { status: 409, codes: [
        'PURCHASE_ORDER_STATE_CHANGED',
        'PURCHASE_ORDER_AMOUNT_REVISION_HAS_PAYMENTS',
      ] },
      { status: 422, codes: [
        'PURCHASE_ORDER_AMOUNT_INVALID',
        'PURCHASE_ORDER_AMOUNT_REVISION_UNCHANGED',
        'PURCHASE_ORDER_STATUS_TRANSITION_INVALID',
        'PURCHASE_PAYABLE_NOT_AVAILABLE',
        'VALIDATION_FAILED',
      ] },
    ],
  })
  reviseAmount(
    @Param() params: PurchaseOrderIdParamDto,
    @Body() dto: PurchaseOrderAmountRevisionRequestDto,
    @Req() request: object,
  ): Promise<PurchaseOrderDetail> {
    return this.mutations.reviseAmount(
      mutationContext(request), params.purchaseOrderId, dto,
    )
  }

  @Post(':purchaseOrderId/documents')
  @RequirePermissions('purchase-orders:document')
  @HttpCode(HttpStatus.CREATED)
  @ApiContractResponse({ status: HttpStatus.CREATED, type: PurchaseOrderDetailDto })
  @ApiApplicationContract({
    summary: '关联采购订单单据',
    description: '建立采购订单单据关联，校验对象存在性与唯一性。',
    operationId: 'purchase_orders_attach_document',
    session: 'required', authorization: true, csrf: true, badRequest: true,
    resourceLocator: true, conflict: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_MUTATION_FORBIDDEN_ERRORS] },
      { status: 404, codes: ['PURCHASE_ORDER_NOT_FOUND'] },
      { status: 422, codes: [
        'PURCHASE_ORDER_DOCUMENT_ALREADY_EXISTS', 'PURCHASE_ORDER_DOCUMENT_UNAVAILABLE', 'VALIDATION_FAILED',
      ] },
    ],
  })
  attachDocument(
    @Param() params: PurchaseOrderIdParamDto,
    @Body() dto: PurchaseOrderDocumentAttachRequestDto,
    @Req() request: object,
  ): Promise<PurchaseOrderDetail> {
    return this.documents.attach(mutationContext(request), params.purchaseOrderId, dto)
  }

  @Delete(':purchaseOrderId/documents/:documentId')
  @RequirePermissions('purchase-orders:document')
  @ApiContractResponse({ status: HttpStatus.OK, type: PurchaseOrderDetailDto })
  @ApiApplicationContract({
    summary: '解除采购订单单据',
    description: '解除采购订单单据关联，按业务约束清理引用。',
    operationId: 'purchase_orders_detach_document',
    session: 'required', authorization: true, csrf: true, badRequest: true,
    resourceLocator: true, conflict: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_MUTATION_FORBIDDEN_ERRORS] },
      { status: 404, codes: [
        'PURCHASE_ORDER_DOCUMENT_NOT_FOUND', 'PURCHASE_ORDER_NOT_FOUND',
      ] },
      { status: 422, codes: ['VALIDATION_FAILED', 'PURCHASE_ORDER_DOCUMENT_UNAVAILABLE'] },
    ],
  })
  detachDocument(
    @Param() params: PurchaseOrderDocumentIdParamDto,
    @Req() request: object,
  ): Promise<PurchaseOrderDetail> {
    return this.documents.detach(
      mutationContext(request), params.purchaseOrderId, params.documentId,
    )
  }

  @Head(':purchaseOrderId/documents/:documentId/content')
  @RequireAnyPermissions('purchase-orders:read', 'purchase-orders:payment')
  @ApiContractResponse({ status: HttpStatus.OK, description: '私有采购单单据内容。' })
  @ApiContractResponse({ status: HttpStatus.NOT_MODIFIED, description: '单据 ETag 匹配，内容未修改。' })
  @ApiApplicationContract({
    summary: '读取采购订单单据响应头',
    description: '读取采购订单单据的响应头信息，不返回响应体。',
    operationId: 'purchase_orders_head_document_content',
    session: 'required', authorization: true, badRequest: true,
    resourceLocator: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_FORBIDDEN_ERRORS] },
      { status: 404, codes: ['PURCHASE_ORDER_DOCUMENT_NOT_FOUND'] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
      { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
    ],
  })
  async headDocumentContent(
    @Param() params: PurchaseOrderDocumentIdParamDto,
    @CurrentUserId() actorUserId: string = resolveDataScopeActor(),
    @Headers('if-none-match') ifNoneMatch: unknown,
    @Res({ passthrough: true }) response: PurchaseOrderDocumentHttpResponse,
  ): Promise<void> {
    const result = await this.documents.resolveContent(
      params.purchaseOrderId, params.documentId, ifNoneMatch, 'HEAD', actorUserId,
    )
    applyDocumentContentResponse(response, result)
  }

  @Get(':purchaseOrderId/documents/:documentId/content')
  @RequireAnyPermissions('purchase-orders:read', 'purchase-orders:payment')
  @ApiContractResponse({
    status: HttpStatus.OK,
    description: '私有采购单单据内容。',
    content: {
      'image/jpeg': { schema: { type: 'string', format: 'binary' } },
      'image/png': { schema: { type: 'string', format: 'binary' } },
      'image/webp': { schema: { type: 'string', format: 'binary' } },
      'application/pdf': { schema: { type: 'string', format: 'binary' } },
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document': {
        schema: { type: 'string', format: 'binary' },
      },
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': {
        schema: { type: 'string', format: 'binary' },
      },
    },
  })
  @ApiContractResponse({ status: HttpStatus.NOT_MODIFIED, description: '单据 ETag 匹配，内容未修改。' })
  @ApiApplicationContract({
    summary: '读取采购订单单据内容',
    description: '读取采购订单单据的二进制内容，响应使用实际媒体类型而非 JSON 包装。',
    operationId: 'purchase_orders_get_document_content',
    session: 'required', authorization: true, badRequest: true,
    resourceLocator: true, validation: true, privateNoStore: true,
    errors: [
      { status: 403, codes: [...COMMON_FORBIDDEN_ERRORS] },
      { status: 404, codes: ['PURCHASE_ORDER_DOCUMENT_NOT_FOUND'] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
      { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
    ],
  })
  async getDocumentContent(
    @Param() params: PurchaseOrderDocumentIdParamDto,
    @CurrentUserId() actorUserId: string = resolveDataScopeActor(),
    @Headers('if-none-match') ifNoneMatch: unknown,
    @Res({ passthrough: true }) response: PurchaseOrderDocumentHttpResponse,
  ): Promise<StreamableFile | undefined> {
    const result = await this.documents.resolveContent(
      params.purchaseOrderId, params.documentId, ifNoneMatch, 'GET', actorUserId,
    )
    applyDocumentContentResponse(response, result)
    return result.stream === undefined ? undefined : new StreamableFile(result.stream)
  }
}
