import { Controller, Get, HttpStatus, Query } from '@nestjs/common'
import { ApiTags } from '@nestjs/swagger'

import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { RequirePermissions } from '../auth/decorators/auth.decorators'
import { AuditQueryService } from './audit-query.service'
import { AuditEventListQueryDto } from './dto/audit-event-list-query.dto'
import { AuditEventPageDto } from './dto/audit-event-page.dto'

@ApiTags('audit')
@Controller('audit-events')
export class AuditController {
  constructor(private readonly auditQuery: AuditQueryService) {}

  @Get()
  @RequirePermissions('audit:read')
  @ApiContractResponse({ status: HttpStatus.OK, type: AuditEventPageDto })
  @ApiApplicationContract({
    summary: '查询审计事件列表',
    description: '分页查询审计事件，支持接口声明的筛选、分页与排序条件。',
    operationId: 'audit_events_list',
    session: 'required',
    authorization: true,
    badRequest: true,
    validation: true,
    privateNoStore: true,
  })
  list(@Query() query: AuditEventListQueryDto): Promise<AuditEventPageDto> {
    return this.auditQuery.list(query)
  }
}
