import { Module } from '@nestjs/common'
import { ConfigModule } from '@nestjs/config'

import appConfig from '../config/app.config'
import authConfig from '../config/auth.config'
import { validateEnvironment } from '../config/env.validation'
import { PrismaModule } from '../infrastructure/database/prisma.module'
import { AuthModule } from '../modules/auth/auth.module'
import { MpIdentityAdminService } from '../modules/mp-auth/mp-identity-admin.service'
import { MpIdentityRepository } from '../modules/mp-auth/mp-identity.repository'

/**
 * 绑定管理命令的独立 application context：复用认证、审计与身份 repository，
 * 不加载 HTTP controller/guard，也不把命令入口暴露成第二条公共 API。
 */
@Module({
  imports: [
    ConfigModule.forRoot({
      cache: true,
      isGlobal: true,
      load: [appConfig, authConfig],
      validate: validateEnvironment,
    }),
    PrismaModule,
    AuthModule,
  ],
  providers: [MpIdentityRepository, MpIdentityAdminService],
})
export class MpIdentityModule {}
