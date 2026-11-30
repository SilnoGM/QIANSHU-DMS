import { Module } from '@nestjs/common'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { CommunityPostController } from './community.controller'
import { CommunityPostService } from './community.service'

@Module({
  imports: [PrismaModule, AuthModule],
  controllers: [CommunityPostController],
  providers: [CommunityPostService],
})
export class CommunityModule {}
