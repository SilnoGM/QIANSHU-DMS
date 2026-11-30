import { Module } from '@nestjs/common'
import { ConfigService } from '@nestjs/config'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { MpAuthController } from './mp-auth.controller'
import { MpAuthService } from './mp-auth.service'
import { MpIdentityRepository } from './mp-identity.repository'
import {
  WECHAT_CONFIG,
  WECHAT_FETCH,
  WechatCode2SessionClient,
  type WechatConfig,
} from './wechat/wechat-code2session.client'

@Module({
  imports: [PrismaModule, AuthModule],
  controllers: [MpAuthController],
  providers: [
    MpAuthService,
    MpIdentityRepository,
    WechatCode2SessionClient,
    { provide: WECHAT_FETCH, useValue: globalThis.fetch },
    {
      provide: WECHAT_CONFIG,
      inject: [ConfigService],
      useFactory: (config: ConfigService): WechatConfig => ({
        appId: config.get<string>('MP_APP_ID') ?? null,
        appSecret: config.get<string>('MP_APP_SECRET') ?? null,
      }),
    },
  ],
})
export class MpAuthModule {}
