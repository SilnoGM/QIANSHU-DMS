import {
  type CanActivate,
  type ExecutionContext,
  HttpStatus,
  Injectable,
} from '@nestjs/common'
import { Reflector } from '@nestjs/core'

import { ApiException } from '../../../infrastructure/http/api.exception'
import { isMpRequest } from '../../../infrastructure/http/mp-route'
import { attachRequestAuthContext } from '../../auth/auth-context'
import { AuthSessionService } from '../../auth/auth-session.service'
import { PUBLIC_ROUTE_METADATA } from '../../auth/decorators/auth.decorators'

const AUTHENTICATION_REQUIRED_CODE = 'AUTHENTICATION_REQUIRED'
const AUTHENTICATION_REQUIRED_MESSAGE = '需要登录'
const BEARER_TOKEN_PATTERN = /^Bearer[ \t]+(\S+)$/iu

function isObject(value: unknown): value is object {
  return typeof value === 'object' && value !== null
}

/**
 * Header 来自框架边界或测试 double；读取失败统一视为缺少凭证，不让异常内容进入响应。
 */
function readAuthorization(request: unknown): unknown {
  if (!isObject(request)) {
    return undefined
  }
  try {
    const headers: unknown = Reflect.get(request, 'headers')
    return isObject(headers) ? Reflect.get(headers, 'authorization') : undefined
  }
  catch {
    return undefined
  }
}

function readBearerToken(request: unknown): string | null {
  const authorization = readAuthorization(request)
  if (typeof authorization !== 'string') {
    return null
  }

  const matched = authorization.trim().match(BEARER_TOKEN_PATTERN)
  return matched?.[1] ?? null
}

/**
 * 小程序通道认证：只处理 `/api/mp/` 前缀，只接受 Bearer，且会话必须属于 MP 通道。
 * Web 路由完全不受影响；Public 路由（login/bind）只跳过认证，不跳过后续权限默认拒绝。
 */
@Injectable()
export class MpAuthenticationGuard implements CanActivate {
  constructor(
    private readonly reflector: Reflector,
    private readonly sessions: AuthSessionService,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest<unknown>()
    if (!isMpRequest(request)) {
      return true
    }

    const isPublic =
      this.reflector.getAllAndOverride<boolean>(
        PUBLIC_ROUTE_METADATA,
        [context.getHandler(), context.getClass()],
      ) ?? false
    if (isPublic) {
      return true
    }

    const tokenValue = readBearerToken(request)
    if (tokenValue === null) {
      return this.reject()
    }

    const session = await this.sessions.authenticate(tokenValue)
    // Web 会话即使 token 值泄露到小程序侧，也不能作为 Bearer 使用。
    if (session === null || session.channel !== 'MP') {
      return this.reject()
    }
    if (!isObject(request)) {
      return this.reject()
    }

    attachRequestAuthContext(request, session)
    return true
  }

  private reject(): never {
    throw new ApiException(
      HttpStatus.UNAUTHORIZED,
      AUTHENTICATION_REQUIRED_CODE,
      AUTHENTICATION_REQUIRED_MESSAGE,
    )
  }
}
