import {
  type CanActivate,
  type ExecutionContext,
  HttpStatus,
  Injectable,
} from '@nestjs/common'
import { Reflector } from '@nestjs/core'

import { ApiException } from '../../../infrastructure/http/api.exception'
import { isMpRequest } from '../../../infrastructure/http/mp-route'
import { attachRequestAuthContext } from '../auth-context'
import { AuthSessionService } from '../auth-session.service'
import {
  OPTIONAL_SESSION_METADATA,
  PUBLIC_ROUTE_METADATA,
} from '../decorators/auth.decorators'
import { SessionCookieProvider } from '../providers/session-cookie.provider'

const AUTHENTICATION_REQUIRED_CODE = 'AUTHENTICATION_REQUIRED'
const AUTHENTICATION_REQUIRED_MESSAGE = '需要登录'
const BEARER_TOKEN_PATTERN = /^Bearer[ \t]+(\S+)$/iu

function isObject(value: unknown): value is object {
  return typeof value === 'object' && value !== null
}

/**
 * Header 来自框架边界，测试 double 或代理对象的 getter 也可能抛错。读取失败
 * 统一视为缺少凭证，不能让 Header 内容或底层异常进入认证响应。
 */
function readHeader(request: unknown, name: 'cookie' | 'authorization'): unknown {
  if (!isObject(request)) {
    return undefined
  }

  try {
    const headers: unknown = Reflect.get(request, 'headers')
    return isObject(headers) ? Reflect.get(headers, name) : undefined
  } catch {
    return undefined
  }
}

function readBearerToken(request: unknown): string | null {
  const authorization = readHeader(request, 'authorization')
  if (typeof authorization !== 'string') {
    return null
  }

  const matched = authorization.trim().match(BEARER_TOKEN_PATTERN)
  return matched?.[1] ?? null
}

/**
 * 全局 Session 认证入口。Public 路由完全跳过；OptionalSession 只做不 touch 的有效性
 * 检查，匿名或无效凭证均可继续；其他路由必须得到有效 Session 身份。
 *
 * 凭证优先级与通道隔离：
 * - 有 Session Cookie 时只看 Cookie（要求 WEB 通道，缺失通道按历史 WEB 兼容）；
 * - 无 Cookie 时才读取 Authorization: Bearer（要求 MOBILE 通道）；
 * - 同时携带时不会回退到 Bearer，避免混合凭证绕过 Cookie 的 CSRF 语义；
 * - `/api/mp/` 由 MpAuthenticationGuard 处理，这里跳过。
 */
@Injectable()
export class AuthenticationGuard implements CanActivate {
  constructor(
    private readonly reflector: Reflector,
    private readonly cookieProvider: SessionCookieProvider,
    private readonly sessionService: AuthSessionService,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest<unknown>()
    // 小程序前缀由 MpAuthenticationGuard 处理；这里跳过，但 Web 路由行为完全不变。
    if (isMpRequest(request)) {
      return true
    }

    const targets = [context.getHandler(), context.getClass()]
    const isPublic =
      this.reflector.getAllAndOverride<boolean>(
        PUBLIC_ROUTE_METADATA,
        targets,
      ) ?? false

    if (isPublic) {
      return true
    }

    const isOptional =
      this.reflector.getAllAndOverride<boolean>(
        OPTIONAL_SESSION_METADATA,
        targets,
      ) ?? false
    const cookieToken = this.cookieProvider.readValue(
      readHeader(request, 'cookie'),
    )

    if (cookieToken !== null) {
      // optional-session logout 不能被视为用户活动，因此必须使用不 touch 的验证入口。
      const session = isOptional
        ? await this.sessionService.validateWithoutTouch(cookieToken)
        : await this.sessionService.authenticate(cookieToken)
      if (session === null) {
        return isOptional ? true : this.rejectAuthenticationRequired()
      }
      if ((session.channel ?? 'WEB') !== 'WEB') {
        return isOptional ? true : this.rejectAuthenticationRequired()
      }
      return this.attach(request, session)
    }

    const bearerToken = readBearerToken(request)
    if (bearerToken !== null) {
      const session = isOptional
        ? await this.sessionService.validateWithoutTouch(bearerToken)
        : await this.sessionService.authenticate(bearerToken)
      if (session === null || session.channel !== 'MOBILE') {
        return isOptional ? true : this.rejectAuthenticationRequired()
      }
      return this.attach(request, session)
    }

    return isOptional ? true : this.rejectAuthenticationRequired()
  }

  private attach(
    request: unknown,
    session: Awaited<ReturnType<AuthSessionService['authenticate']>>,
  ): true {
    if (session === null || !isObject(request)) {
      return this.rejectAuthenticationRequired()
    }

    attachRequestAuthContext(request, session)
    return true
  }

  private rejectAuthenticationRequired(): never {
    throw new ApiException(
      HttpStatus.UNAUTHORIZED,
      AUTHENTICATION_REQUIRED_CODE,
      AUTHENTICATION_REQUIRED_MESSAGE,
    )
  }
}
