import { Module } from '@nestjs/common'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { FundAccountsModule } from '../fund-accounts/fund-accounts.module'
import { MediaModule } from '../media/media.module'
import { NumberingModule } from '../numbering/numbering.module'
import { ProxyNodeRenewalController } from './proxy-node-renewal.controller'
import { ProxyNodeRenewalDocumentService } from './proxy-node-renewal-document.service'
import { ProxyNodeRenewalQueryService } from './proxy-node-renewal-query.service'
import { ProxyNodeRenewalService } from './proxy-node-renewal.service'

/**
 * 静态节点续费申请：运营只选本人节点提交，管理员为 IPFoxy 节点补收款码，
 * 财务付款并回填续费花费金额后按 NETWORK_IP_VPN_FEE 受控来源分摊。
 * 分摊人固定为申请人，客户端不能指定 userId、金额拆分或资金规则。
 */
@Module({
  imports: [PrismaModule, AuthModule, MediaModule, NumberingModule, FundAccountsModule],
  controllers: [ProxyNodeRenewalController],
  providers: [
    ProxyNodeRenewalService,
    ProxyNodeRenewalQueryService,
    ProxyNodeRenewalDocumentService,
  ],
})
export class ProxyNodeRenewalModule {}
