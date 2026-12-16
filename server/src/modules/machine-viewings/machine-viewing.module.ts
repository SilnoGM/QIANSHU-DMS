import { Module } from '@nestjs/common'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { MediaModule } from '../media/media.module'
import { NumberingModule } from '../numbering/numbering.module'
import { MachineViewingController } from './machine-viewing.controller'
import { MachineViewingPhotoController } from './machine-viewing-photo.controller'
import { MachineViewingPhotoService } from './machine-viewing-photo.service'
import { MachineViewingQueryService } from './machine-viewing-query.service'
import { MachineViewingService } from './machine-viewing.service'

@Module({
  imports: [PrismaModule, AuthModule, NumberingModule, MediaModule],
  controllers: [MachineViewingPhotoController, MachineViewingController],
  providers: [MachineViewingService, MachineViewingQueryService, MachineViewingPhotoService],
})
export class MachineViewingModule {}
