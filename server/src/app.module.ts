import { Module } from '@nestjs/common'
import { ConfigModule } from '@nestjs/config'
import { APP_GUARD, APP_INTERCEPTOR } from '@nestjs/core'

import { validateEnvironment } from './config/env.validation'
import appConfig from './config/app.config'
import assistantConfig from './config/assistant.config'
import authConfig from './config/auth.config'
import cheetahgoConfig from './config/cheetahgo.config'
import ipfoxyConfig from './config/ipfoxy.config'
import mediaConfig from './config/media.config'
import notificationMediaConfig from './config/notification-media.config'
import { HTTP_MODULES } from './http.modules'
import { PrismaModule } from './infrastructure/database/prisma.module'
import { PrivateNoStoreInterceptor } from './infrastructure/http/private-no-store.interceptor'
import { CsrfProtectionGuard } from './modules/auth/guards/csrf-protection.guard'
import { AuthenticationGuard } from './modules/auth/guards/authentication.guard'
import { MpAuthenticationGuard } from './modules/mp-auth/guards/mp-authentication.guard'
import { PasswordChangeRequiredGuard } from './modules/auth/guards/password-change-required.guard'
import { PermissionGuard } from './modules/auth/guards/permission.guard'

@Module({
  imports: [
    ConfigModule.forRoot({
      cache: true,
      isGlobal: true,
      load: [appConfig, authConfig, mediaConfig, ipfoxyConfig, cheetahgoConfig, assistantConfig, notificationMediaConfig],
      validate: validateEnvironment,
    }),
    PrismaModule,
    ...HTTP_MODULES,
  ],
  providers: [
    {
      provide: APP_GUARD,
      useClass: CsrfProtectionGuard,
    },
    {
      provide: APP_GUARD,
      useClass: AuthenticationGuard,
    },
    {
      provide: APP_GUARD,
      useClass: MpAuthenticationGuard,
    },
    {
      provide: APP_GUARD,
      useClass: PasswordChangeRequiredGuard,
    },
    {
      provide: APP_GUARD,
      useClass: PermissionGuard,
    },
    {
      provide: APP_INTERCEPTOR,
      useClass: PrivateNoStoreInterceptor,
    },
  ],
})
export class AppModule {}
