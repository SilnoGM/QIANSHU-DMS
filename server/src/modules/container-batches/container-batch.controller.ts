import { Body, Controller, Get, Headers, HttpCode, Param, Patch, Post, Query, Req } from '@nestjs/common'
import { ApiOperation, ApiHeader, ApiTags } from '@nestjs/swagger'
import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../openapi/contract-metadata'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { RequirePermissions } from '../auth/decorators/auth.decorators'
import { ContainerBatchUpdateDto, ContainerLoadingItemUpdateDto, ContainerLoadingItemIdDto, ContainerBatchCreateDto, ContainerBatchDto, ContainerBatchIdDto, ContainerBatchListQueryDto, ContainerBatchPageDto, ContainerBatchPageQueryDto, ContainerLoadingItemCreateDto, ContainerLoadingItemDto, ContainerLoadingItemPageDto } from './container-batch.dto'
import { ContainerSwapContextDto, ContainerSwapContextQueryDto, ContainerSwapRequestDto, ContainerSwapResultDto } from './container-swap.dto'
import { ContainerBatchService } from './container-batch.service'
import { ContainerSwapService } from './container-swap.service'

function contract(operationId: string, mutation = false) {
  return ApiApplicationContract({ operationId, session: 'required', authorization: true, csrf: mutation, badRequest: true, validation: true, privateNoStore: true, errors: [
    { status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED', ...(mutation ? ['CSRF_REJECTED'] : [])] },
    { status: 404, codes: ['CONTAINER_BATCH_NOT_FOUND', 'CONTAINER_LOADING_ITEM_NOT_FOUND'] },
    ...(mutation ? [
      { status: 409, codes: ['CONTAINER_STATE_CHANGED', 'CONTAINER_BATCH_CONFLICT', 'CONTAINER_IDEMPOTENCY_CONFLICT', 'CONTAINER_SHIPMENT_ALREADY_ASSIGNED', 'CONTAINER_SHIPMENT_ALREADY_LOADED', 'CONTAINER_NUMBERING_UNAVAILABLE'] },
      { status: 422, codes: ['VALIDATION_FAILED', 'CONTAINER_WAREHOUSE_UNAVAILABLE', 'CONTAINER_SOURCE_FILE_LOCKED', 'CONTAINER_SHIPMENT_UNAVAILABLE', 'CONTAINER_SHIPMENT_DELIVERED', 'CONTAINER_SHIPMENT_UNLOAD_FORBIDDEN', 'CONTAINER_SHIPMENT_NOT_RECEIVED', 'CONTAINER_SHIPMENT_WAREHOUSE_MISMATCH', 'OCEAN_FREIGHT_SOURCE_FILE_UNAVAILABLE', 'OCEAN_CALCULATION_INVALID', 'OCEAN_CALCULATION_OVERFLOW'] },
      { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
    ] as ApiContractErrorOptions[] : []),
  ] })
}
const swapContract = (operationId: string, mutation = false) => ApiApplicationContract({
  operationId,
  session: 'required',
  authorization: true,
  csrf: mutation,
  badRequest: true,
  validation: true,
  privateNoStore: true,
  errors: [
    { status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED', ...(mutation ? ['CSRF_REJECTED'] : [])] },
    { status: 404, codes: ['CONTAINER_SWAP_SHIPMENT_NOT_FOUND'] },
    ...(mutation ? [
      { status: 409, codes: ['CONTAINER_SWAP_LINE_CHANGED', 'CONTAINER_SWAP_STATE_CHANGED', 'CONTAINER_SWAP_IDEMPOTENCY_CONFLICT'] },
      { status: 422, codes: ['VALIDATION_FAILED', 'CONTAINER_SWAP_NOT_ALLOWED', 'CONTAINER_SWAP_PRODUCT_MISMATCH', 'CONTAINER_SWAP_PRODUCT_INVALID', 'CONTAINER_SWAP_RECIPIENT_INVALID', 'CONTAINER_SWAP_SETTLED', 'CONTAINER_SWAP_RECONCILING', 'CONTAINER_SWAP_PACKAGING_UNPAID'] },
    ] as ApiContractErrorOptions[] : []),
  ],
})
const keyHeader = () => ApiHeader({ name: 'Idempotency-Key', required: true, schema: { type: 'string', format: 'uuid', example: '00000000-0000-4000-8000-000000000001' }, description: '幂等请求标识（UUID）；相同重试复用同一值。', example: '00000000-0000-4000-8000-000000000001' })
const context = (request: object) => ({ actorUserId: getRequestAuthContext(request).userId, requestId: getRequestId(request) })

@ApiTags('container-batches')
@Controller('container-batches')
export class ContainerBatchController {
  constructor(
    private readonly service: ContainerBatchService,
    private readonly swaps: ContainerSwapService,
  ) {}
  @ApiOperation({
    summary: '查询柜次批次列表',
    description: '分页查询柜次批次，支持接口声明的筛选、分页与排序条件。',
  })
  @Get() @RequirePermissions('container-batches:read') @contract('container_batches_list') @ApiContractResponse({ status: 200, type: ContainerBatchPageDto })
  list(@Query() query: ContainerBatchPageQueryDto) { return this.service.list(query) }
  @ApiOperation({
    summary: '创建柜次批次',
    description: '创建柜次批次；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post() @HttpCode(201) @RequirePermissions('container-batches:create') @contract('container_batches_create', true) @keyHeader() @ApiContractResponse({ status: 201, type: ContainerBatchDto })
  create(@Body() input: ContainerBatchCreateDto, @Headers('idempotency-key') key: unknown, @Req() request: object) { return this.service.create(context(request), input, key) }
  @ApiOperation({
    summary: '调换柜次上下文',
    description: '调换柜次上下文，在事务内校验并交换归属或位置。',
  })
  @Get('swap-context') @RequirePermissions('container-batches:update') @swapContract('container_swap_context') @ApiContractResponse({ status: 200, type: ContainerSwapContextDto })
  swapContext(@Query() query: ContainerSwapContextQueryDto) { return this.swaps.getContext(query.leftShipmentId, query.rightShipmentId) }
  @ApiOperation({
    summary: '调换柜次批次',
    description: '调换柜次批次，在事务内校验并交换归属或位置。',
  })
  @Post('swap') @HttpCode(200) @RequirePermissions('container-batches:update') @swapContract('container_batch_swap', true) @keyHeader() @ApiContractResponse({ status: 200, type: ContainerSwapResultDto })
  swap(@Body() input: ContainerSwapRequestDto, @Headers('idempotency-key') key: unknown, @Req() request: object) { return this.swaps.swap(context(request), input, key) }
  @ApiOperation({
    summary: '查询柜次批次详情',
    description: '按请求标识查询柜次批次详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id') @RequirePermissions('container-batches:read') @contract('container_batches_get') @ApiContractResponse({ status: 200, type: ContainerBatchDto })
  get(@Param() params: ContainerBatchIdDto) { return this.service.get(params.id) }
  @ApiOperation({
    summary: '查询柜次装柜明细列表',
    description: '分页查询柜次装柜明细，支持接口声明的筛选、分页与排序条件。',
  })
  @Get(':id/items') @RequirePermissions('container-batches:read') @contract('container_loading_items_list') @ApiContractResponse({ status: 200, type: ContainerLoadingItemPageDto })
  items(@Param() params: ContainerBatchIdDto, @Query() query: ContainerBatchListQueryDto, @Req() request: object) { return this.service.items(params.id, query, context(request).actorUserId) }
  @ApiOperation({
    summary: '创建柜次装柜明细',
    description: '创建柜次装柜明细；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post(':id/items') @HttpCode(201) @RequirePermissions('container-batches:update') @contract('container_loading_items_create', true) @keyHeader() @ApiContractResponse({ status: 201, type: ContainerLoadingItemDto })
  createItem(@Param() params: ContainerBatchIdDto, @Body() input: ContainerLoadingItemCreateDto, @Headers('idempotency-key') key: unknown, @Req() request: object) { return this.service.createItem(context(request), params.id, input, key) }
  @ApiOperation({
    summary: '更新柜次批次',
    description: '更新柜次批次；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
  @Patch(':id') @RequirePermissions('container-batches:update') @contract('container_batches_update', true) @ApiContractResponse({ status: 200, type: ContainerBatchDto })
  update(@Param() params: ContainerBatchIdDto, @Body() input: ContainerBatchUpdateDto, @Req() request: object) { return this.service.update(context(request), params.id, input) }
  @ApiOperation({
    summary: '更新柜次装柜明细',
    description: '更新柜次装柜明细；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
  @Patch(':id/items/:itemId') @RequirePermissions('container-batches:update') @contract('container_loading_items_update', true) @ApiContractResponse({ status: 200, type: ContainerLoadingItemDto })
  updateItem(@Param() params: ContainerLoadingItemIdDto, @Body() input: ContainerLoadingItemUpdateDto, @Req() request: object) { return this.service.updateItem(context(request), params.id, params.itemId, input) }
}
