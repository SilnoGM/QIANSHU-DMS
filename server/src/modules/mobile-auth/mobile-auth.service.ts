import { HttpStatus, Injectable } from '@nestjs/common'

import { ApiException } from '../../infrastructure/http/api.exception'
import type { RequestAuthContext } from '../auth/auth-context'
import { AuthContextService } from '../auth/auth-context.service'
import { AuthService } from '../auth/auth.service'
import type { AuthContextDto } from '../auth/dto/auth-context.dto'
import { LogoutService } from '../auth/logout.service'
import { PasswordChangeService } from '../auth/password-change.service'
import { MobileAuthSessionDto } from './dto/mobile-auth.dto'

const AUTHENTICATION_REQUIRED_CODE = 'AUTHENTICATION_REQUIRED'
const AUTHENTICATION_REQUIRED_MESSAGE = '需要登录'

/**
 * 移动端鉴权应用服务：复用现有 Web 登录/登出/改密实现，只负责 MOBILE 通道签发、
 * token 响应包装与移动端路由的通道校验，不复制 Session、限流或审计逻辑。
 */
@Injectable()
export class MobileAuthService {
  constructor(
    private readonly auth: AuthService,
    private readonly authContext: AuthContextService,
    private readonly logoutService: LogoutService,
    private readonly passwordChange: PasswordChangeService,
  ) {}

  async login(input: {
    username: string
    password: string
    sourceIp: string
    requestId: string
  }): Promise<MobileAuthSessionDto> {
    const result = await this.auth.loginMobile(input)
    return this.toSessionDto(result)
  }

  async me(auth: RequestAuthContext): Promise<AuthContextDto> {
    return this.authContext.get(this.requireMobileAuth(auth))
  }

  /**
   * 当前移动端会话登出；非 MOBILE 身份（例如误带的 Web Cookie）按幂等 no-op 处理，
   * 不在移动端入口触发 Web/MP 会话撤销。
   */
  async logout(input: {
    auth: RequestAuthContext
    requestId: string
    sourceIp: string
  }): Promise<void> {
    if (input.auth.channel !== 'MOBILE') {
      return
    }
    await this.logoutService.logout({
      auth: input.auth,
      requestId: input.requestId,
      sourceIp: input.sourceIp,
    })
  }

  async logoutAll(input: {
    auth: RequestAuthContext
    requestId: string
    sourceIp: string
  }): Promise<void> {
    await this.logoutService.logoutAll({
      auth: this.requireMobileAuth(input.auth),
      requestId: input.requestId,
      sourceIp: input.sourceIp,
    })
  }

  async changePassword(input: {
    auth: RequestAuthContext
    currentPassword?: string
    newPassword: string
    requestId: string
    sourceIp: string
  }): Promise<MobileAuthSessionDto> {
    const result = await this.passwordChange.change({
      auth: this.requireMobileAuth(input.auth),
      currentPassword: input.currentPassword,
      newPassword: input.newPassword,
      requestId: input.requestId,
      sourceIp: input.sourceIp,
    })
    return this.toSessionDto(result)
  }

  private toSessionDto(result: Awaited<ReturnType<AuthService['loginMobile']>>): MobileAuthSessionDto {
    return {
      ...this.authContext.fromMutationResult(result),
      token: result.issuedSession.tokenValue,
      tokenType: 'Bearer',
    }
  }

  private requireMobileAuth(auth: RequestAuthContext): RequestAuthContext {
    if (auth.channel !== 'MOBILE') {
      throw new ApiException(
        HttpStatus.UNAUTHORIZED,
        AUTHENTICATION_REQUIRED_CODE,
        AUTHENTICATION_REQUIRED_MESSAGE,
      )
    }
    return auth
  }
}
