import { Module } from '@nestjs/common'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { DictionaryModule } from '../dictionaries/dictionary.module'
import { ShipmentReportController } from './shipment-report.controller'
import { ShipmentReportQueryService } from './shipment-report-query.service'

@Module({
  imports: [PrismaModule, AuthModule, DictionaryModule],
  controllers: [ShipmentReportController],
  providers: [ShipmentReportQueryService],
})
export class ShipmentReportModule {}
