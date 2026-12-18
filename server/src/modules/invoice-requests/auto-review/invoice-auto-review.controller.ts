import {
  Body,
  Controller,
  Get,
  HttpStatus,
  Put,
  Req,
} from '@nestjs/common'
import { ApiOperation, ApiTags } from '@nestjs/swagger'

import { getRequestId } from '../../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../../openapi/contract-metadata'
import { ApiContractResponse } from '../../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../../auth/auth-context'
import { RequirePermissions } from '../../auth/decorators/auth.decorators'
import {
  InvoiceAutoReviewSettingDto,
  InvoiceAutoReviewSettingUpdateRequestDto,
} from './invoice-auto-review.dto'
import {
  InvoiceAutoReviewService,
  type InvoiceAutoReviewContext,
} from './invoice-auto-review.service'

function contract(
  operationId: string,
  mutation = false,
  errors: ApiContractErrorOptions[] = [],
) {
  return ApiApplicationContract({
    operationId,
    session: 'required',
    authorization: true,
    csrf: mutation,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      {
        status: 403,
        codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED', ...(mutation ? ['CSRF_REJECTED'] : [])],
      },
      { status: 422, codes: ['VALIDATION_FAILED'] },
      ...errors,
    ],
  })
}

function context(request: object): InvoiceAutoReviewContext {
  return {
    actorUserId: getRequestAuthContext(request).userId,
    requestId: getRequestId(request),
  }
}

/**
 * 开票审核自动托管设置。读取对开票审核人开放，便于审批页展示当前状态与心跳；
 * 写入需要独立的系统级权限，因为开启后会跳过人工复核。
 */
@ApiTags('invoice-requests')
@Controller('invoice-requests')
export class InvoiceAutoReviewController {
  constructor(private readonly autoReview: InvoiceAutoReviewService) {}

  @ApiOperation({
    summary: '读取开票审核自动托管设置',
    description: '读取开票审核自动托管设置：开关状态、版本、最近修改人与扫描心跳。',
  })
  @Get('auto-review-setting')
  @RequirePermissions('invoice-requests:review')
  @ApiContractResponse({ status: HttpStatus.OK, type: InvoiceAutoReviewSettingDto })
  @contract('invoice_requests_auto_review_setting_read')
  read(): Promise<InvoiceAutoReviewSettingDto> {
    return this.autoReview.read()
  }

  @ApiOperation({
    summary: '更新开票审核自动托管设置',
    description: '开启或关闭开票审核自动托管；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
  @Put('auto-review-setting')
  @RequirePermissions('invoice-requests:auto-review')
  @ApiContractResponse({ status: HttpStatus.OK, type: InvoiceAutoReviewSettingDto })
  @contract('invoice_requests_auto_review_setting_update', true, [
    { status: 409, codes: ['INVOICE_AUTO_REVIEW_STATE_CHANGED'] },
  ])
  update(
    @Body() input: InvoiceAutoReviewSettingUpdateRequestDto,
    @Req() request: object,
  ): Promise<InvoiceAutoReviewSettingDto> {
    return this.autoReview.update(context(request), input)
  }
}
