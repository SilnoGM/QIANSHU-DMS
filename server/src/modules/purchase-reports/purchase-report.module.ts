import { Module } from '@nestjs/common'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { DictionaryModule } from '../dictionaries/dictionary.module'
import { PurchaseReportController } from './purchase-report.controller'
import { PurchaseReportQueryService } from './purchase-report-query.service'

@Module({
  imports: [PrismaModule, AuthModule, DictionaryModule],
  controllers: [PurchaseReportController],
  providers: [PurchaseReportQueryService],
})
export class PurchaseReportModule {}
