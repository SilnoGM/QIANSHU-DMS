import { Module } from '@nestjs/common'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { ExternalLinkController } from './external-link.controller'
import { ExternalLinkService } from './external-link.service'

@Module({
  imports: [PrismaModule, AuthModule],
  controllers: [ExternalLinkController],
  providers: [ExternalLinkService],
})
export class ExternalLinkModule {}
