import { Module } from '@nestjs/common'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { MediaModule } from '../media/media.module'
import { TechnicianController } from './technician.controller'
import { TechnicianImageService } from './technician-image.service'
import { TechnicianService } from './technician.service'

@Module({
  imports: [PrismaModule, AuthModule, MediaModule],
  controllers: [TechnicianController],
  providers: [TechnicianService, TechnicianImageService],
})
export class TechnicianModule {}
