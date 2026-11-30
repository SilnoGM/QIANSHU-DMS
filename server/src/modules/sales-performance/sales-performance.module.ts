import { Module } from '@nestjs/common'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { SalesPerformanceCommandService } from './sales-performance-command.service'
import { SalesPerformanceController } from './sales-performance.controller'
import { SalesPerformanceQueryService } from './sales-performance-query.service'

@Module({
  imports: [PrismaModule, AuthModule],
  controllers: [SalesPerformanceController],
  providers: [SalesPerformanceQueryService, SalesPerformanceCommandService],
})
export class SalesPerformanceModule {}
