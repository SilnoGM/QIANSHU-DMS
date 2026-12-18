import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Patch,
  Post,
  Req,
} from '@nestjs/common'
import { ApiOperation, ApiTags } from '@nestjs/swagger'

import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../openapi/contract-metadata'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { RequireAuthenticatedSession, RequirePermissions } from '../auth/decorators/auth.decorators'
import { ANNOUNCEMENT_PERMISSION_CODES } from '../access-control/permission.constants'
import {
  AnnouncementActiveListDto,
  AnnouncementAdminListDto,
  AnnouncementCreateDto,
  AnnouncementDto,
  AnnouncementIdParamsDto,
  AnnouncementUpdateDto,
} from './announcement.dto'
import { AnnouncementService, type AnnouncementCommandContext } from './announcement.service'

const ANNOUNCEMENT_MANAGE_PERMISSION = ANNOUNCEMENT_PERMISSION_CODES[0]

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
      {
        status: 403,
        codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED', ...(mutation ? ['CSRF_REJECTED'] : [])],
      },
      { status: 422, codes: ['VALIDATION_FAILED', 'ANNOUNCEMENT_INVALID'] },
      ...errors,
    ],
  })
}

function context(request: object): AnnouncementCommandContext {
  return {
    actorUserId: getRequestAuthContext(request).userId,
    requestId: getRequestId(request),
  }
}

@ApiTags('announcements')
@Controller('announcements')
export class AnnouncementController {
  constructor(private readonly announcements: AnnouncementService) {}

  @Get('active')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.OK, type: AnnouncementActiveListDto })
  @ApiApplicationContract({
    summary: '查询生效公告',
    description: '返回当前生效的公告列表。',
    operationId: 'announcements_active',
    session: 'required',
    authorization: false,
    privateNoStore: true,
    errors: [{ status: 403, codes: ['PASSWORD_CHANGE_REQUIRED'] }],
  })
  active(): Promise<AnnouncementActiveListDto> {
    return this.announcements.active()
  }

  @ApiOperation({
    summary: '查询公告列表',
    description: '分页查询公告，支持接口声明的筛选、分页与排序条件。',
  })
  @Get()
  @RequirePermissions(ANNOUNCEMENT_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: AnnouncementAdminListDto })
  @contract('announcements_list')
  list(): Promise<AnnouncementAdminListDto> {
    return this.announcements.list()
  }

  @ApiOperation({
    summary: '创建公告',
    description: '创建公告；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post()
  @RequirePermissions(ANNOUNCEMENT_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.CREATED, type: AnnouncementDto })
  @contract('announcements_create', true)
  create(
    @Body() body: AnnouncementCreateDto,
    @Req() request: object,
  ): Promise<AnnouncementDto> {
    return this.announcements.create(context(request), body)
  }

  @ApiOperation({
    summary: '更新公告',
    description: '更新公告；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
  @Patch(':id')
  @RequirePermissions(ANNOUNCEMENT_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: AnnouncementDto })
  @contract('announcements_update', true, [
    { status: 404, codes: ['ANNOUNCEMENT_NOT_FOUND'] },
  ])
  update(
    @Param() params: AnnouncementIdParamsDto,
    @Body() body: AnnouncementUpdateDto,
    @Req() request: object,
  ): Promise<AnnouncementDto> {
    return this.announcements.update(context(request), params.id, body)
  }

  @ApiOperation({
    summary: '删除公告',
    description: '删除公告指定记录；存在进行中或受保护关联时按业务规则拒绝。',
  })
  @Delete(':id')
  @HttpCode(HttpStatus.NO_CONTENT)
  @RequirePermissions(ANNOUNCEMENT_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.NO_CONTENT })
  @contract('announcements_delete', true, [
    { status: 404, codes: ['ANNOUNCEMENT_NOT_FOUND'] },
  ])
  async remove(
    @Param() params: AnnouncementIdParamsDto,
    @Req() request: object,
  ): Promise<void> {
    await this.announcements.delete(context(request), params.id)
  }
}
