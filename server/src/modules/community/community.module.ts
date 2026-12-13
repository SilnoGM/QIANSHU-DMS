import { Module } from '@nestjs/common'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { MediaModule } from '../media/media.module'
import { CommunityPostController } from './community.controller'
import { CommunityPostImageService } from './community-image.service'
import { CommunityPostService } from './community.service'

@Module({
  imports: [PrismaModule, AuthModule, MediaModule],
  controllers: [CommunityPostController],
  providers: [CommunityPostService, CommunityPostImageService],
})
export class CommunityModule {}
