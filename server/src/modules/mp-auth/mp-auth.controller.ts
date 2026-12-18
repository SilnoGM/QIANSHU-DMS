import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Post,
  Req,
} from '@nestjs/common'
import { ApiTags } from '@nestjs/swagger'

import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiException } from '../../infrastructure/http/api.exception'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import {
  AllowPasswordChangeRequired,
  Public,
  RequireAuthenticatedSession,
} from '../auth/decorators/auth.decorators'
import { EmptyRequestDto } from '../auth/dto/empty-request.dto'
import { LogoutService } from '../auth/logout.service'
import {
  MpBindRequestDto,
  MpBindResponseDto,
  MpBindingIdParamDto,
  MpBindingsResponseDto,
  MpLoginRequestDto,
  MpLoginResponseDto,
  MpMeDto,
} from './dto/mp-auth.dto'
import { MpAuthService } from './mp-auth.service'

type MpHttpRequest = object & {
  headers?: { cookie?: unknown }
  ip?: unknown
  socket?: { remoteAddress?: unknown }
}

function readSourceIp(request: MpHttpRequest): string {
  if (typeof request.ip === 'string' && request.ip.length > 0) {
    return request.ip
  }
  const socketIp = request.socket?.remoteAddress
  if (typeof socketIp === 'string' && socketIp.length > 0) {
    return socketIp
  }
  throw new ApiException(
    HttpStatus.INTERNAL_SERVER_ERROR,
    'INTERNAL_ERROR',
    '服务器内部错误',
  )
}

@ApiTags('mp')
@Controller('mp/auth')
export class MpAuthController {
  constructor(
    private readonly service: MpAuthService,
    private readonly logoutService: LogoutService,
  ) {}

