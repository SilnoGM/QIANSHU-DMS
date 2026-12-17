import { Module } from '@nestjs/common'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { FundAccountsModule } from '../fund-accounts/fund-accounts.module'
import { MediaModule } from '../media/media.module'
import { NumberingModule } from '../numbering/numbering.module'
import { OperatingMiscExpenseController } from './operating-misc-expense.controller'
import { OperatingMiscExpenseDocumentService } from './operating-misc-expense-document.service'
import { OperatingMiscExpenseQueryService } from './operating-misc-expense-query.service'
import { OperatingMiscExpenseService } from './operating-misc-expense.service'

/**
 * 运营杂费：财务在实收实付录入运营杂费并上传付款截图，按类别映射或「其他」选择的
 * 结算方式通过受控资金来源过账；入账后只能整单作废冲正。客户端不传资金规则、业务类型或 consumer。
 */
@Module({
  imports: [PrismaModule, AuthModule, MediaModule, NumberingModule, FundAccountsModule],
  controllers: [OperatingMiscExpenseController],
  providers: [
    OperatingMiscExpenseService,
    OperatingMiscExpenseQueryService,
    OperatingMiscExpenseDocumentService,
  ],
})
export class OperatingMiscExpenseModule {}
