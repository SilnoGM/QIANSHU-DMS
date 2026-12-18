import { Body, Controller, Get, Headers, HttpCode, Param, Post, Query, Req } from '@nestjs/common'
import { ApiParam, ApiOperation, ApiHeader, ApiTags } from '@nestjs/swagger'
import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../openapi/contract-metadata'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { RequirePermissions } from '../auth/decorators/auth.decorators'
import { SlhBillPageDto } from '../slh-bills/slh-bill.dto'
import {
  SlhReconciliationAutoReconcileRequestDto, SlhReconciliationAutoReconcileResultDto,
  SlhReconciliationBatchCandidateQueryDto, SlhReconciliationBatchCompleteDto, SlhReconciliationBatchCreateDto, SlhReconciliationBatchDetailDto,
  SlhReconciliationBatchIdDto, SlhReconciliationBatchListQueryDto, SlhReconciliationBatchPageDto,
  SlhReconciliationBillOptionPageDto, SlhReconciliationBillOptionQueryDto,
  SlhReconciliationIssueCancelDto, SlhReconciliationIssueCreateDto, SlhReconciliationIssueSummaryDto,
  SlhReconciliationLoadingItemFixDto, SlhReconciliationLoadingItemFixResultDto,
  SlhReconciliationPostReconciledRequestDto, SlhReconciliationPostReconciledResultDto,
  SlhReconciliationReconcilableCountsDto, SlhReconciliationReconcilableCountsRequestDto,
  SlhReconciliationRevertResultDto,
  SlhReconciliationSalesAmountAdjustDto, SlhReconciliationSalesAmountResultDto,
  SlhReconciliationSettlementCreateDto, SlhReconciliationSettlementDto,
  SlhReconciliationSettlementListDto, SlhReconciliationSettlementListQueryDto,
} from './slh-reconciliation-batch.dto'
import { SlhReconciliationAutoService } from './slh-reconciliation-auto.service'
import { SlhReconciliationBatchQueryService } from './slh-reconciliation-batch-query.service'
import { SlhReconciliationBatchService } from './slh-reconciliation-batch.service'
import { SlhReconciliationExceptionService } from './slh-reconciliation-exception.service'
import { SlhReconciliationIssueService } from './slh-reconciliation-issue.service'

