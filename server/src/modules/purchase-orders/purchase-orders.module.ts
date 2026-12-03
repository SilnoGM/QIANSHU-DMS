import { PurchasePayableVoucherService } from './payables/purchase-payable-voucher.service'
import { PaymentRecipientsModule } from '../payment-recipients/payment-recipients.module'
import { FundAccountsModule } from '../fund-accounts/fund-accounts.module'
import { PurchasePayableService } from './payables/purchase-payable.service'
import { PurchasePayableQueryService } from './payables/purchase-payable-query.service'
import { PurchasePayableController } from './payables/purchase-payable.controller'
import { PurchasePaymentController } from './payables/purchase-payment.controller'
import { PurchasePaymentQueryService } from './payables/purchase-payment-query.service'
import { Module } from '@nestjs/common'

import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { DictionaryModule } from '../dictionaries/dictionary.module'
import { MediaModule } from '../media/media.module'
import { NumberingModule } from '../numbering/numbering.module'
import { ProductsModule } from '../products/products.module'
import { ProductAliasesModule } from '../product-aliases/product-alias.module'
import { PurchaseShippingMarksModule } from '../purchase-shipping-marks/purchase-shipping-marks.module'
import { SalesOrdersModule } from '../sales-orders/sales-orders.module'
import { NotificationModule } from '../notifications/notification.module'
import { ShipmentOwnershipModule } from '../shipment-ownership/shipment-ownership.module'
import { PurchaseOrderDocumentMultipartParser } from './documents/purchase-order-document-multipart.parser'
import { PurchaseOrderDocumentService } from './documents/purchase-order-document.service'
import { PurchaseOrderImageDraftController } from './order-images/purchase-order-image-draft.controller'
import { PurchaseOrderImageDraftService } from './order-images/purchase-order-image-draft.service'
import { PurchaseOrderImageRenderer } from './order-images/purchase-order-image-renderer'
import { PriceQuotationSheetController } from './price-quotation-sheet/price-quotation-sheet.controller'
import { PriceQuotationSheetService } from './price-quotation-sheet/price-quotation-sheet.service'
import { PriceQuotationSheetRenderer } from './price-quotation-sheet/price-quotation-sheet-renderer'
import {
  PurchaseOrderFactoryShipmentController,
  SalesOrderFactoryShipmentController,
} from './factory-shipments/purchase-order-factory-shipment.controller'
import { PurchaseOrderFactoryShipmentQueryService } from './factory-shipments/purchase-order-factory-shipment-query.service'
import { PurchaseOrderFactoryShipmentService } from './factory-shipments/purchase-order-factory-shipment.service'
import { PurchaseOrderCommandService } from './purchase-order-command.service'
import { PurchaseOrderCreateDependencyService } from './purchase-order-create-dependency.service'
import { PurchaseOrderMutationService } from './purchase-order-mutation.service'
import { PurchaseOrderProductImageService } from './products/purchase-order-product-image.service'
import { PurchaseOrderQueryService } from './purchase-order-query.service'
import { PurchaseOrderSourceQueryService } from './purchase-order-source-query.service'
import { PurchaseOrderReviewContextService } from './purchase-order-review-context.service'
import { PurchaseOrderReviewContextController } from './purchase-order-review-context.controller'
import { PurchaseOrdersController } from './purchase-orders.controller'
import { SalesOrderPurchaseCoverageService } from './sales-order-purchase-coverage.service'
import { PurchaseShipmentNumberingService } from './shipments/purchase-shipment-numbering.service'
import { PurchaseShipmentNumberBackfillService } from './shipments/purchase-shipment-number-backfill.service'
import { PurchaseShipmentController } from './shipments/purchase-shipment.controller'
import { PurchaseShipmentDeliveryService } from './shipments/purchase-shipment-delivery.service'
import { PurchaseShipmentQueryService } from './shipments/purchase-shipment-query.service'
import { PurchaseShipmentWarehouseMoveService } from './shipments/purchase-shipment-warehouse-move.service'
import { ShipmentLoadGroupService } from './shipments/shipment-load-group.service'

