import { Module } from '@nestjs/common'
import { PrismaModule } from '../../infrastructure/database/prisma.module'
import { AuthModule } from '../auth/auth.module'
import { FundAccountsModule } from '../fund-accounts/fund-accounts.module'
import { MediaModule } from '../media/media.module'
import { NumberingModule } from '../numbering/numbering.module'
import { NotificationModule } from '../notifications/notification.module'
import { InvoiceAutoReviewController } from './auto-review/invoice-auto-review.controller'
import { InvoiceAutoReviewScanService } from './auto-review/invoice-auto-review-scan.service'
import { InvoiceAutoReviewService } from './auto-review/invoice-auto-review.service'
import { InvoiceRequestController } from './invoice-request.controller'
import { InvoiceRequestDocumentService } from './invoice-request-document.service'
import { InvoiceRequestImportService } from './invoice-request-import.service'
import { InvoiceRequestQueryService } from './invoice-request-query.service'
import { InvoiceRequestService } from './invoice-request.service'

/**
 * 开票申请与审批模块。
 *
 * 依赖都来自既有域：编号（申请单号）、媒体（发票照片的暂存、激活与读取）、
 * 资金（结算入账的受控来源 INVOICE_REQUEST → 既有 INVOICE_FEE 类型）。
 * 权限判定分两层：路由用 `@RequirePermissions` 收敛动作，行级归属（运营仅本人、
 * 财务可跨提交人）由服务层按 `invoice-requests:read-all` 解析，见 invoice-request-access.ts。
 */
@Module({
  imports: [PrismaModule, AuthModule, MediaModule, NumberingModule, FundAccountsModule, NotificationModule],
  controllers: [
    // 静态路由必须先于 InvoiceRequestController 的 `GET :id` 注册，
    // 否则 /invoice-requests/auto-review-setting 会被当成申请单 ID 并返回 422。
    InvoiceAutoReviewController,
    InvoiceRequestController,
  ],
  providers: [
    InvoiceAutoReviewService,
    InvoiceAutoReviewScanService,
    InvoiceRequestService,
    InvoiceRequestQueryService,
    InvoiceRequestDocumentService,
    InvoiceRequestImportService,
  ],
})
export class InvoiceRequestModule {}
