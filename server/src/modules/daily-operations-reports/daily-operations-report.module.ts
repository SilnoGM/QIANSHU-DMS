import { Module } from '@nestjs/common'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { DailyOperationsReportController } from './daily-operations-report.controller'
import { DailyOperationsReportQueryService } from './daily-operations-report-query.service'

/**
 * 日常运营报表：只读聚合开发票、广告费、静态节点续费与运营杂费四类 CNY 费用，
 * 复用既有业务表与资金分录，不写入任何业务或资金数据。
 */
@Module({
  imports: [PrismaModule, AuthModule],
  controllers: [DailyOperationsReportController],
  providers: [DailyOperationsReportQueryService],
})
export class DailyOperationsReportModule {}