function contract(operationId: string, mutation = false, errors: ApiContractErrorOptions[] = []) {
  return ApiApplicationContract({ operationId, session: 'required', authorization: true, csrf: mutation, badRequest: true, validation: true, privateNoStore: true,
    errors: [{ status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED', ...(mutation ? ['CSRF_REJECTED'] : [])] }, { status: 422, codes: ['VALIDATION_FAILED'] }, ...errors] })
}
const notFound: ApiContractErrorOptions = { status: 404, codes: ['SLH_RECON_BATCH_NOT_FOUND', 'SLH_BILL_NOT_FOUND'] }
const writeErrors: ApiContractErrorOptions[] = [
  { status: 409, codes: [
    'SLH_RECON_BATCH_CONFLICT', 'SLH_RECON_BATCH_NO_LINES_TO_RECONCILE', 'SLH_RECON_BATCH_SCOPE_CHANGED',
    'SLH_RECON_BATCH_LINES_NOT_ELIGIBLE', 'SLH_RECON_BATCH_NOT_IN_PROGRESS', 'SLH_RECON_BATCH_STATE_CHANGED',
    'SLH_RECON_BATCH_NUMBERING_UNAVAILABLE', 'SLH_RECON_BATCH_IDEMPOTENCY_CONFLICT',
  ] },
]
/** 确认结算的失败出口：界面值与重算不一致、汇率变化、已有相同结果、提交标识复用等都要能与刷新重试区分。 */
const settlementErrors: ApiContractErrorOptions[] = [
  { status: 409, codes: [
    'SLH_RECON_BATCH_NOT_IN_PROGRESS', 'SLH_RECON_BATCH_STATE_CHANGED', 'SLH_RECON_BATCH_IDEMPOTENCY_CONFLICT',
    'SLH_RECON_SETTLEMENT_SOURCE_MISSING', 'SLH_RECON_SETTLEMENT_RATE_UNAVAILABLE', 'SLH_RECON_SETTLEMENT_RATE_CHANGED',
    'SLH_RECON_SETTLEMENT_MISMATCH', 'SLH_RECON_SETTLEMENT_UNCHANGED', 'SLH_RECON_SETTLEMENT_KEY_REUSED',
    'SLH_RECON_BATCH_ALREADY_POSTED',
    'SLH_RECON_SALES_CURRENCY_UNSUPPORTED',
    'SLH_RECON_CORRECTION_ORIGINAL_NOT_SETTLED', 'SLH_RECON_CORRECTION_ORDER_MISMATCH',
    'SLH_RECON_CORRECTION_ORIGINAL_NOT_POSTED', 'SLH_RECON_CORRECTION_ORIGINAL_UNPOSTED_BACKFILL',
    'SLH_RECON_CORRECTION_ZERO_SETTLEMENT', 'SLH_RECON_CORRECTION_PAYMENT_UNAVAILABLE',
  ] },
]
/** 创建批次的专属失败出口：顺联航对账仅支持台币销售单。 */
const createErrors: ApiContractErrorOptions[] = [
  { status: 409, codes: ['SLH_RECON_SALES_CURRENCY_UNSUPPORTED'] },
]
/**
 * 完成批次的新增失败出口：全量已核对门禁、待审收款占位与代收超收退回。
 * 超收退回会先在同一事务里把相关行重置为未核对、作废其结算记录，再以 409 响应。
 */
const completeErrors: ApiContractErrorOptions[] = [
  { status: 403, codes: ['SLH_RECON_CORRECTION_VOID_FORBIDDEN'] },
  { status: 409, codes: [
    'SLH_RECON_BATCH_UNRECONCILED_MEMBERS', 'SLH_RECON_BATCH_PENDING_RECEIPTS',
    'SLH_RECON_SETTLEMENT_COD_OVERCOLLECTED', 'SLH_RECON_SALES_CURRENCY_UNSUPPORTED',
    'SLH_RECON_BATCH_ALREADY_POSTED', 'SLH_RECON_SETTLEMENT_ORIGIN_ACCOUNT_MISSING',
    'SLH_RECON_CORRECTION_CONFIRMATION_REQUIRED', 'SLH_RECON_CORRECTION_PAYMENT_UNAVAILABLE',
    'SLH_RECON_CORRECTION_ORDER_MISMATCH',
  ] },
]
/** 差异处置的新增失败出口：撤销核对、修正装柜/销售金额、挂起与取消问题单。 */
const exceptionErrors: ApiContractErrorOptions[] = [
  { status: 409, codes: [
    'SLH_RECON_BATCH_NOT_IN_PROGRESS', 'SLH_RECON_BATCH_LINE_NOT_FOUND', 'SLH_RECON_BATCH_STATE_CHANGED',
    'SLH_RECON_BATCH_IDEMPOTENCY_CONFLICT', 'SLH_RECON_ISSUE_ALREADY_OPEN', 'SLH_RECON_ISSUE_NOT_FOUND',
    'SLH_RECON_ISSUE_STATE_CHANGED', 'SLH_RECON_LOADING_ITEM_STATE_CHANGED',
    'SLH_RECON_SALES_AMOUNT_MISMATCH', 'SLH_RECON_SALES_AMOUNT_INVALID', 'SLH_RECON_SALES_AMOUNT_SPLIT_UNREACHABLE',
    'SLH_RECON_SALES_PAYMENT_TERMS_MISMATCH', 'SLH_RECON_SALES_LINE_NOT_FOUND', 'SLH_RECON_SALES_LINE_DUPLICATED',
    'SLH_RECON_SALES_ORDER_STATE_CHANGED', 'SLH_RECON_SALES_ORDER_NOT_EDITABLE', 'SLH_RECON_SALES_AMOUNT_UNCHANGED',
    'SLH_RECON_SETTLEMENT_SOURCE_MISSING', 'SLH_RECON_SALES_CURRENCY_UNSUPPORTED',
    'SLH_RECON_BATCH_ALREADY_POSTED',
  ] },
  { status: 422, codes: ['SLH_RECON_LOADING_ITEM_INVALID'] },
]

/** 对账批次接口：列表、候选/可选账单、静默算可核对行数、详情、创建与完成都已接上实现。 */
function context(request: object) {
  return { actorUserId: getRequestAuthContext(request).userId, requestId: getRequestId(request) }
}

@ApiTags('slh-reconciliation-batches')
@Controller('slh-reconciliation-batches')
export class SlhReconciliationBatchController {
  constructor(
    private readonly commands: SlhReconciliationBatchService,
    private readonly queries: SlhReconciliationBatchQueryService,
    private readonly exceptions: SlhReconciliationExceptionService,
    private readonly issues: SlhReconciliationIssueService,
    private readonly auto: SlhReconciliationAutoService,
  ) {}

  @ApiOperation({
    summary: '查询顺联航对账批次列表',
    description: '分页查询顺联航对账批次，支持接口声明的筛选、分页与排序条件。',
  })
  @Get() @RequirePermissions('slh-bills:reconcile') @ApiContractResponse({ status: 200, type: SlhReconciliationBatchPageDto }) @contract('slh_reconciliation_batches_list')
  list(@Query() query: SlhReconciliationBatchListQueryDto) { return this.queries.list(query) }

  // 必须排在 `:id` 之前，否则会被当成批次主键。
  @ApiOperation({
    summary: '查询顺联航对账批次候选',
    description: '查询顺联航对账批次可选候选对象。',
  })
  @Get('candidates') @RequirePermissions('slh-bills:reconcile') @ApiContractResponse({ status: 200, type: SlhBillPageDto }) @contract('slh_reconciliation_batch_candidates')
  candidates(@Query() query: SlhReconciliationBatchCandidateQueryDto) { return this.queries.candidates(query) }

  @ApiOperation({
    summary: '查询顺联航对账账单选项',
    description: '查询顺联航对账账单可选项，供表单与筛选器使用。',
  })
  @Get('selectable-bills') @RequirePermissions('slh-bills:reconcile') @ApiContractResponse({ status: 200, type: SlhReconciliationBillOptionPageDto }) @contract('slh_reconciliation_bill_options')
  selectableBills(@Query() query: SlhReconciliationBillOptionQueryDto) { return this.queries.selectableBills(query) }

  // 批量算「当前可核对」是纯读，但用 POST 传账单标识：不进 URL，也就不进日志与历史记录。
  @ApiOperation({
    summary: '查询顺联航对账可对账状态统计',
    description: '按状态统计顺联航对账可对账数量，返回各状态计数。',
  })
  @Post('reconcilable-counts') @HttpCode(200) @RequirePermissions('slh-bills:reconcile')
  @ApiContractResponse({ status: 200, type: SlhReconciliationReconcilableCountsDto }) @contract('slh_reconciliation_reconcilable_counts', true)
  reconcilableCounts(@Body() input: SlhReconciliationReconcilableCountsRequestDto) { return this.queries.reconcilableCounts(input) }

  @ApiOperation({
    summary: '创建顺联航对账批次',
    description: '创建顺联航对账批次；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post() @HttpCode(201) @RequirePermissions('slh-bills:reconcile') @ApiHeader({ name: 'Idempotency-Key', required: true, schema: { type: 'string', format: 'uuid', example: '00000000-0000-4000-8000-000000000001' }, description: '幂等请求标识（UUID）；相同重试复用同一值。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiContractResponse({ status: 201, type: SlhReconciliationBatchDetailDto }) @contract('slh_reconciliation_batches_create', true, [notFound, ...writeErrors, ...createErrors])
  create(@Body() input: SlhReconciliationBatchCreateDto, @Headers('idempotency-key') key: unknown, @Req() request: object) {
    return this.commands.create(context(request), input, key)
  }

  @ApiOperation({
    summary: '查询顺联航对账批次详情',
    description: '按请求标识查询顺联航对账批次详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id') @RequirePermissions('slh-bills:reconcile') @ApiContractResponse({ status: 200, type: SlhReconciliationBatchDetailDto }) @contract('slh_reconciliation_batches_get', false, [notFound])
  detail(@Param() params: SlhReconciliationBatchIdDto) { return this.queries.detail(params.id) }

  @ApiOperation({
    summary: '完成顺联航对账批次',
    description: '完成顺联航对账批次，按业务规则校验并推进终态流转。',
  })
  @Post(':id/complete') @HttpCode(200) @RequirePermissions('slh-bills:reconcile')
  @ApiContractResponse({ status: 200, type: SlhReconciliationBatchDetailDto }) @contract('slh_reconciliation_batch_complete', true, [notFound, ...writeErrors, ...completeErrors])
  complete(@Param() params: SlhReconciliationBatchIdDto, @Body() input: SlhReconciliationBatchCompleteDto, @Req() request: object) {
    return this.commands.complete(context(request), params.id, input)
  }

  @ApiOperation({
    summary: '创建顺联航对账结算',
    description: '创建顺联航对账结算；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post(':id/settlements') @HttpCode(201) @RequirePermissions('slh-bills:reconcile')
  @ApiHeader({ name: 'Idempotency-Key', required: true, schema: { type: 'string', format: 'uuid', example: '00000000-0000-4000-8000-000000000001' }, description: '幂等请求标识（UUID）；相同重试复用同一值。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiContractResponse({ status: 201, type: SlhReconciliationSettlementDto }) @contract('slh_reconciliation_settlement_create', true, [notFound, ...settlementErrors])
  settle(
    @Param() params: SlhReconciliationBatchIdDto,
    @Body() input: SlhReconciliationSettlementCreateDto,
    @Headers('idempotency-key') key: unknown,
    @Req() request: object,
  ) {
    return this.commands.settle(context(request), params.id, input, key)
  }

  // 自动对账：dryRun 预检不落库；执行按当前销售归属订单整组写结算，只核对不完成批次。
  @ApiOperation({
    summary: '对账顺联航对账自动',
    description: '对账顺联航对账自动，核对业务数据与结算口径并返回结果。',
  })
  @Post(':id/auto-reconcile') @HttpCode(200) @RequirePermissions('slh-bills:reconcile')
  @ApiContractResponse({ status: 200, type: SlhReconciliationAutoReconcileResultDto }) @contract('slh_reconciliation_auto_reconcile', true, [notFound, ...settlementErrors])
  autoReconcile(
    @Param() params: SlhReconciliationBatchIdDto,
    @Body() input: SlhReconciliationAutoReconcileRequestDto,
    @Req() request: object,
  ) {
    return this.auto.run(context(request), params.id, input)
  }

  // 入账已核对项：按订单组提前入账并回填 COD；全入账时同事务自动完成批次。
  @ApiOperation({
    summary: '顺联航对账标记已对账',
    description: '将批次中已核对项写入入账状态并推进对账流转。',
  })
  @Post(':id/post-reconciled') @HttpCode(200) @RequirePermissions('slh-bills:reconcile')
  @ApiContractResponse({ status: 200, type: SlhReconciliationPostReconciledResultDto }) @contract('slh_reconciliation_post_reconciled', true, [notFound, ...settlementErrors, ...completeErrors])
  postReconciled(
    @Param() params: SlhReconciliationBatchIdDto,
    @Body() input: SlhReconciliationPostReconciledRequestDto,
    @Req() request: object,
  ) {
    return this.commands.postReconciled(context(request), params.id, input)
  }

  @ApiOperation({
    summary: '查询顺联航对账结算列表',
    description: '分页查询顺联航对账结算，支持接口声明的筛选、分页与排序条件。',
  })
  @Get(':id/settlements') @RequirePermissions('slh-bills:reconcile')
  @ApiContractResponse({ status: 200, type: SlhReconciliationSettlementListDto }) @contract('slh_reconciliation_settlements_list', false, [notFound])
  settlements(@Param() params: SlhReconciliationBatchIdDto, @Query() query: SlhReconciliationSettlementListQueryDto) {
    return this.queries.settlements(params.id, query)
  }

  @ApiParam({ name: 'batchLineId', type: 'string', description: '对账批次成员行唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiParam({ name: 'id', type: 'string', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiOperation({
    summary: '回退顺联航对账行',
    description: '回退顺联航对账行，按状态机与关联约束处理。',
  })
  @Post(':id/lines/:batchLineId/revert') @HttpCode(200) @RequirePermissions('slh-bills:reconcile')
  @ApiContractResponse({ status: 200, type: SlhReconciliationRevertResultDto }) @contract('slh_reconciliation_line_revert', true, [notFound, ...exceptionErrors])
  revertLine(@Param('id') id: string, @Param('batchLineId') batchLineId: string, @Req() request: object) {
    return this.issues.revert(context(request), id, batchLineId)
  }

  @ApiParam({ name: 'batchLineId', type: 'string', description: '对账批次成员行唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiParam({ name: 'id', type: 'string', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiOperation({
    summary: '修正顺联航对账行装柜明细',
    description: '修正顺联航对账行装柜明细数据，按补丁规则校验并留痕。',
  })
  @Post(':id/lines/:batchLineId/fix-loading-item') @HttpCode(200) @RequirePermissions('slh-bills:reconcile')
  @ApiContractResponse({ status: 200, type: SlhReconciliationLoadingItemFixResultDto }) @contract('slh_reconciliation_line_fix_loading_item', true, [notFound, ...exceptionErrors])
  fixLoadingItem(
    @Param('id') id: string,
    @Param('batchLineId') batchLineId: string,
    @Body() input: SlhReconciliationLoadingItemFixDto,
    @Req() request: object,
  ) {
    return this.exceptions.fixLoadingItem(context(request), id, batchLineId, input)
  }

  @ApiParam({ name: 'batchLineId', type: 'string', description: '对账批次成员行唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiParam({ name: 'id', type: 'string', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiOperation({
    summary: '调整顺联航对账行销售金额',
    description: '调整顺联航对账行销售金额，校验金额或数量边界后写入变更。',
  })
  @Post(':id/lines/:batchLineId/adjust-sales-amount') @HttpCode(200) @RequirePermissions('slh-bills:reconcile')
  @ApiContractResponse({ status: 200, type: SlhReconciliationSalesAmountResultDto }) @contract('slh_reconciliation_line_adjust_sales_amount', true, [notFound, ...exceptionErrors])
  adjustSalesAmount(
    @Param('id') id: string,
    @Param('batchLineId') batchLineId: string,
    @Body() input: SlhReconciliationSalesAmountAdjustDto,
    @Req() request: object,
  ) {
    return this.exceptions.adjustSalesAmount(context(request), id, batchLineId, input)
  }

  @ApiParam({ name: 'batchLineId', type: 'string', description: '对账批次成员行唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiParam({ name: 'id', type: 'string', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiOperation({
    summary: '挂起顺联航对账行问题',
    description: '挂起顺联航对账行问题，记录原因并暂停后续处理。',
  })
  @Post(':id/lines/:batchLineId/issues') @HttpCode(201) @RequirePermissions('slh-bills:reconcile')
  @ApiHeader({ name: 'Idempotency-Key', required: true, schema: { type: 'string', format: 'uuid', example: '00000000-0000-4000-8000-000000000001' }, description: '幂等请求标识（UUID）；相同重试复用同一值。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiContractResponse({ status: 201, type: SlhReconciliationIssueSummaryDto }) @contract('slh_reconciliation_line_hold_issue', true, [notFound, ...exceptionErrors])
  holdIssue(
    @Param('id') id: string,
    @Param('batchLineId') batchLineId: string,
    @Body() input: SlhReconciliationIssueCreateDto,
    @Headers('idempotency-key') key: unknown,
    @Req() request: object,
  ) {
    return this.issues.hold(context(request), id, batchLineId, input, key)
  }

  @ApiParam({ name: 'issueId', type: 'string', description: '对账事项唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiParam({ name: 'batchLineId', type: 'string', description: '对账批次成员行唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiParam({ name: 'id', type: 'string', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @ApiOperation({
    summary: '取消顺联航对账行问题',
    description: '取消顺联航对账行问题，按业务规则校验允许取消的状态。',
  })
  @Post(':id/lines/:batchLineId/issues/:issueId/cancel') @HttpCode(200) @RequirePermissions('slh-bills:reconcile')
  @ApiContractResponse({ status: 200, type: SlhReconciliationIssueSummaryDto }) @contract('slh_reconciliation_line_cancel_issue', true, [notFound, ...exceptionErrors])
  cancelIssue(
    @Param('id') id: string,
    @Param('batchLineId') batchLineId: string,
    @Param('issueId') issueId: string,
    @Body() input: SlhReconciliationIssueCancelDto,
    @Req() request: object,
  ) {
    return this.issues.cancel(context(request), id, batchLineId, issueId, input)
  }
}
