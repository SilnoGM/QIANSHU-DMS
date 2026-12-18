import { Controller, Get, Query } from '@nestjs/common'
import { ApiTags } from '@nestjs/swagger'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { RequirePermissions } from '../auth/decorators/auth.decorators'
import {
  SlhReconciliationIssueListQueryDto, SlhReconciliationIssuePageDto,
} from './slh-reconciliation-batch.dto'
import { SlhReconciliationIssueService } from './slh-reconciliation-issue.service'

/**
 * 对账问题单列表：跨批次查看挂起与已解决记录。
 * 与批次写路径共用 `slh-bills:reconcile`，不额外扩权。
 */
@ApiTags('slh-reconciliation-issues')
@Controller('slh-reconciliation-issues')
export class SlhReconciliationIssueController {
  constructor(private readonly issues: SlhReconciliationIssueService) {}

  @Get()
  @RequirePermissions('slh-bills:reconcile')
  @ApiContractResponse({ status: 200, type: SlhReconciliationIssuePageDto })
  @ApiApplicationContract({
    summary: '查询顺联航对账问题列表',
    description: '分页查询顺联航对账问题，支持接口声明的筛选、分页与排序条件。',
    operationId: 'slh_reconciliation_issues_list', session: 'required', authorization: true,
    badRequest: true, validation: true, privateNoStore: true,
    errors: [{ status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED'] }, { status: 422, codes: ['VALIDATION_FAILED'] }],
  })
  list(@Query() query: SlhReconciliationIssueListQueryDto) {
    return this.issues.list(query)
  }
}
