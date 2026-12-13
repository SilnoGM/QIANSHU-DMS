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
import { ApiTags } from '@nestjs/swagger'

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
    operationId: 'external_links_active',
    session: 'required',
    authorization: false,
    privateNoStore: true,
    errors: [{ status: 403, codes: ['PASSWORD_CHANGE_REQUIRED'] }],
  })
  active(): Promise<ExternalLinkActiveListDto> {
    return this.links.active()
  }

  @Get()
  @RequirePermissions(EXTERNAL_LINK_MANAGE_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: ExternalLinkAdminListDto })
  @manageContract('external_links_list', false)
  list(): Promise<ExternalLinkAdminListDto> {
    return this.links.list()
  }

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
