import { Module } from '@nestjs/common'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { OrderProfitReportController } from './order-profit-report.controller'
import { OrderProfitReportQueryService } from './order-profit-report-query.service'

@Module({
  imports: [PrismaModule, AuthModule],
  controllers: [OrderProfitReportController],
  providers: [OrderProfitReportQueryService],
})
export class OrderProfitReportModule {}
