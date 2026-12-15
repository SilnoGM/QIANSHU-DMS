import { Module } from '@nestjs/common'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { SalesReportController } from './sales-report.controller'
import { SalesReportQueryService } from './sales-report-query.service'

@Module({
  imports: [PrismaModule, AuthModule],
  controllers: [SalesReportController],
  providers: [SalesReportQueryService],
})
export class SalesReportModule {}
