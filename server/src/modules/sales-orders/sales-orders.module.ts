import { SalesOrderPendingPurchaseController } from './sales-order-pending-purchase.controller'
import { SalesOrderPendingPurchaseQueryService } from './sales-order-pending-purchase-query.service'
import { FundAccountsModule } from '../fund-accounts/fund-accounts.module'
import { SalesReceiptController, SalesReceiptOrderController } from './receipts/sales-receipt.controller'
import { SalesReceiptService } from './receipts/sales-receipt.service'
import { SalesReceiptQueryService } from './receipts/sales-receipt-query.service'
import { SalesReceiptVoucherService } from './receipts/sales-receipt-voucher.service'
import { Module } from '@nestjs/common'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { DictionaryModule } from '../dictionaries/dictionary.module'
import { MediaModule } from '../media/media.module'
import { NumberingModule } from '../numbering/numbering.module'
import { ProductsModule } from '../products/products.module'
import { ShipmentOwnershipModule } from '../shipment-ownership/shipment-ownership.module'
import { ShipmentStorageModule } from '../shipment-storage/shipment-storage.module'
import { SalesOrderCommandService } from './sales-order-command.service'
import { SalesOrderEditService } from './sales-order-edit.service'
import { SalesOrderAutomaticStateService } from './sales-order-automatic-state.service'
import { SalesOrderProductEditQueryService } from './sales-order-product-edit-query.service'
import { SalesOrderProductEditService } from './sales-order-product-edit.service'
import { SalesOrderDocumentMultipartParser } from './documents/sales-order-document-multipart.parser'
import { SalesOrderDocumentService } from './documents/sales-order-document.service'
import { SalesOrderMutationService } from './sales-order-mutation.service'
import { SalesOrderTerminationService } from './sales-order-termination.service'
import { SalesOrderTerminationReversalService } from './sales-order-termination-reversal.service'
import { SalesOrderProductImageService } from './products/sales-order-product-image.service'
import { SalesOrderCloseoutQueryService } from './sales-order-closeout-query.service'
import { SalesOrderFundChangeQueryService } from './sales-order-fund-change-query.service'
import { SalesOrderCompletionBackfillService } from './sales-order-completion-backfill.service'
import { SalesOrderCompletionRepairService } from './sales-order-completion-repair.service'
import { SalesOrderQueryService } from './sales-order-query.service'
import { SalesOrdersController } from './sales-orders.controller'

@Module({
  imports: [
    PrismaModule,
    FundAccountsModule,
    AuthModule,
    DictionaryModule,
    MediaModule,
    NumberingModule,
    ProductsModule,
    ShipmentStorageModule,
    ShipmentOwnershipModule,
  ],
  controllers: [SalesOrderPendingPurchaseController, SalesOrdersController, SalesReceiptController, SalesReceiptOrderController],
  // 自动进待对账服务由顺联航对账域的完成批次复用（代收回填后推进订单）。
  exports: [SalesOrderAutomaticStateService],
  providers: [
    SalesReceiptService, SalesReceiptQueryService, SalesReceiptVoucherService,
    SalesOrderQueryService,
    SalesOrderCloseoutQueryService,
    SalesOrderFundChangeQueryService,
    SalesOrderPendingPurchaseQueryService,
    SalesOrderProductEditQueryService,
    SalesOrderProductEditService,
    SalesOrderEditService,
    SalesOrderCommandService,
    SalesOrderAutomaticStateService,
    SalesOrderMutationService,
    SalesOrderTerminationService,
    SalesOrderTerminationReversalService,
    SalesOrderDocumentService,
    SalesOrderProductImageService,
    SalesOrderCompletionBackfillService,
    SalesOrderCompletionRepairService,
    {
      provide: SalesOrderDocumentMultipartParser,
      useFactory: (): SalesOrderDocumentMultipartParser =>
        new SalesOrderDocumentMultipartParser(),
    },
  ],
})
export class SalesOrdersModule {}
