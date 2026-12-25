import { PackagingCostModule } from './modules/packaging-costs/packaging-cost.module'
import { PaymentRecipientsModule } from './modules/payment-recipients/payment-recipients.module'
import { AdvertisingRechargeModule } from './modules/advertising-recharges/advertising-recharge.module'
import { ProxyNodeRenewalModule } from './modules/proxy-node-renewals/proxy-node-renewal.module'
import { ContainerBatchModule } from './modules/container-batches/container-batch.module'
import { AuditModule } from './modules/audit/audit.module'
import { AuthModule } from './modules/auth/auth.module'
import { MpAuthModule } from './modules/mp-auth/mp-auth.module'
import { CurrencyModule } from './modules/currencies/currency.module'
import { DictionaryModule } from './modules/dictionaries/dictionary.module'
import { ExchangeRatesModule } from './modules/exchange-rates/exchange-rates.module'
import { FundAccountsModule } from './modules/fund-accounts/fund-accounts.module'
import { FundWithdrawalModule } from './modules/fund-withdrawals/fund-withdrawal.module'
import { HealthModule } from './modules/health/health.module'
import { NumberingModule } from './modules/numbering/numbering.module'
import { PermissionsModule } from './modules/permissions/permissions.module'
import { ProfileModule } from './modules/profile/profile.module'
import { ProductsModule } from './modules/products/products.module'
import { ProductAliasesModule } from './modules/product-aliases/product-alias.module'
import { PurchaseOrdersModule } from './modules/purchase-orders/purchase-orders.module'
import { PurchaseShippingMarksModule } from './modules/purchase-shipping-marks/purchase-shipping-marks.module'
import { RegionsModule } from './modules/regions/regions.module'
import { RolesModule } from './modules/roles/roles.module'
import { ProxyNodesModule } from './modules/proxy-nodes/proxy-node.module'
import { AdAccountsModule } from './modules/ad-accounts/ad-account.module'
import { SalesOrdersModule } from './modules/sales-orders/sales-orders.module'
import { SeaExpressModule } from './modules/sea-express/sea-express.module'
import { ShipmentStorageModule } from './modules/shipment-storage/shipment-storage.module'
import { SlhBillModule } from './modules/slh-bills/slh-bill.module'
import { SlhReconciliationBatchModule } from './modules/slh-reconciliation-batches/slh-reconciliation-batch.module'
import { InvoiceRequestModule } from './modules/invoice-requests/invoice-request.module'
import { MachineViewingModule } from './modules/machine-viewings/machine-viewing.module'
import { NotificationModule } from './modules/notifications/notification.module'
import { AnnouncementModule } from './modules/announcements/announcement.module'
import { CommunityModule } from './modules/community/community.module'
import { ExternalLinkModule } from './modules/external-links/external-link.module'
import { TechnicianModule } from './modules/technicians/technician.module'
import { SalesPerformanceModule } from './modules/sales-performance/sales-performance.module'
import { SalesReportModule } from './modules/sales-reports/sales-report.module'
import { PurchaseReportModule } from './modules/purchase-reports/purchase-report.module'
import { ShipmentReportModule } from './modules/shipment-reports/shipment-report.module'
import { SystemStatusModule } from './modules/system-status/system-status.module'
import { UsersModule } from './modules/users/users.module'
import { OperatingMiscExpenseModule } from './modules/operating-misc-expenses/operating-misc-expense.module'
import { OrderProfitReportModule } from './modules/order-profit-reports/order-profit-report.module'
import { MobileAuthModule } from './modules/mobile-auth/mobile-auth.module'
import { DailyOperationsReportModule } from './modules/daily-operations-reports/daily-operations-report.module'

// 正式运行应用与 OpenAPI preview 必须消费同一清单，避免路由和快照随两份手工列表漂移。
export const HTTP_MODULES = [
  HealthModule,
  AuthModule,
  MpAuthModule,
  ProfileModule,
  UsersModule,
  RolesModule,
  PermissionsModule,
  DictionaryModule,
  CurrencyModule,
  ExchangeRatesModule,
  FundAccountsModule,
  FundWithdrawalModule,
  RegionsModule,
  NumberingModule,
  ProductsModule,
  ProductAliasesModule,
  SalesOrdersModule,
  PurchaseOrdersModule,
  PurchaseShippingMarksModule,
  AuditModule,
  PackagingCostModule,
  PaymentRecipientsModule,
  ContainerBatchModule,
  SeaExpressModule,
  SlhBillModule,
  SlhReconciliationBatchModule,
  InvoiceRequestModule,
  ShipmentStorageModule,
  AdvertisingRechargeModule,
  ProxyNodesModule,
  MachineViewingModule,
  NotificationModule,
  AnnouncementModule,
  CommunityModule,
  ExternalLinkModule,
  TechnicianModule,
  SalesPerformanceModule,
  SalesReportModule,
  PurchaseReportModule,
  ShipmentReportModule,
  SystemStatusModule,
  AdAccountsModule,
  ProxyNodeRenewalModule,
  OperatingMiscExpenseModule,
  OrderProfitReportModule,
  MobileAuthModule,
  DailyOperationsReportModule,
] as const
