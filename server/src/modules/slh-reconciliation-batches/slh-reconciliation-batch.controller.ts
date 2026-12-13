import { Body, Controller, Get, Headers, HttpCode, Param, Post, Query, Req } from '@nestjs/common'
import { ApiHeader, ApiTags } from '@nestjs/swagger'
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

  @Get() @RequirePermissions('slh-bills:reconcile') @ApiContractResponse({ status: 200, type: SlhReconciliationBatchPageDto }) @contract('slh_reconciliation_batches_list')
  list(@Query() query: SlhReconciliationBatchListQueryDto) { return this.queries.list(query) }

  // 必须排在 `:id` 之前，否则会被当成批次主键。
  @Get('candidates') @RequirePermissions('slh-bills:reconcile') @ApiContractResponse({ status: 200, type: SlhBillPageDto }) @contract('slh_reconciliation_batch_candidates')
  candidates(@Query() query: SlhReconciliationBatchCandidateQueryDto) { return this.queries.candidates(query) }

  @Get('selectable-bills') @RequirePermissions('slh-bills:reconcile') @ApiContractResponse({ status: 200, type: SlhReconciliationBillOptionPageDto }) @contract('slh_reconciliation_bill_options')
  selectableBills(@Query() query: SlhReconciliationBillOptionQueryDto) { return this.queries.selectableBills(query) }

  // 批量算「当前可核对」是纯读，但用 POST 传账单标识：不进 URL，也就不进日志与历史记录。
  @Post('reconcilable-counts') @HttpCode(200) @RequirePermissions('slh-bills:reconcile')
  @ApiContractResponse({ status: 200, type: SlhReconciliationReconcilableCountsDto }) @contract('slh_reconciliation_reconcilable_counts', true)
  reconcilableCounts(@Body() input: SlhReconciliationReconcilableCountsRequestDto) { return this.queries.reconcilableCounts(input) }

  @Post() @HttpCode(201) @RequirePermissions('slh-bills:reconcile') @ApiHeader({ name: 'Idempotency-Key', required: true, schema: { type: 'string', format: 'uuid' } })
  @ApiContractResponse({ status: 201, type: SlhReconciliationBatchDetailDto }) @contract('slh_reconciliation_batches_create', true, [notFound, ...writeErrors, ...createErrors])
  create(@Body() input: SlhReconciliationBatchCreateDto, @Headers('idempotency-key') key: unknown, @Req() request: object) {
    return this.commands.create(context(request), input, key)
  }

  @Get(':id') @RequirePermissions('slh-bills:reconcile') @ApiContractResponse({ status: 200, type: SlhReconciliationBatchDetailDto }) @contract('slh_reconciliation_batches_get', false, [notFound])
  detail(@Param() params: SlhReconciliationBatchIdDto) { return this.queries.detail(params.id) }

  @Post(':id/complete') @HttpCode(200) @RequirePermissions('slh-bills:reconcile')
  @ApiContractResponse({ status: 200, type: SlhReconciliationBatchDetailDto }) @contract('slh_reconciliation_batch_complete', true, [notFound, ...writeErrors, ...completeErrors])
  complete(@Param() params: SlhReconciliationBatchIdDto, @Body() input: SlhReconciliationBatchCompleteDto, @Req() request: object) {
    return this.commands.complete(context(request), params.id, input)
  }

  @Post(':id/settlements') @HttpCode(201) @RequirePermissions('slh-bills:reconcile')
  @ApiHeader({ name: 'Idempotency-Key', required: true, schema: { type: 'string', format: 'uuid' } })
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
  @Post(':id/post-reconciled') @HttpCode(200) @RequirePermissions('slh-bills:reconcile')
  @ApiContractResponse({ status: 200, type: SlhReconciliationPostReconciledResultDto }) @contract('slh_reconciliation_post_reconciled', true, [notFound, ...settlementErrors, ...completeErrors])
  postReconciled(
    @Param() params: SlhReconciliationBatchIdDto,
    @Body() input: SlhReconciliationPostReconciledRequestDto,
    @Req() request: object,
  ) {
    return this.commands.postReconciled(context(request), params.id, input)
  }

  @Get(':id/settlements') @RequirePermissions('slh-bills:reconcile')
  @ApiContractResponse({ status: 200, type: SlhReconciliationSettlementListDto }) @contract('slh_reconciliation_settlements_list', false, [notFound])
  settlements(@Param() params: SlhReconciliationBatchIdDto, @Query() query: SlhReconciliationSettlementListQueryDto) {
    return this.queries.settlements(params.id, query)
  }

  @Post(':id/lines/:batchLineId/revert') @HttpCode(200) @RequirePermissions('slh-bills:reconcile')
  @ApiContractResponse({ status: 200, type: SlhReconciliationRevertResultDto }) @contract('slh_reconciliation_line_revert', true, [notFound, ...exceptionErrors])
  revertLine(@Param('id') id: string, @Param('batchLineId') batchLineId: string, @Req() request: object) {
    return this.issues.revert(context(request), id, batchLineId)
  }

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

  @Post(':id/lines/:batchLineId/issues') @HttpCode(201) @RequirePermissions('slh-bills:reconcile')
  @ApiHeader({ name: 'Idempotency-Key', required: true, schema: { type: 'string', format: 'uuid' } })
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