  @Post('login')
  @Public()
  @HttpCode(HttpStatus.OK)
  @ApiContractResponse({ status: HttpStatus.OK, type: MpLoginResponseDto })
  @ApiApplicationContract({
    summary: '登录',
    description: '校验登录凭证并建立会话。',
    operationId: 'mp_auth_login',
    session: 'none',
    csrf: false,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 400, codes: ['WECHAT_CODE_INVALID'] },
      { status: 403, codes: ['MP_ACCOUNT_UNAVAILABLE'] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
      {
        status: 503,
        codes: ['MP_AUTH_UNAVAILABLE', 'WECHAT_UNAVAILABLE'],
      },
    ],
  })
  login(
    @Body() dto: MpLoginRequestDto,
    @Req() request: MpHttpRequest,
  ) {
    return this.service.login({
      code: dto.code,
      requestId: getRequestId(request),
      sourceIp: readSourceIp(request),
    })
  }

  @Post('bind')
  @Public()
  @HttpCode(HttpStatus.OK)
  @ApiContractResponse({ status: HttpStatus.OK, type: MpBindResponseDto })
  @ApiApplicationContract({
    summary: '绑定小程序认证',
    description: '绑定小程序认证，校验对象存在性与归属关系。',
    operationId: 'mp_auth_bind',
    session: 'none',
    csrf: false,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 400, codes: ['WECHAT_CODE_INVALID'] },
      { status: 401, codes: ['INVALID_CREDENTIALS'] },
      {
        status: 409,
        codes: [
          'MP_IDENTITY_ALREADY_BOUND',
          'MP_BINDING_LIMIT_REACHED',
        ],
      },
      { status: 422, codes: ['VALIDATION_FAILED'] },
      { status: 429, codes: ['AUTH_RATE_LIMITED'] },
      {
        status: 503,
        codes: [
          'MP_AUTH_UNAVAILABLE',
          'WECHAT_UNAVAILABLE',
          'AUTH_CAPACITY_UNAVAILABLE',
          'AUTH_SERVICE_UNAVAILABLE',
        ],
      },
    ],
  })
  bind(
    @Body() dto: MpBindRequestDto,
    @Req() request: MpHttpRequest,
  ) {
    return this.service.bind({
      code: dto.code,
      username: dto.username,
      password: dto.password,
      requestId: getRequestId(request),
      sourceIp: readSourceIp(request),
    })
  }

  @Get('me')
  @RequireAuthenticatedSession()
  @AllowPasswordChangeRequired()
  @ApiContractResponse({ status: HttpStatus.OK, type: MpMeDto })
  @ApiApplicationContract({
    summary: '查询小程序当前用户',
    description: '返回小程序 Bearer 会话对应的用户与绑定信息。',
    operationId: 'mp_auth_me',
    session: 'required',
    auth: 'bearer',
    privateNoStore: true,
    errors: [
      { status: 401, codes: ['AUTHENTICATION_REQUIRED'] },
      { status: 503, codes: ['AUTH_SERVICE_UNAVAILABLE'] },
    ],
  })
  me(@Req() request: MpHttpRequest) {
    return this.service.me(getRequestAuthContext(request))
  }

  @Post('logout')
  @RequireAuthenticatedSession()
  @AllowPasswordChangeRequired()
  @HttpCode(HttpStatus.NO_CONTENT)
  @ApiContractResponse({ status: HttpStatus.NO_CONTENT })
  @ApiApplicationContract({
    summary: '退出登录',
    description: '注销当前会话并清理登录状态。',
    operationId: 'mp_auth_logout',
    session: 'required',
    auth: 'bearer',
    csrf: false,
    badRequest: true,
    privateNoStore: true,
    errors: [
      { status: 401, codes: ['AUTHENTICATION_REQUIRED'] },
      { status: 503, codes: ['AUTH_SERVICE_UNAVAILABLE'] },
    ],
  })
  async logout(
    @Body() _dto: EmptyRequestDto,
    @Req() request: MpHttpRequest,
  ): Promise<void> {
    await this.logoutService.logout({
      auth: getRequestAuthContext(request),
      requestId: getRequestId(request),
      sourceIp: readSourceIp(request),
    })
  }

  @Get('bindings')
  @RequireAuthenticatedSession()
  @AllowPasswordChangeRequired()
  @ApiContractResponse({ status: HttpStatus.OK, type: MpBindingsResponseDto })
  @ApiApplicationContract({
    summary: '查询小程序认证绑定列表',
    description: '分页查询小程序认证绑定，支持接口声明的筛选、分页与排序条件。',
    operationId: 'mp_auth_bindings_list',
    session: 'required',
    auth: 'bearer',
    privateNoStore: true,
    errors: [
      { status: 401, codes: ['AUTHENTICATION_REQUIRED'] },
      { status: 503, codes: ['AUTH_SERVICE_UNAVAILABLE'] },
    ],
  })
  async bindings(@Req() request: MpHttpRequest) {
    const auth = getRequestAuthContext(request)
    return { items: await this.service.listBindings(auth) }
  }

  @Delete('bindings/:bindingId')
  @RequireAuthenticatedSession()
  @AllowPasswordChangeRequired()
  @HttpCode(HttpStatus.NO_CONTENT)
  @ApiContractResponse({ status: HttpStatus.NO_CONTENT })
  @ApiApplicationContract({
    summary: '删除小程序认证绑定',
    description: '删除小程序认证绑定指定记录；存在进行中或受保护关联时按业务规则拒绝。',
    operationId: 'mp_auth_bindings_delete',
    session: 'required',
    auth: 'bearer',
    csrf: false,
    badRequest: true,
    resourceLocator: true,
    privateNoStore: true,
    errors: [
      { status: 401, codes: ['AUTHENTICATION_REQUIRED'] },
      { status: 404, codes: ['MP_BINDING_NOT_FOUND'] },
      { status: 503, codes: ['AUTH_SERVICE_UNAVAILABLE'] },
    ],
  })
  async removeBinding(
    @Param() params: MpBindingIdParamDto,
    @Req() request: MpHttpRequest,
  ): Promise<void> {
    await this.service.removeBinding(
      getRequestAuthContext(request),
      params.bindingId,
      getRequestId(request),
    )
  }
}
