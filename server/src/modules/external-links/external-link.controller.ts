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
import { EXTERNAL_LINK_PERMISSION_CODES } from '../access-control/permission.constants'
import {
  ExternalLinkActiveListDto,
  ExternalLinkAdminListDto,
  ExternalLinkCreateDto,
  ExternalLinkDto,
  ExternalLinkIdParamsDto,
  ExternalLinkUpdateDto,
} from './external-link.dto'
import {
  ExternalLinkService,
  type ExternalLinkCommandContext,
} from './external-link.service'

const EXTERNAL_LINK_MANAGE_PERMISSION = EXTERNAL_LINK_PERMISSION_CODES[0]

function manageContract(
  operationId: string,
  mutation: boolean,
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
      { status: 422, codes: ['VALIDATION_FAILED', 'EXTERNAL_LINK_INVALID'] },
      ...errors,
    ],
  })
}

function context(request: object): ExternalLinkCommandContext {
  return {
    actorUserId: getRequestAuthContext(request).userId,
    requestId: getRequestId(request),
  }
}

@ApiTags('external-links')
@Controller('external-links')
export class ExternalLinkController {
  constructor(private readonly links: ExternalLinkService) {}

  @Get('active')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.OK, type: ExternalLinkActiveListDto })
  @ApiApplicationContract({
    summary: '查询生效外部链接',
    description: '返回当前生效的外部链接列表。',
    operationId: 'external_links_active',
    session: 'required',
    authorization: false,
    privateNoStore: true,
    errors: [{ status: 403, codes: ['PASSWORD_CHANGE_REQUIRED'] }],
  })
  active(): Promise<ExternalLinkActiveListDto> {
    return this.links.active()
  }

  @ApiOperation({
    summary: '查询外部链接列表',
    description: '分页查询外部链接，支持接口声明的筛选、分页与排序条件。',
  })
  @Get()
  @RequirePermissions(EXTERNAL_LINK_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: ExternalLinkAdminListDto })
  @manageContract('external_links_list', false)
  list(): Promise<ExternalLinkAdminListDto> {
    return this.links.list()
  }

  @ApiOperation({
    summary: '创建外部链接',
    description: '创建外部链接；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post()
  @RequirePermissions(EXTERNAL_LINK_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.CREATED, type: ExternalLinkDto })
  @manageContract('external_links_create', true)
  create(
    @Body() body: ExternalLinkCreateDto,
    @Req() request: object,
  ): Promise<ExternalLinkDto> {
    return this.links.create(context(request), body)
  }

  @ApiOperation({
    summary: '更新外部链接',
    description: '更新外部链接；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
  @Patch(':id')
  @RequirePermissions(EXTERNAL_LINK_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: ExternalLinkDto })
  @manageContract('external_links_update', true, [
    { status: 404, codes: ['EXTERNAL_LINK_NOT_FOUND'] },
  ])
  update(
    @Param() params: ExternalLinkIdParamsDto,
    @Body() body: ExternalLinkUpdateDto,
    @Req() request: object,
  ): Promise<ExternalLinkDto> {
    return this.links.update(context(request), params.id, body)
  }

  @ApiOperation({
    summary: '删除外部链接',
    description: '删除外部链接指定记录；存在进行中或受保护关联时按业务规则拒绝。',
  })
  @Delete(':id')
  @HttpCode(HttpStatus.NO_CONTENT)
  @RequirePermissions(EXTERNAL_LINK_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.NO_CONTENT })
  @manageContract('external_links_delete', true, [
    { status: 404, codes: ['EXTERNAL_LINK_NOT_FOUND'] },
  ])
  async remove(
    @Param() params: ExternalLinkIdParamsDto,
    @Req() request: object,
  ): Promise<void> {
    await this.links.delete(context(request), params.id)
  }
}
