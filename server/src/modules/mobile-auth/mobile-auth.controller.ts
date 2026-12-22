import {
  Body,
  Controller,
  Get,
  HttpCode,
  HttpStatus,
  Post,
  Req,
} from '@nestjs/common'
import { ApiTags } from '@nestjs/swagger'

import { ApiException } from '../../infrastructure/http/api.exception'
import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import {
  AllowPasswordChangeRequired,
  Public,
  RequireAuthenticatedSession,
} from '../auth/decorators/auth.decorators'
import { AuthContextDto } from '../auth/dto/auth-context.dto'
import { ChangePasswordRequestDto } from '../auth/dto/change-password-request.dto'
import { LoginRequestDto } from '../auth/dto/login-request.dto'
import { MobileAuthSessionDto } from './dto/mobile-auth.dto'
import { MobileAuthService } from './mobile-auth.service'

type MobileHttpRequest = object & {
  ip?: unknown
  socket?: { remoteAddress?: unknown }
}

function readSourceIp(request: MobileHttpRequest): string {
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

@ApiTags('mobile-auth')
@Controller('mobile/auth')
export class MobileAuthController {
  constructor(private readonly service: MobileAuthService) {}

  @Post('login')
  @Public()
  @HttpCode(HttpStatus.OK)
  @ApiContractResponse({ status: HttpStatus.OK, type: MobileAuthSessionDto })
  @ApiApplicationContract({
    summary: '移动端登录',
    description: '校验用户名密码并签发移动端 Bearer 会话。',
    operationId: 'mobile_auth_login',
    session: 'none',
    csrf: false,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 401, codes: ['INVALID_CREDENTIALS'] },
      { status: 409, codes: ['AUTH_STATE_CHANGED'] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
      { status: 429, codes: ['AUTH_RATE_LIMITED'] },
      {
        status: 503,
        codes: ['AUTH_CAPACITY_UNAVAILABLE', 'AUTH_SERVICE_UNAVAILABLE'],
      },
    ],
  })
  login(@Body() dto: LoginRequestDto, @Req() request: MobileHttpRequest) {
    return this.service.login({
      username: dto.username,
      password: dto.password,
      sourceIp: readSourceIp(request),
      requestId: getRequestId(request),
    })
  }

  @Get('me')
  @RequireAuthenticatedSession()
  @AllowPasswordChangeRequired()
  @ApiContractResponse({ status: HttpStatus.OK, type: AuthContextDto })
  @ApiApplicationContract({
    summary: '查询移动端当前用户',
    description: '返回移动端 Bearer 会话对应的用户、权限与会话时间信息。',
    operationId: 'mobile_auth_me',
    session: 'required',
    auth: 'bearer',
    privateNoStore: true,
    errors: [
      { status: 401, codes: ['AUTHENTICATION_REQUIRED'] },
      { status: 503, codes: ['AUTH_SERVICE_UNAVAILABLE'] },
    ],
  })
  me(@Req() request: MobileHttpRequest) {
    return this.service.me(getRequestAuthContext(request))
  }

  @Post('logout')
  @RequireAuthenticatedSession()
  @AllowPasswordChangeRequired()
  @HttpCode(HttpStatus.NO_CONTENT)
  @ApiContractResponse({ status: HttpStatus.NO_CONTENT })
  @ApiApplicationContract({
    summary: '退出移动端登录',
    description: '注销当前移动端 Bearer 会话。',
    operationId: 'mobile_auth_logout',
    session: 'required',
    auth: 'bearer',
    csrf: false,
    privateNoStore: true,
    errors: [
      { status: 401, codes: ['AUTHENTICATION_REQUIRED'] },
      { status: 503, codes: ['AUTH_SERVICE_UNAVAILABLE'] },
    ],
  })
  async logout(@Req() request: MobileHttpRequest): Promise<void> {
    await this.service.logout({
      auth: getRequestAuthContext(request),
      sourceIp: readSourceIp(request),
      requestId: getRequestId(request),
    })
  }

  @Post('logout-all')
  @RequireAuthenticatedSession()
  @AllowPasswordChangeRequired()
  @HttpCode(HttpStatus.NO_CONTENT)
  @ApiContractResponse({ status: HttpStatus.NO_CONTENT })
  @ApiApplicationContract({
    summary: '退出移动端全部登录',
    description: '注销当前用户全部通道的会话。',
    operationId: 'mobile_auth_logout_all',
    session: 'required',
    auth: 'bearer',
    csrf: false,
    privateNoStore: true,
    errors: [
      { status: 401, codes: ['AUTHENTICATION_REQUIRED'] },
      { status: 409, codes: ['AUTH_STATE_CHANGED'] },
      { status: 503, codes: ['AUTH_SERVICE_UNAVAILABLE'] },
    ],
  })
  async logoutAll(@Req() request: MobileHttpRequest): Promise<void> {
    await this.service.logoutAll({
      auth: getRequestAuthContext(request),
      sourceIp: readSourceIp(request),
      requestId: getRequestId(request),
    })
  }

  @Post('password/change')
  @RequireAuthenticatedSession()
  @AllowPasswordChangeRequired()
  @HttpCode(HttpStatus.OK)
  @ApiContractResponse({ status: HttpStatus.OK, type: MobileAuthSessionDto })
  @ApiApplicationContract({
    summary: '修改移动端账号密码',
    description: '校验当前密码与新密码策略；成功后吊销全部旧会话并返回新的移动端 Bearer 会话。',
    operationId: 'mobile_auth_password_change',
    session: 'required',
    auth: 'bearer',
    csrf: false,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 401, codes: ['AUTHENTICATION_REQUIRED'] },
      { status: 409, codes: ['AUTH_STATE_CHANGED'] },
      {
        status: 422,
        codes: [
          'CURRENT_PASSWORD_INVALID',
          'PASSWORD_MUST_DIFFER',
          'PASSWORD_POLICY_VIOLATION',
          'VALIDATION_FAILED',
        ],
      },
      { status: 429, codes: ['AUTH_RATE_LIMITED'] },
      {
        status: 503,
        codes: ['AUTH_CAPACITY_UNAVAILABLE', 'AUTH_SERVICE_UNAVAILABLE'],
      },
    ],
  })
  async changePassword(
    @Body() dto: ChangePasswordRequestDto,
    @Req() request: MobileHttpRequest,
  ) {
    return this.service.changePassword({
      auth: getRequestAuthContext(request),
      currentPassword: dto.currentPassword,
      newPassword: dto.newPassword,
      sourceIp: readSourceIp(request),
      requestId: getRequestId(request),
    })
  }
}