import { PurchaseOrderWarehouseReceiptController } from './warehouse-receipts/purchase-order-warehouse-receipt.controller'
import { PurchaseOrderWarehouseReceiptService } from './warehouse-receipts/purchase-order-warehouse-receipt.service'
import { SalesOrderWarehouseReceiptController } from './warehouse-receipts/sales-order-warehouse-receipt.controller'
import { SalesOrderWarehouseReceiptQueryService } from './warehouse-receipts/sales-order-warehouse-receipt-query.service'
import { SalesOrderWarehouseReceiptService } from './warehouse-receipts/sales-order-warehouse-receipt.service'
import { PurchaseCorrectionController } from './corrections/purchase-correction.controller'
import { PurchaseCorrectionService } from './corrections/purchase-correction.service'
import { PurchaseAutoReviewController } from './auto-review/purchase-auto-review.controller'
import { PurchaseAutoReviewScanService } from './auto-review/purchase-auto-review-scan.service'
import { PurchaseAutoReviewService } from './auto-review/purchase-auto-review.service'

@Module({
  imports: [
    PaymentRecipientsModule,
    FundAccountsModule,
    PrismaModule,
    AuthModule,
    DictionaryModule,
    MediaModule,
    NumberingModule,
    ProductsModule,
    ProductAliasesModule,
    PurchaseShippingMarksModule,
    SalesOrdersModule,
    ShipmentOwnershipModule,
    NotificationModule,
  ],
  controllers: [
    // 静态路由必须先于 PurchaseOrdersController 的 `GET :id` 注册，
    // 否则 /purchase-orders/auto-review-setting 会被当成订单 ID 并返回 422。
    PurchaseAutoReviewController,
    PurchasePayableController,
    PurchasePaymentController,
    PurchaseOrdersController,
    PurchaseOrderImageDraftController,
    PriceQuotationSheetController,
    PurchaseOrderReviewContextController,
    PurchaseOrderFactoryShipmentController,
    SalesOrderFactoryShipmentController,
    PurchaseShipmentController,
    PurchaseOrderWarehouseReceiptController,
    SalesOrderWarehouseReceiptController,
    PurchaseCorrectionController,
  ],
  providers: [
    PurchasePayableVoucherService,
    PurchasePayableService,
    PurchasePayableQueryService,
    PurchasePaymentQueryService,
    PurchaseOrderQueryService,
    PurchaseOrderReviewContextService,
    PurchaseOrderSourceQueryService,
    PurchaseOrderCreateDependencyService,
    SalesOrderPurchaseCoverageService,
    PurchaseOrderFactoryShipmentQueryService,
    PurchaseOrderFactoryShipmentService,
    PurchaseOrderCommandService,
    PurchaseOrderMutationService,
    PurchaseOrderDocumentService,
    PurchaseOrderImageDraftService,
    PurchaseOrderImageRenderer,
    PriceQuotationSheetService,
    PriceQuotationSheetRenderer,
    PurchaseOrderProductImageService,
    PurchaseShipmentQueryService,
    PurchaseShipmentDeliveryService,
    PurchaseShipmentWarehouseMoveService,
    ShipmentLoadGroupService,
    PurchaseShipmentNumberingService,
    PurchaseShipmentNumberBackfillService,
    PurchaseOrderWarehouseReceiptService,
    SalesOrderWarehouseReceiptQueryService,
    SalesOrderWarehouseReceiptService,
    PurchaseCorrectionService,
    PurchaseAutoReviewService,
    PurchaseAutoReviewScanService,
    {
      provide: PurchaseOrderDocumentMultipartParser,
      useFactory: (): PurchaseOrderDocumentMultipartParser =>
        new PurchaseOrderDocumentMultipartParser(),
    },
  ],
})
export class PurchaseOrdersModule {}
