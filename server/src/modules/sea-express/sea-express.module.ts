import { Module } from '@nestjs/common'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { FundAccountsModule } from '../fund-accounts/fund-accounts.module'
import { SeaExpressBillService } from './sea-express-bill.service'
import { SeaExpressController } from './sea-express.controller'
import { SeaExpressDispatchService } from './sea-express-dispatch.service'
import { SeaExpressQueryService } from './sea-express-query.service'
import { SeaExpressSettlementService } from './sea-express-settlement.service'

/**
 * 海快出货与对账：与海运柜次完全分表，顺联航/优集各一张行表与一张结算表。
 * 本期先落地发海快、列表、详情与作废；账单导入、逐行对账与结算在同一模块继续扩展。
 */
@Module({
  imports: [PrismaModule, AuthModule, FundAccountsModule],
  controllers: [SeaExpressController],
  providers: [SeaExpressDispatchService, SeaExpressQueryService, SeaExpressBillService, SeaExpressSettlementService],
})
export class SeaExpressModule {}
