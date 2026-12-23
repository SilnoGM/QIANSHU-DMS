import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { lstat, mkdtemp, readFile, readdir, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import path from 'node:path'
import test from 'node:test'
import { fileURLToPath } from 'node:url'

// 测试以自身位置推导仓库根目录，避免调用者从其他工作目录执行时误读同名文件。
const scriptsDirectory = path.dirname(fileURLToPath(import.meta.url))
const repositoryRoot = path.resolve(scriptsDirectory, '..')

const supplierResiduePattern = 'supplier|service[._ /-]?provider'
const supplierResidueAllowlist = Object.freeze([
  // 收款资料以 service_provider.supplier 的稳定 value 绑定，不新增 Supplier
  // 主数据。迁移、权限、媒体引用与配置页面仅开放已批准的收款账户维护范围。
  'scripts/browser-auth/provision-payment-fixtures.mjs',
  'scripts/browser-payment-fixtures.test.mjs',
  'server/prisma/migrations/20260917040739_supplier_payment_profiles/migration.sql',
  'server/prisma/migrations/20260918010000_packaging_payment_recipients/migration.sql',
  'server/prisma/migrations/20260924150633_ocean_freight_bill_retirement/migration.sql',
  'server/src/infrastructure/database/dictionary-schema.spec.ts',
  'server/src/modules/access-control/access-control.service.spec.ts',
  'server/src/modules/access-control/permission.constants.ts',
  'server/src/modules/media/media-reference.contract.spec.ts',
  'server/src/modules/payment-recipients/packaging-payment-profile.service.ts',
  'server/src/modules/payment-recipients/payment-recipient-image.service.spec.ts',
  'server/src/modules/payment-recipients/payment-recipient-image.service.ts',
  'server/src/modules/payment-recipients/payment-recipient.controller.ts',
  'server/src/modules/payment-recipients/payment-recipient.dto.ts',
  'server/src/modules/payment-recipients/payment-recipient.normalizer.spec.ts',
  'server/src/modules/payment-recipients/payment-recipient.service.spec.ts',
  'server/src/modules/payment-recipients/payment-recipient.service.ts',
  'server/src/modules/payment-recipients/payment-recipients.module.ts',
  'server/test/auth-api.e2e-spec.ts',
  'server/test/auth-schema.e2e-spec.ts',
  'server/test/packaging-cost.fixture.ts',
  'server/test/packaging-payment-recipients.e2e-spec.ts',
  'server/test/payment-recipient-profile.e2e-spec.ts',
  'specs/supplier-payment-profiles/implementation.md',
  'web/apps/qsmds-arco/src/api/modules/payment-recipients.ts',
  'web/apps/qsmds-arco/src/components/business/QsPaymentRecipientEditor/QrImageUpload.vue',
  'web/apps/qsmds-arco/src/icons/project-icon-inventory.generated.json',
  'web/apps/qsmds-arco/src/locales/lang/payment-recipient/zh-cn.json',
  'web/apps/qsmds-arco/src/router/modules/supplier.payment.profiles.ts',
  'web/apps/qsmds-arco/src/router/routes.ts',
  // 权限抽屉按资源分组展示，`supplier-payment-profiles` 是收款资料配置的既有权限码资源名，
  // 中文标签与断言只引用该权限码，不新增供应商主数据入口。
  'web/apps/qsmds-arco/src/views/system/permissions/catalog.ts',
  'web/apps/qsmds-arco/src/views/admin/supplier-payment-profiles/index.vue',
  'web/apps/qsmds-arco/src/views/admin/supplier-payment-profiles/packaging-payment-profile.vue',
  'web/apps/qsmds-arco/src/views/admin/supplier-payment-profiles/use-packaging-payment-profile.ts',
  'web/apps/qsmds-arco/src/views/admin/supplier-payment-profiles/use-supplier-payment-profiles.ts',
  'web/apps/qsmds-arco/src/views/system/audit/presentation.ts',
  // 管理员工作台的四级装配契约需要引用收款资料配置模块的路由与其叶子 auth；
  // 仅断言分组装配与工作台准入，不开放任何供应商维护入口。
  'web/apps/qsmds-arco/test/api/basic-data-routes.test.ts',
  'web/apps/qsmds-arco/test/api/system-management-routes.test.ts',
  'web/apps/qsmds-arco/test/api/workbench-access-isolation.test.ts',
  'web/apps/qsmds-arco/test/api/payment-recipients.test.ts',
  'web/apps/qsmds-arco/test/views/packaging-payment-profile-page.test.ts',
  'web/apps/qsmds-arco/test/views/packaging-payment-profile.test.ts',
  'web/apps/qsmds-arco/test/views/supplier-payment-profiles.test.ts',
  // 资源中文名断言只覆盖既有权限码的展示文案，不引入供应商主数据。
  'web/apps/qsmds-arco/test/views/system-management.test.ts',
  // 应付与批量付款按采购单已存 supplierValue 选单、解析历史字典标签；
  // 复制、取消、对账单只展示订单快照或自定义名称，不提供供应商增删改入口。
  // 付款记录列表与审核后金额修订同样只读取采购单快照和字典标签。
  // 自动托管失败通知沿用采购单的供应商展示名，不新增供应商主数据入口。
  'server/src/modules/purchase-orders/auto-review/purchase-auto-review-scan.service.spec.ts',
  'server/src/modules/purchase-orders/auto-review/purchase-auto-review-scan.service.ts',
  'server/src/modules/purchase-orders/payables/README.md',
  'server/src/modules/purchase-orders/payables/purchase-payment-query.service.spec.ts',
  'server/src/modules/purchase-orders/payables/purchase-payment-query.service.ts',
  'server/src/modules/purchase-orders/payables/purchase-payment.dto.ts',
  'server/src/modules/purchase-orders/payables/purchase-payable-batch.logic.spec.ts',
  'server/src/modules/purchase-orders/payables/purchase-payable-batch.logic.ts',
  'server/src/modules/purchase-orders/payables/purchase-payable-batch.transaction.ts',
  'server/src/modules/purchase-orders/payables/purchase-payable-query.service.spec.ts',
  'server/src/modules/purchase-orders/payables/purchase-payable-query.service.ts',
  'server/src/modules/purchase-orders/payables/purchase-payable.controller.spec.ts',
  'server/src/modules/purchase-orders/payables/purchase-payable.controller.ts',
  'server/src/modules/purchase-orders/payables/purchase-payable.dto.ts',
  'server/src/modules/purchase-orders/payables/purchase-payable.service.spec.ts',
  'server/src/modules/purchase-orders/payables/purchase-payable.service.ts',
  'server/test/purchase-order-historical-review.fixture.ts',
  'server/test/purchase-payable-batch.e2e-spec.ts',
  'server/test/purchase-payable.e2e-spec.ts',
  'web/apps/qsmds-arco/src/api/modules/purchase-order-payables.ts',
  'web/apps/qsmds-arco/src/locales/lang/purchase-payment/zh-cn.json',
  'web/apps/qsmds-arco/src/views/operations/purchase-orders/purchase-order-copy.logic.ts',
  'web/apps/qsmds-arco/src/views/workbenches/purchase-payments/batch-payment-page.vue',
  'web/apps/qsmds-arco/src/views/workbenches/purchase-payments/index.vue',
  'web/apps/qsmds-arco/src/views/workbenches/purchase-payments/payment-form.vue',
  'web/apps/qsmds-arco/src/views/workbenches/purchase-payments/payment-records-page.vue',
  'web/apps/qsmds-arco/src/views/workbenches/purchase-payments/purchase-batch-payment-form.vue',
  'web/apps/qsmds-arco/src/views/workbenches/purchase-payments/purchase-payment-statement-action.vue',
  'web/apps/qsmds-arco/src/views/workbenches/purchase-payments/purchase-payment-statement-image.ts',
  'web/apps/qsmds-arco/src/views/workbenches/purchase-payments/purchase-payments.logic.ts',
  'web/apps/qsmds-arco/src/views/workbenches/purchase-payments/use-purchase-batch-payment.ts',
  'web/apps/qsmds-arco/src/views/workbenches/purchase-payments/use-purchase-payment-statement.ts',
  'web/apps/qsmds-arco/test/api/purchase-order-payables.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-batch-payment-form.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-batch-payment.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-order-copy.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-order-list-payment.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-payable-link.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-payable-payment.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-payment-form.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-payment-statement-image.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-payment-statement.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-review-cancellation.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-review-recovery.test.ts',
  // 审核确认摘要与复制信息弹窗仅展示已存采购供应商，不新增供应商主数据。
  'web/apps/qsmds-arco/src/locales/lang/purchase-order-list/zh-cn.json',
  'web/apps/qsmds-arco/src/views/operations/purchase-orders/purchase-order-review-details.vue',
  'web/apps/qsmds-arco/src/views/operations/purchase-orders/purchase-order-review-modal.vue',
  'web/apps/qsmds-arco/src/locales/lang/purchase-review/zh-cn.json',
  'web/apps/qsmds-arco/src/views/operations/purchase-orders/purchase-shipment-summary.vue',
  'web/apps/qsmds-arco/src/views/workbenches/purchase-reviews/index.vue',
  'web/apps/qsmds-arco/test/views/purchase-order-review.test.ts',
  // 现有 UI 规范明确记录供应商字典选择契约；货件/入仓只展示采购单已有供应商快照。
  'docs/前端文档/UI设计规范.md',
  'server/src/modules/purchase-orders/purchase-order-review-context.service.spec.ts',
  'server/src/modules/purchase-orders/purchase-order-review-context.service.ts',
  'server/src/modules/purchase-orders/shipments/purchase-shipment-query.service.spec.ts',
  'server/src/modules/purchase-orders/shipments/purchase-shipment-query.service.ts',
  'server/src/modules/purchase-orders/shipments/purchase-shipment.controller.spec.ts',
  'server/src/modules/purchase-orders/shipments/purchase-shipment.dto.ts',
  'server/test/purchase-shipment-read.e2e-spec.ts',
  'web/apps/qsmds-arco/src/components/business/QsWarehouseReceiptModal/index.vue',
  'web/apps/qsmds-arco/src/locales/lang/purchase-shipment-detail/zh-cn.json',
  'web/apps/qsmds-arco/src/locales/lang/purchase-shipments/zh-cn.json',
  'web/apps/qsmds-arco/src/locales/lang/purchase-warehouse-receipt/zh-cn.json',
  'web/apps/qsmds-arco/src/views/workbenches/shipments/index.vue',
  'web/apps/qsmds-arco/src/views/workbenches/shipments/logic.ts',
  'web/apps/qsmds-arco/src/views/workbenches/shipments/shipment-detail-drawer.vue',
  'web/apps/qsmds-arco/test/views/purchase-shipments.logic.test.ts',
  // 采购单图片只冻结并渲染订单供应商名称；不新增 Supplier model、查询入口或关系。
  'server/src/modules/purchase-orders/order-images/purchase-order-image-renderer.spec.ts',
  'server/src/modules/purchase-orders/order-images/purchase-order-image-renderer.ts',
  'server/src/modules/purchase-orders/order-images/purchase-order-image-snapshot.spec.ts',
  'server/src/modules/purchase-orders/order-images/purchase-order-image-snapshot.ts',
  'server/test/purchase-order-image-draft.e2e-spec.ts',
  // 唛头绑定及采购消费仅引用供应商字典稳定值；此精确边界不恢复 Supplier 主数据。
  'scripts/browser-auth/provision-shipping-mark-fixtures.mjs',
  'scripts/browser-shipping-mark-fixtures.test.mjs',
  'server/src/modules/purchase-orders/purchase-order-shipping-mark-input.spec.ts',
  'server/src/modules/purchase-shipping-marks/purchase-shipping-mark-resolution.dto.ts',
  'server/src/modules/purchase-shipping-marks/purchase-shipping-mark-resolver.service.spec.ts',
  'server/src/modules/purchase-shipping-marks/purchase-shipping-mark-resolver.service.ts',
  'server/test/purchase-shipping-mark-atomicity.e2e-spec.ts',
  'server/test/purchase-shipping-mark-atomicity.fixture.ts',
  'server/test/purchase-shipping-mark-resolution.e2e-spec.ts',
  'specs/purchase-shipping-mark-binding/issuance-tasks.md',
  'web/apps/qsmds-arco/test/views/purchase-order-shipping-mark.logic.test.ts',
  'server/prisma/migrations/20260906090104_supplier_shipping_mark_rule_bindings/migration.sql',
  'server/src/modules/purchase-shipping-marks/purchase-shipping-marks.controller.ts',
  'server/src/modules/purchase-shipping-marks/purchase-shipping-marks.service.ts',
  'server/src/modules/purchase-shipping-marks/purchase-shipping-marks.service.spec.ts',
  'server/src/modules/purchase-shipping-marks/shipping-mark-binding.dto.ts',
  'server/src/modules/purchase-shipping-marks/shipping-mark-binding.persistence.ts',
  'server/test/shipping-mark-bindings.e2e-spec.ts',
  'specs/purchase-shipping-mark-binding/design.md',
  'specs/purchase-shipping-mark-binding/requirements.md',
  'web/apps/qsmds-arco/src/api/modules/shipping-mark-bindings.ts',
  'web/apps/qsmds-arco/src/locales/lang/shipping-mark-binding/zh-cn.json',
  'web/apps/qsmds-arco/src/views/system/basic-data/numbering/shipping-mark-bindings.vue',
  'web/apps/qsmds-arco/src/views/system/basic-data/numbering/use-shipping-mark-bindings.ts',
  'web/apps/qsmds-arco/test/api/shipping-mark-bindings.test.ts',
  'web/apps/qsmds-arco/test/browser/shipping-mark-bindings.browser.scenario.mjs',
  'docs/后端文档/数据库迁移规范.md',
  'scripts/contract-check.test.mjs',
  'scripts/openapi-contract.mjs',
  'scripts/openapi-contract.test.mjs',
  'scripts/root-governance.test.mjs',
  'server/prisma/migrations/20260805090000_supplier_management_schema_and_permissions/migration.sql',
  'server/prisma/migrations/20260809090000_supplier_domain_retirement/migration.sql',
  'server/src/infrastructure/database/supplier-retirement-schema.spec.ts',
  'server/test/app.e2e-spec.ts',
  'server/test/dictionary-catalog-api.e2e-spec.ts',
  'server/test/dictionary-e2e-database.ts',
  'server/test/product-create-api.e2e-spec.ts',
  'server/test/product-create-e2e-harness.ts',
  'server/test/supplier-retirement-migration.e2e-spec.ts',
  // 产品规格与已授权的数据结构必须记录当前供应商字典消费边界；精确文件白名单
  // 只允许 supplierValue stable-value 语义，不恢复旧 Supplier 领域入口。
  'server/openapi/openapi.json',
  // iOS 固定契约是 Server OpenAPI 的只读镜像，只随已发布 Tag 同步；
  // 其中 supplier 字段是既有接口文档，不新增供应商主数据入口。
  'ios/Contract/openapi.json',
  // OpenAPI 标签注册表需复述既有操作 tag 名称 `supplier-payment-profiles` 并补充中文说明，
  // 仅用于接口文档映射，不新增供应商主数据入口。
  'server/src/openapi/openapi-tags.ts',
  'server/prisma/migrations/20260812090000_product_list_schema/migration.sql',
  'server/prisma/schema.prisma',
  'server/src/infrastructure/database/product-list-schema.spec.ts',
  'server/src/infrastructure/database/product-media-cutover-schema.spec.ts',
  'server/src/modules/products/dto/product-create.dto.ts',
  'server/src/modules/products/dto/product-dtos.spec.ts',
  'server/src/modules/products/dto/product-list-query.dto.ts',
  'server/src/modules/products/dto/product-response.dto.ts',
  'server/src/modules/products/dto/product-update.dto.ts',
  'server/src/modules/products/product-command.normalizer.spec.ts',
  'server/src/modules/products/product-command.normalizer.ts',
  'server/src/modules/products/product-command.persistence.spec.ts',
  'server/src/modules/products/product-command.persistence.ts',
  'server/src/modules/products/product-command.service.spec.ts',
  'server/src/modules/products/product-command.service.ts',
  'server/src/modules/products/product-create-fingerprint.spec.ts',
  'server/src/modules/products/product-create-fingerprint.ts',
  'server/src/modules/products/product-query.mapper.spec.ts',
  'server/src/modules/products/product-query.mapper.ts',
  'server/src/modules/products/product-query.normalizer.spec.ts',
  'server/src/modules/products/product-query.normalizer.ts',
  'server/src/modules/products/product-query.service.spec.ts',
  'server/src/modules/products/product-query.service.ts',
  'server/src/modules/products/product-update.normalizer.spec.ts',
  'server/src/modules/products/product-update.normalizer.ts',
  'server/src/modules/products/product-update.persistence.ts',
  'server/src/modules/products/product-update.service.spec.ts',
  'server/src/modules/products/product-update.service.ts',
  'server/src/modules/products/products.controller.spec.ts',
  'server/src/modules/products/products.controller.ts',
  'server/test/product-list-api.e2e-spec.ts',
  'server/test/product-schema.e2e-spec.ts',
  'server/test/product-view-update-api.e2e-spec.ts',
  // 销售订单 E2E 只用 supplierValue 构造可被快照的 ACTIVE Product，
  // 不恢复供应商主数据、API 或权限边界。
  'server/src/modules/sales-orders/dto/sales-order-query-dto.spec.ts',
  'server/src/modules/sales-orders/dto/sales-order-query.dto.ts',
  'server/src/modules/sales-orders/dto/sales-order-response.dto.ts',
  // 销售产品修改查询仍只消费 supplierValue 稳定字典值；查询服务与规格
  // 均不得借此恢复 Supplier 主数据、关系或管理接口。
  'server/src/modules/sales-orders/products/sales-order-product-option.mapper.ts',
  'server/src/modules/sales-orders/sales-order-product-edit-query.service.spec.ts',
  'server/src/modules/sales-orders/sales-order-product-edit-query.service.ts',
  'server/src/modules/sales-orders/sales-order-query.service.spec.ts',
  'server/src/modules/sales-orders/sales-order-query.service.ts',
  'server/src/modules/sales-orders/sales-orders-product-options.controller.spec.ts',
  'server/test/sales-order-service.e2e-spec.ts',
  'specs/sales-order-product-editing/design.md',
  // 采购订单域继续消费 service_provider.supplier 的稳定字典值；这里精确冻结
  // 已授权的 schema、服务、API、E2E 与规格文件，禁止借此恢复 Supplier 主数据域。
  'server/prisma/migrations/20260827120000_purchase_order_domain/migration.sql',
  'server/prisma/migrations/20260904160000_purchase_order_product_mode/migration.sql',
  'server/src/infrastructure/database/purchase-order-schema.spec.ts',
  'server/src/modules/purchase-orders/dto/purchase-order-create.dto.ts',
  'server/src/modules/purchase-orders/dto/purchase-order-query-dto.spec.ts',
  'server/src/modules/purchase-orders/dto/purchase-order-query.dto.ts',
  'server/src/modules/purchase-orders/dto/purchase-order-response.dto.ts',
  // 工厂发货上下文仅返回采购单已冻结的 supplierValue 展示值；DTO、查询服务
  // 与测试仍不得引入 Supplier 主数据、关系或管理接口。
  'server/src/modules/purchase-orders/factory-shipments/purchase-order-factory-shipment-query.service.spec.ts',
  'server/src/modules/purchase-orders/factory-shipments/purchase-order-factory-shipment-query.service.ts',
  'server/src/modules/purchase-orders/factory-shipments/purchase-order-factory-shipment.dto.ts',
  'server/src/modules/purchase-orders/purchase-order-command.normalizer.spec.ts',
  'server/src/modules/purchase-orders/purchase-order-command.normalizer.ts',
  'server/src/modules/purchase-orders/purchase-order-command.service.spec.ts',
  'server/src/modules/purchase-orders/purchase-order-command.service.ts',
  'server/src/modules/purchase-orders/purchase-order-create-dependency.service.spec.ts',
  'server/src/modules/purchase-orders/purchase-order-create-dependency.service.ts',
  'server/src/modules/purchase-orders/purchase-order-create-fingerprint.spec.ts',
  'server/src/modules/purchase-orders/purchase-order-create-fingerprint.ts',
  // 审核读取当前 supplierValue 绑定以派发基础唛头；不创建供应商实体。
  'server/src/modules/purchase-orders/purchase-order-mutation.service.spec.ts',
  'server/src/modules/purchase-orders/purchase-order-mutation.service.ts',
  'server/src/modules/purchase-orders/purchase-order-query.service.spec.ts',
  'server/src/modules/purchase-orders/purchase-order-query.service.ts',
  // 采购报表只读取采购单已存 supplierValue / 自定义名称并解析历史字典标签，
  // 不新增供应商主数据、关系或管理入口。
  'server/src/modules/purchase-reports/purchase-report-query.service.spec.ts',
  'server/src/modules/purchase-reports/purchase-report-query.service.ts',
  'server/src/modules/purchase-reports/purchase-report.dto.ts',
  'server/src/modules/purchase-reports/purchase-report.logic.spec.ts',
  'server/src/modules/purchase-reports/purchase-report.logic.ts',
  'web/apps/qsmds-arco/src/locales/lang/purchase-report/en.json',
  'web/apps/qsmds-arco/src/locales/lang/purchase-report/zh-cn.json',
  'web/apps/qsmds-arco/src/locales/lang/purchase-report/zh-tw.json',
  'web/apps/qsmds-arco/src/views/operations-report/purchase-report/index.vue',
  'web/apps/qsmds-arco/src/views/operations-report/purchase-report/purchase-report.logic.ts',
  'web/apps/qsmds-arco/test/views/purchase-report.logic.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-report-page.test.ts',
  // 订单利润报表的供应商筛选只按产品/销售行既存 supplierValue 过滤并解析字典标签，
  // 不新增供应商主数据、关系或管理入口。
  'server/src/modules/order-profit-reports/order-profit-report-query.service.spec.ts',
  'server/src/modules/order-profit-reports/order-profit-report-query.service.ts',
  'server/src/modules/order-profit-reports/order-profit-report.dto.ts',
  'server/src/modules/order-profit-reports/order-profit-report.logic.spec.ts',
  'server/src/modules/order-profit-reports/order-profit-report.logic.ts',
  'web/apps/qsmds-arco/src/locales/lang/order-profit-report/en.json',
  'web/apps/qsmds-arco/src/locales/lang/order-profit-report/zh-cn.json',
  'web/apps/qsmds-arco/src/locales/lang/order-profit-report/zh-tw.json',
  'web/apps/qsmds-arco/src/views/operations-report/order-profit-report/components/OrderProfitFilterBar.vue',
  'web/apps/qsmds-arco/src/views/operations-report/order-profit-report/index.vue',
  'web/apps/qsmds-arco/src/views/operations-report/order-profit-report/order-profit-report.logic.ts',
  'web/apps/qsmds-arco/test/views/order-profit-report-page.test.ts',
  'web/apps/qsmds-arco/test/views/order-profit-report.logic.test.ts',
  'server/src/modules/purchase-orders/purchase-order-source-query.service.spec.ts',
  'server/src/modules/purchase-orders/purchase-order-source-query.service.ts',
  'server/src/modules/purchase-orders/purchase-orders.controller.spec.ts',
  'server/src/modules/purchase-orders/purchase-orders.controller.ts',
  'server/test/purchase-order-api.e2e-spec.ts',
  'server/test/purchase-order-parts.e2e-spec.ts',
  // 审核派号回归仅校验供应商字典稳定值的规则绑定，不恢复 Supplier 主数据。
  'server/test/purchase-order-review-marks.e2e-spec.ts',
  'server/test/purchase-order-product-mode-migration.e2e-spec.ts',
  'server/test/purchase-order-records.e2e-spec.ts',
  'server/test/purchase-order-schema.e2e-spec.ts',
  'server/test/purchase-order-service.e2e-spec.ts',
  'specs/order-factory-shipment/design.md',
  'specs/purchase-order-domain/design.md',
  'specs/purchase-order-domain/requirements.md',
  'specs/purchase-order-domain/tasks.md',
  'specs/purchase-order-product-mode-entry/design.md',
  'specs/purchase-order-product-mode-entry/requirements.md',
  'specs/purchase-order-product-mode-entry/tasks.md',
  'specs/status-switch-toolbar-counts/design.md',
  'specs/sales-order-add-on-purchase/design.md',
  'specs/sales-order-add-on-purchase/tasks.md',
  'scripts/browser-auth-runtime.test.mjs',
  'scripts/browser-auth/provision-admin.mjs',
  // 采购 Web 只消费 service_provider.supplier 字典值、产品 supplierValue 快照
  // 与展示标签；页面、适配层和测试不允许恢复独立 Supplier 主数据调用。
  'web/apps/qsmds-arco/src/components/business/QsFactoryShipmentModal/index.vue',
  'web/apps/qsmds-arco/src/components/business/QsFactoryShipmentModal/types.ts',
  'web/apps/qsmds-arco/src/components/business/QsOrderProductLineEditor/index.vue',
  'web/apps/qsmds-arco/src/components/business/QsOrderProductLineEditor/types.ts',
  'web/apps/qsmds-arco/src/components/business/QsPurchaseOrderDesc/index.vue',
  'web/apps/qsmds-arco/src/components/business/QsPurchaseOrderDesc/types.ts',
  'web/apps/qsmds-arco/src/components/business/QsPurchaseOrderDrawer/OrderInformation.vue',
  // 记录弹窗仅展示已授权采购响应中的供应商标签，不新增供应商主数据访问。
  'web/apps/qsmds-arco/src/views/operations/purchase-orders/purchase-order-records-modal.vue',
  'web/apps/qsmds-arco/src/components/business/QsPurchaseStartModal/README.md',
  'web/apps/qsmds-arco/src/components/business/QsPurchaseStartModal/index.vue',
  'web/apps/qsmds-arco/src/components/business/QsPurchaseStartModal/logic.ts',
  'web/apps/qsmds-arco/src/components/business/QsPurchaseStartModal/types.ts',
  'web/apps/qsmds-arco/src/locales/lang/purchase-order-desc/en.json',
  'web/apps/qsmds-arco/src/locales/lang/purchase-order-desc/zh-cn.json',
  'web/apps/qsmds-arco/src/locales/lang/purchase-order-desc/zh-tw.json',
  'web/apps/qsmds-arco/src/views/component_library/business/fixtures/purchase-order-desc.fixture.ts',
  'web/apps/qsmds-arco/src/views/operations/purchase-orders/create.vue',
  'web/apps/qsmds-arco/src/views/operations/purchase-orders/index.vue',
  // 采购取消通知与修订单详情只展示订单快照中的供应商/自定义名称，不新增 Supplier 主数据入口。
  'web/apps/qsmds-arco/src/views/operations/purchase-orders/purchase-order-cancel.logic.ts',
  'web/apps/qsmds-arco/src/views/operations/purchase-orders/purchase-order-create-review.vue',
  'web/apps/qsmds-arco/src/views/operations/purchase-orders/purchase-order-create.logic.ts',
  'web/apps/qsmds-arco/src/views/operations/purchase-orders/purchase-order-desc.logic.ts',
  'web/apps/qsmds-arco/src/views/operations/purchase-orders/purchase-order-detail-drawer.vue',
  'web/apps/qsmds-arco/src/views/operations/purchase-orders/purchase-order-list.logic.ts',
  'web/apps/qsmds-arco/src/views/operations/purchase-orders/purchase-source-sales-order-selector.vue',
  'web/apps/qsmds-arco/src/views/operations/sales-orders/index.vue',
  // 编辑弹窗调用产品编辑候选接口时原样透传既有的 supplierValue 过滤参数，
  // 不新增供应商主数据读取或维护入口。
  'web/apps/qsmds-arco/src/views/operations/sales-orders/sales-order-edit-modal.vue',
  'web/apps/qsmds-arco/src/views/component_library/business/components/FactoryShipmentModalShowcase.vue',
  'web/apps/qsmds-arco/test/api/purchase-orders.test.ts',
  'web/apps/qsmds-arco/test/browser/purchase-orders.browser.test.mjs',
  'web/apps/qsmds-arco/test/browser/sales-orders.browser.test.mjs',
  // 销售级入仓上下文与弹窗只读取采购单已保存的供应商快照与展示标签，
  // 不新增供应商主数据、增删改入口或独立查询通道。
  // 入仓服务同样只为通知渲染读取采购单既有的 customSupplierName / supplierValue。
  'server/src/modules/purchase-orders/warehouse-receipts/purchase-order-warehouse-receipt.service.ts',
  'server/src/modules/purchase-orders/warehouse-receipts/sales-order-warehouse-receipt-query.service.spec.ts',
  'server/src/modules/purchase-orders/warehouse-receipts/sales-order-warehouse-receipt-query.service.ts',
  'server/src/modules/purchase-orders/warehouse-receipts/sales-order-warehouse-receipt.dto.ts',
  'web/apps/qsmds-arco/src/views/operations/sales-orders/sales-order-warehouse-receipt-modal.vue',
  'web/apps/qsmds-arco/src/views/operations/sales-orders/sales-order-warehouse-receipt.logic.ts',
  'web/apps/qsmds-arco/test/views/sales-order-warehouse-receipt-action.test.ts',
  'web/apps/qsmds-arco/test/views/sales-order-warehouse-receipt.logic.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-order-cancel-flow.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-order-cancel.logic.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-order-create.logic.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-order-desc.logic.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-order-detail.logic.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-order-list.logic.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-order-pages.test.ts',
  'web/apps/qsmds-arco/test/views/purchase-order-source-selector.test.ts',
  'web/apps/qsmds-arco/test/views/qs-factory-shipment-modal.logic.test.ts',
  'web/apps/qsmds-arco/test/views/qs-factory-shipment-tracking.test.ts',
  'web/apps/qsmds-arco/test/views/qs-order-product-line-editor.test.ts',
  'web/apps/qsmds-arco/test/views/qs-purchase-start-modal.logic.test.ts',
  'web/apps/qsmds-arco/test/views/qs-purchase-start-modal.test.ts',
  // 订单产品选择器通过稳定 supplierValue 查询和展示现有产品；规格、组件、
  // fixture 与回归测试属于该字典消费边界，不得引入 Supplier 主数据依赖。
  'specs/order-product-line-editor/design.md',
  'specs/order-product-line-editor/requirements.md',
  'specs/order-product-line-editor/tasks.md',
  'specs/product-create/design.md',
  'specs/product-create/requirements.md',
  'specs/product-create/tasks.md',
  'specs/product-list/design.md',
  'specs/product-list/requirements.md',
  'specs/product-list/tasks.md',
  'specs/product-view-edit/design.md',
  'specs/product-view-edit/requirements.md',
  'specs/product-view-edit/tasks.md',
  // 产品别名规格只引用既有 service_provider.supplier 字典与产品供应商快照，
  // 不新增 Supplier 主数据、专用 API 或维护入口。
  'specs/product-alias-shipping-mark/design.md',
  // 运营产品库只复用既有供应商字典和产品供应商快照，不新增 Supplier 主数据。
  'server/test/product-alias.e2e-spec.ts',
  'web/apps/qsmds-arco/src/views/operations/product-library/index.vue',
  'web/apps/qsmds-arco/src/views/operations/product-library/product-library-detail-drawer.vue',
  'web/apps/qsmds-arco/src/views/operations/product-library/product-library.logic.ts',
  'web/apps/qsmds-arco/test/views/product-library.logic.test.ts',
  'web/apps/qsmds-arco/test/views/product-library-page.test.ts',
  'web/apps/qsmds-arco/src/components/business/QsProductSelector/index.vue',
  'web/apps/qsmds-arco/src/components/business/QsProductSelector/logic.ts',
  'web/apps/qsmds-arco/src/components/business/QsProductSelector/types.ts',
  'web/apps/qsmds-arco/src/views/admin/product-management/create/index.vue',
  'web/apps/qsmds-arco/src/views/admin/product-management/create/product-create.logic.ts',
  'web/apps/qsmds-arco/src/views/admin/product-management/edit/index.vue',
  'web/apps/qsmds-arco/src/views/admin/product-management/edit/product-edit.logic.ts',
  'web/apps/qsmds-arco/src/views/admin/product-management/form/product-form.logic.ts',
  'web/apps/qsmds-arco/src/views/admin/product-management/form/product-form.vue',
  'web/apps/qsmds-arco/src/views/admin/product-management/list/product-list.logic.ts',
  'web/apps/qsmds-arco/src/views/admin/product-management/list/index.vue',
  'web/apps/qsmds-arco/src/views/admin/product-management/list/product-detail-drawer.vue',
  'web/apps/qsmds-arco/src/views/component_library/business/fixtures/order-product.fixture.ts',
  'web/apps/qsmds-arco/test/api/products.test.ts',
  'web/apps/qsmds-arco/test/api/sales-orders.test.ts',
  'web/apps/qsmds-arco/test/browser/management.browser.test.mjs',
  'web/apps/qsmds-arco/test/views/product-batch-images.logic.test.ts',
  'web/apps/qsmds-arco/test/views/product-create-page.test.ts',
  'web/apps/qsmds-arco/test/views/product-create.logic.test.ts',
  'web/apps/qsmds-arco/test/views/product-edit.logic.test.ts',
  'web/apps/qsmds-arco/test/views/product-list.logic.test.ts',
  'web/apps/qsmds-arco/test/views/product-list.test.ts',
  'web/apps/qsmds-arco/test/views/product-view-edit-page.test.ts',
  'web/apps/qsmds-arco/test/views/qs-order-product-line-editor.logic.test.ts',
  'web/apps/qsmds-arco/test/views/qs-product-selector.logic.test.ts',
  'web/apps/qsmds-arco/test/views/qs-product-selector.test.ts',
  'web/openapi/openapi.json',
  'specs/supplier-dictionary-migration/design.md',
  'specs/supplier-dictionary-migration/requirements.md',
  'specs/supplier-dictionary-migration/tasks.md',
  'specs/supplier-management/design.md',
  'specs/supplier-management/requirements.md',
  'specs/supplier-management/tasks.md',
  // 上线 seed 只按已批准边界写入字典稳定值与既有绑定表：供应商是
  // `service_provider.supplier` 的字典条目，唛头绑定写 supplier_value 主键，
  // 不新增 Supplier 主数据、表、权限或查询入口。
  'server/src/cli/seed/seed.dataset.ts',
  'server/src/cli/seed/seed.service.ts',
  'server/test/seed.e2e-spec.ts',
  // 产品批量导入/导出命令按供应商字典稳定值同步产品目录；不恢复 Supplier 主数据。
  'server/src/commands/product-catalog.manifest.spec.ts',
  'server/src/commands/product-catalog.manifest.ts',
  'server/src/commands/product-export.service.spec.ts',
  'server/src/commands/product-export.service.ts',
  'server/src/commands/product-export.ts',
  'server/src/commands/product-import.catalog.spec.ts',
  'server/src/commands/product-import.service.spec.ts',
  'server/src/commands/product-import.service.ts',
  // 生产清理执行清单只引用既有 products/字典字段做基线与校验，不新增 Supplier 主数据。
  'deploy/ops/production-data-reset/README.md',
  'deploy/ops/production-data-reset/20-verify.sql',
  // 时区修正只按历史表名修正 supplier_shipping_mark_rule_bindings 的时间列，
  // 不新增 Supplier 主数据、表、权限或查询入口。
  'deploy/ops/timezone-correction/10-correct.sql',
  'deploy/ops/timezone-correction/README.md',
  // 对账详情按明细行展示装柜行匹配到的采购/销售来源：只读订单快照、金额与
  // 供应商字典标签，不新增供应商主数据入口，也不放开采采购/销售的写操作。
  'server/src/modules/slh-reconciliation-batches/slh-reconciliation-batch-query.service.ts',
  'server/src/modules/slh-reconciliation-batches/slh-reconciliation-batch.dto.ts',
  'server/src/modules/slh-reconciliation-batches/slh-reconciliation-batch.serializer.ts',
  'server/test/slh-reconciliation-batch.e2e-spec.ts',
  'web/apps/qsmds-arco/src/locales/lang/workbench/zh-cn.json',
  'web/apps/qsmds-arco/src/locales/lang/workbench/zh-tw.json',
  'web/apps/qsmds-arco/src/locales/lang/workbench/en.json',
  'web/apps/qsmds-arco/src/views/workbenches/slh-reconciliation/detail.logic.ts',
  'web/apps/qsmds-arco/test/views/slh-reconciliation.test.ts',
  // 产品目录继续使用 `service_provider.supplier` 字典稳定值表达产品归属；
  // 分类/产品头是独立业务目录，不新增 Supplier 主数据表、权限或维护入口。
  'server/prisma/migrations/20261018110000_product_taxonomy_catalog/migration.sql',
  'server/prisma/migrations/20261018111000_product_status_remove_draft/migration.sql',
  // 产品 sort_order 迁移只按 supplier_value 作用域回填分类/产品排序，不恢复 Supplier 主数据。
  'server/prisma/migrations/20261018131000_product_sort_order/migration.sql',
  'server/src/modules/products/dto/product-taxonomy.dto.ts',
  'server/src/modules/products/product-option-category-facets.ts',
  'server/src/modules/products/product-taxonomy.controller.ts',
  'server/src/modules/products/product-taxonomy.service.spec.ts',
  'server/src/modules/products/product-taxonomy.service.ts',
  'server/test/media-schema.e2e-spec.ts',
  'server/test/product-media-api.e2e-spec.ts',
  'server/test/product-media-cutover.e2e-spec.ts',
  'server/test/product-media-e2e-harness.ts',
  'server/test/product-media-service.e2e-spec.ts',
  'server/test/sales-order-product-edit-api.e2e-spec.ts',
  'specs/product-catalog-hierarchy/design.md',
  'specs/product-catalog-hierarchy/implementation.md',
  'specs/product-catalog-hierarchy/prototype.html',
  'specs/product-catalog-hierarchy/requirements.md',
  'web/apps/qsmds-arco/src/components/business/QsOrderProductLineEditor/logic.ts',
  'web/apps/qsmds-arco/src/components/business/QsSalesOrderProductsEditorModal/logic.ts',
  'web/apps/qsmds-arco/src/components/business/QsSalesOrderProductsEditorModal/types.ts',
  'web/apps/qsmds-arco/src/views/admin/product-management/categories/index.vue',
  'web/apps/qsmds-arco/src/views/component_library/business/components/SalesOrderProductsEditorModalShowcase.vue',
  'web/apps/qsmds-arco/test/api/product-taxonomies.test.ts',
  'web/apps/qsmds-arco/test/views/product-categories.test.ts',
  'web/apps/qsmds-arco/test/views/qs-sales-order-products-editor-modal.logic.test.ts',
  // 资金流水来源投影只保存来源描述中的供应商名称快照，用于展示与关键词检索；
  // 不新增 Supplier 主数据、关系、查询入口或写操作。
  'server/prisma/migrations/20261101140000_fund_posting_batch_sources/migration.sql',
  'server/src/modules/fund-accounts/application/fund-posting.persistence.spec.ts',
  'server/src/modules/fund-accounts/application/fund-posting.persistence.ts',
  'server/src/modules/fund-accounts/application/fund-reversal.persistence.ts',
  'server/src/modules/fund-accounts/application/fund-source-backfill.service.ts',
  'server/src/modules/fund-accounts/application/fund-source-snapshot.ts',
  'server/src/modules/fund-accounts/application/fund-transaction-query.service.spec.ts',
  'server/src/modules/fund-accounts/application/fund-transaction-query.service.ts',
  'server/src/modules/fund-accounts/application/fund-transaction.contract.ts',
  'server/src/modules/fund-accounts/dto/fund-transaction.dto.ts',
  'web/apps/qsmds-arco/src/locales/lang/personal-finance-ledger/en.json',
  'web/apps/qsmds-arco/src/locales/lang/personal-finance-ledger/zh-cn.json',
  'web/apps/qsmds-arco/src/locales/lang/personal-finance-ledger/zh-tw.json',
  'web/apps/qsmds-arco/src/views/admin/fund-account-management/transactions/fund-batch-detail-drawer.vue',
  'web/apps/qsmds-arco/src/views/admin/fund-account-management/transactions/fund-transaction-table.vue',
  'web/apps/qsmds-arco/src/views/operations/personal-finance/fund-accounts/fund-transaction-detail-modal.vue',
  'web/apps/qsmds-arco/src/views/operations/personal-finance/fund-accounts/index.vue',
  'web/apps/qsmds-arco/test/views/personal-finance-ledger.test.ts',
  // 采购第二步核价单只读取既有供应商字典与产品供应商快照，不新增 Supplier
  // 主数据、维护入口或持久化结构；服务端与前端测试属于同一只读展示边界。
  'server/src/modules/purchase-orders/price-quotation-sheet/price-quotation-sheet.controller.spec.ts',
  'server/src/modules/purchase-orders/price-quotation-sheet/price-quotation-sheet.controller.ts',
  'server/src/modules/purchase-orders/price-quotation-sheet/price-quotation-sheet.dto.ts',
  'server/src/modules/purchase-orders/price-quotation-sheet/price-quotation-sheet.normalizer.spec.ts',
  'server/src/modules/purchase-orders/price-quotation-sheet/price-quotation-sheet.normalizer.ts',
  'server/src/modules/purchase-orders/price-quotation-sheet/price-quotation-sheet-renderer.spec.ts',
  'server/src/modules/purchase-orders/price-quotation-sheet/price-quotation-sheet-renderer.ts',
  'server/src/modules/purchase-orders/price-quotation-sheet/price-quotation-sheet.service.spec.ts',
  'server/src/modules/purchase-orders/price-quotation-sheet/price-quotation-sheet.service.ts',
  'server/src/modules/purchase-orders/price-quotation-sheet/price-quotation-sheet.snapshot.ts',
  'web/apps/qsmds-arco/test/views/price-quotation-sheet.logic.test.ts',
  'web/apps/qsmds-arco/test/views/use-price-quotation-sheet.test.ts',
  // 海快发运弹窗只展示采购单已冻结的供应商名称；不新增供应商主数据、
  // 维护入口、关系或持久化结构。
  'web/apps/qsmds-arco/src/locales/lang/sea-express/zh-cn.json',
  'web/apps/qsmds-arco/src/views/workbenches/sea-express/dispatch-modal.vue',
  'web/apps/qsmds-arco/test/views/sea-express-dispatch-modal.test.ts',
].sort())

const currentGlobalDocuments = Object.freeze([
  '发布与版本管理.md',
  '发布与部署流程.md',
  '开发工作流.md',
  '生产部署与Gate OPS检查清单.md',
  '用户认证与权限体系设计.md',
  '腾讯云Docker部署手册.md',
  '项目工程组织方案.md',
])

const archiveTasks = new Map([
  [
    '项目工程组织方案分阶段落地',
    Object.freeze([
      '归档说明.md',
      '阶段一根级治理实施计划.md',
      '阶段二Web边界整理实施计划.md',
      '阶段三Server初始化实施计划.md',
      '阶段四接口契约实施计划.md',
      '阶段四接口契约设计.md',
      '阶段五CI与发布实施计划.md',
      '阶段五CI与发布设计.md',
    ]),
  ],
  [
    '服务器发布打包故障修复',
    Object.freeze([
      '归档说明.md',
      '服务器发布归档硬链接根因修复实施计划.md',
      '服务器发布归档硬链接根因修复设计.md',
      '服务器发布打包故障诊断与CI复现实施计划.md',
      '服务器发布打包故障诊断与修复设计.md',
    ]),
  ],
  [
    '文档体系收口与归档整理',
    Object.freeze([
      '归档说明.md',
      '文档体系收口与归档整理实施计划.md',
      '文档体系收口与归档整理设计.md',
    ]),
  ],
  [
    'Fantastic-admin与Arco文档本地化',
    Object.freeze([
      '归档说明.md',
      'Fantastic-admin与Arco文档本地化实施计划.md',
      'Fantastic-admin与Arco文档本地化设计.md',
    ]),
  ],
  [
    '腾讯云1Panel部署方案',
    Object.freeze([
      '归档说明.md',
      '腾讯云1Panel部署手册.md',
    ]),
  ],
  [
    '用户认证与权限体系落地',
    Object.freeze([
      '归档说明.md',
      '任务.md',
      '前端设计规格.md',
    ]),
  ],
])

function fromRoot(...segments) {
  return path.join(repositoryRoot, ...segments)
}

async function exists(...segments) {
  try {
    await lstat(fromRoot(...segments))
    return true
  } catch (error) {
    if (error?.code === 'ENOENT') {
      return false
    }
    throw error
  }
}

// 精确目录契约同时编码名称和实体类型；symlink 或其他特殊条目不会被过滤掉，
// 而是作为 unexpected kind 触发 deepEqual 失败。
async function directoryEntryKinds(relativeDirectory) {
  const entries = await readdir(fromRoot(relativeDirectory), {
    withFileTypes: true,
  })
  return entries.map(entry => {
    if (entry.isFile()) return `file:${entry.name}`
    if (entry.isDirectory()) return `directory:${entry.name}`
    if (entry.isSymbolicLink()) return `symlink:${entry.name}`
    return `other:${entry.name}`
  }).sort()
}

function expectedDirectoryEntryKinds({ directories = [], files = [] }) {
  return [
    ...directories.map(name => `directory:${name}`),
    ...files.map(name => `file:${name}`),
  ].sort()
}

// docs 树只允许真实文件和目录；任何 symlink 或特殊条目都直接失败，避免扫描器
// 因 Dirent.isFile/isDirectory 均为 false 而静默跳过。
async function markdownFilesUnder(relativeDirectory) {
  const entries = await readdir(fromRoot(relativeDirectory), {
    withFileTypes: true,
  })
  const files = []
  for (const entry of entries) {
    const relativePath = path.join(relativeDirectory, entry.name)
    if (entry.isDirectory()) {
      files.push(...await markdownFilesUnder(relativePath))
    } else if (entry.isFile() && entry.name.endsWith('.md')) {
      files.push(relativePath)
    } else if (!entry.isFile()) {
      assert.fail(`docs 树不得包含 symlink 或特殊条目：${relativePath}`)
    }
  }
  return files.sort()
}

function isEscapedMarkdownCharacter(document, index) {
  let backslashCount = 0
  for (let cursor = index - 1; cursor >= 0 && document[cursor] === '\\'; cursor -= 1) {
    backslashCount += 1
  }
  return backslashCount % 2 === 1
}

function backtickRunLength(document, start) {
  let end = start
  while (document[end] === '`') end += 1
  return end - start
}

function nextUnescapedBacktick(document, start) {
  let cursor = start
  while (cursor < document.length) {
    const candidate = document.indexOf('`', cursor)
    if (candidate === -1) return -1
    if (!isEscapedMarkdownCharacter(document, candidate)) return candidate
    cursor = candidate + 1
  }
  return -1
}

// code span 只能由长度完全相同的 backtick run 闭合。被遮蔽区域保留换行，
// 避免删除代码后把原本分离的 Markdown 片段拼成一个虚假的链接。
function maskMarkdownCodeSpans(document) {
  let result = ''
  let cursor = 0
  while (cursor < document.length) {
    const openingStart = nextUnescapedBacktick(document, cursor)
    if (openingStart === -1) return result + document.slice(cursor)

    const openingLength = backtickRunLength(document, openingStart)
    let closingStart = nextUnescapedBacktick(
      document,
      openingStart + openingLength,
    )
    while (
      closingStart !== -1 &&
      backtickRunLength(document, closingStart) !== openingLength
    ) {
      closingStart = nextUnescapedBacktick(
        document,
        closingStart + backtickRunLength(document, closingStart),
      )
    }

    if (closingStart === -1) {
      const openingEnd = openingStart + openingLength
      result += document.slice(cursor, openingEnd)
      cursor = openingEnd
      continue
    }

    const closingEnd = closingStart + openingLength
    result += document.slice(cursor, openingStart)
    result += document.slice(openingStart, closingEnd).replace(/[^\n]/gu, ' ')
    cursor = closingEnd
  }
  return result
}

function openingMarkdownFence(line) {
  const match = line.match(/^ {0,3}(`{3,}|~{3,})/u)
  if (!match) return undefined
  return { marker: match[1][0], length: match[1].length }
}

function closesMarkdownFence(line, activeFence) {
  const match = line.match(/^ {0,3}(`+|~+)[ \t]*\r?$/u)
  return Boolean(
    match &&
      match[1][0] === activeFence.marker &&
      match[1].length >= activeFence.length,
  )
}

// 计划文档会在 fenced/inline code 中展示待写入的链接示例；这些技术示例不是
// 当前文档导航。Fence 只允许 0-3 个前导空格，且关闭标记必须同类、足够长、
// 尾部仅含空白；四空格缩进 marker 是代码文本，不能跨行开启 fence/code span。
function markdownOutsideFencedCode(document) {
  let activeFence
  const outsideFences = document
    .split('\n')
    .map(line => {
      if (activeFence !== undefined) {
        if (closesMarkdownFence(line, activeFence)) activeFence = undefined
        return ''
      }

      const openingFence = openingMarkdownFence(line)
      if (openingFence !== undefined) {
        activeFence = openingFence
        return ''
      }
      if (/^ {4,}(?:`{3,}|~{3,})/u.test(line)) return ''
      return line
    })
    .join('\n')

  return maskMarkdownCodeSpans(outsideFences)
}

// 归档提示必须紧跟一级标题；只读取开头的同一个 block，避免正文、代码示例
// 或测试代码中的同名字符串让缺失的真实提示产生 false-positive。
function leadingArchiveNotice(document) {
  const lines = document.replaceAll('\r\n', '\n').split('\n')
  assert.match(lines[0] ?? '', /^#\s+\S/u)
  let index = 1
  while (lines[index] === '') index += 1
  assert.equal(lines[index], '> [!IMPORTANT]')
  const notice = []
  while (lines[index]?.startsWith('>')) {
    notice.push(lines[index])
    index += 1
  }
  return notice.join('\n')
}

function readBracketedMarkdown(document, start) {
  if (document[start] !== '[') return undefined
  let depth = 1
  let cursor = start + 1
  while (cursor < document.length) {
    if (document[cursor] === '\\' && cursor + 1 < document.length) {
      cursor += 2
      continue
    }
    if (document[cursor] === '[') depth += 1
    if (document[cursor] === ']') {
      depth -= 1
      if (depth === 0) {
        return {
          content: document.slice(start + 1, cursor),
          end: cursor + 1,
        }
      }
    }
    cursor += 1
  }
  return undefined
}

function unescapeMarkdownPunctuation(value) {
  let result = ''
  let cursor = 0
  while (cursor < value.length) {
    const nextCharacter = value[cursor + 1]
    if (
      value[cursor] === '\\' &&
      nextCharacter !== undefined &&
      /[!-/:-@[-`{-~]/u.test(nextCharacter)
    ) {
      result += nextCharacter
      cursor += 2
      continue
    }
    result += value[cursor]
    cursor += 1
  }
  return result
}

function skipMarkdownWhitespace(document, start) {
  let cursor = start
  while (/[ \t\r\n]/u.test(document[cursor] ?? '')) cursor += 1
  return cursor
}

function inlineLinkEndAfterTarget(document, start) {
  const cursor = skipMarkdownWhitespace(document, start)
  return document[cursor] === ')' ? cursor + 1 : undefined
}

function readInlineMarkdownTarget(document, openingParenthesis) {
  let cursor = skipMarkdownWhitespace(document, openingParenthesis + 1)
  if (document[cursor] === ')') return { target: '', end: cursor + 1 }

  if (document[cursor] === '<') {
    const targetStart = cursor + 1
    cursor = targetStart
    while (cursor < document.length) {
      if (document[cursor] === '\\' && cursor + 1 < document.length) {
        cursor += 2
        continue
      }
      if (document[cursor] === '\n' || document[cursor] === '\r') return undefined
      if (document[cursor] === '>') {
        const end = inlineLinkEndAfterTarget(document, cursor + 1)
        if (end === undefined) return undefined
        return {
          target: unescapeMarkdownPunctuation(
            document.slice(targetStart, cursor),
          ),
          end,
        }
      }
      cursor += 1
    }
    return undefined
  }

  const targetStart = cursor
  let depth = 0
  while (cursor < document.length) {
    if (document[cursor] === '\\' && cursor + 1 < document.length) {
      cursor += 2
      continue
    }
    if (document[cursor] === '(') {
      depth += 1
      cursor += 1
      continue
    }
    if (document[cursor] === ')') {
      if (depth > 0) {
        depth -= 1
        cursor += 1
        continue
      }
      return {
        target: unescapeMarkdownPunctuation(
          document.slice(targetStart, cursor),
        ),
        end: cursor + 1,
      }
    }
    if (/[ \t\r\n]/u.test(document[cursor]) && depth === 0) {
      const end = inlineLinkEndAfterTarget(document, cursor)
      if (end === undefined) return undefined
      return {
        target: unescapeMarkdownPunctuation(
          document.slice(targetStart, cursor),
        ),
        end,
      }
    }
    cursor += 1
  }
  return undefined
}

function readReferenceDefinitionTarget(line, start) {
  let cursor = skipMarkdownWhitespace(line, start)
  if (line[cursor] === '<') {
    const targetStart = cursor + 1
    cursor = targetStart
    while (cursor < line.length) {
      if (line[cursor] === '\\' && cursor + 1 < line.length) {
        cursor += 2
        continue
      }
      if (line[cursor] === '>') {
        return unescapeMarkdownPunctuation(line.slice(targetStart, cursor))
      }
      cursor += 1
    }
    return undefined
  }

  const targetStart = cursor
  let depth = 0
  while (cursor < line.length && !(/[ \t\r]/u.test(line[cursor]) && depth === 0)) {
    if (line[cursor] === '\\' && cursor + 1 < line.length) {
      cursor += 2
      continue
    }
    if (line[cursor] === '(') depth += 1
    if (line[cursor] === ')') {
      if (depth === 0) return undefined
      depth -= 1
    }
    cursor += 1
  }
  if (cursor === targetStart || depth !== 0) return undefined
  return unescapeMarkdownPunctuation(line.slice(targetStart, cursor))
}

function normalizeReferenceLabel(label) {
  return unescapeMarkdownPunctuation(label)
    .trim()
    .replace(/\s+/gu, ' ')
    .toLowerCase()
}

function markdownReferenceDefinitions(document) {
  const definitions = new Map()
  for (const line of document.split('\n')) {
    const indent = line.match(/^ {0,3}/u)?.[0].length ?? 0
    const label = readBracketedMarkdown(line, indent)
    if (!label || line[label.end] !== ':') continue
    const target = readReferenceDefinitionTarget(line, label.end + 1)
    const normalizedLabel = normalizeReferenceLabel(label.content)
    if (
      target !== undefined &&
      normalizedLabel !== '' &&
      !definitions.has(normalizedLabel)
    ) {
      definitions.set(normalizedLabel, target)
    }
  }
  return definitions
}

// 这里只解析治理检查需要的 inline/full-reference 链接，不尝试实现完整 renderer。
// 有限状态扫描器负责 bracket/parenthesis 平衡与反斜杠 escape，避免正则截断 target。
function localMarkdownLinks(document) {
  const visibleMarkdown = markdownOutsideFencedCode(document)
  const referenceDefinitions = markdownReferenceDefinitions(visibleMarkdown)
  const targets = []
  let cursor = 0
  while (cursor < visibleMarkdown.length) {
    if (
      visibleMarkdown[cursor] !== '[' ||
      isEscapedMarkdownCharacter(visibleMarkdown, cursor)
    ) {
      cursor += 1
      continue
    }

    const label = readBracketedMarkdown(visibleMarkdown, cursor)
    if (!label) {
      cursor += 1
      continue
    }

    const imageMarker = cursor - 1
    const isImage =
      visibleMarkdown[imageMarker] === '!' &&
      !isEscapedMarkdownCharacter(visibleMarkdown, imageMarker)
    let parsedLink
    if (visibleMarkdown[label.end] === '(') {
      parsedLink = readInlineMarkdownTarget(visibleMarkdown, label.end)
    } else if (visibleMarkdown[label.end] === '[') {
      const reference = readBracketedMarkdown(visibleMarkdown, label.end)
      if (reference) {
        const referenceLabel = normalizeReferenceLabel(
          reference.content === '' ? label.content : reference.content,
        )
        const target = referenceDefinitions.get(referenceLabel)
        if (target !== undefined) parsedLink = { target, end: reference.end }
      }
    }

    if (parsedLink) {
      if (!isImage && parsedLink.target !== '') targets.push(parsedLink.target)
      cursor = parsedLink.end
      continue
    }
    cursor = label.end
  }

  return targets.filter(
    target => !/^(?:[a-z][a-z\d+.-]*:|#|\/)/iu.test(target),
  )
}

// 所有本地目标必须保持在仓库根内；即使链接目标当前存在，也不能允许 ../ 逃逸。
function resolveLocalMarkdownLink(sourceRelativePath, target) {
  const decodedPath = decodeURIComponent(target.split(/[?#]/u)[0])
  const targetRelativePath = path.normalize(
    path.join(path.dirname(sourceRelativePath), decodedPath),
  )
  const containment = path.relative(repositoryRoot, fromRoot(targetRelativePath))
  assert.ok(
    containment !== '..' &&
      !containment.startsWith(`..${path.sep}`) &&
      !path.isAbsolute(containment),
    `Markdown 链接不得逃逸仓库：${sourceRelativePath} -> ${target}`,
  )
  return targetRelativePath
}

// lstat 每一级路径，既拒绝链接目标本身是 symlink，也拒绝通过 symlink 父目录
// 间接逃逸；普通文件或目录才是可接受的本地 Markdown 目标。
async function safeLocalMarkdownTargetExists(relativePath) {
  const segments = relativePath.split(path.sep).filter(segment => segment !== '')
  let currentPath = repositoryRoot
  try {
    for (const [index, segment] of segments.entries()) {
      currentPath = path.join(currentPath, segment)
      const stats = await lstat(currentPath)
      if (stats.isSymbolicLink()) return false
      if (index < segments.length - 1 && !stats.isDirectory()) return false
      if (index === segments.length - 1) {
        return stats.isFile() || stats.isDirectory()
      }
    }
    return false
  } catch (error) {
    if (error?.code === 'ENOENT' || error?.code === 'ENOTDIR') return false
    throw error
  }
}

async function assertRegularFile(relativePath) {
  const fileStats = await lstat(fromRoot(relativePath))
  assert.equal(fileStats.isFile(), true, `治理路径必须是实际文件：${relativePath}`)
}

function markdownSection(document, heading) {
  const sectionStart = document.indexOf(`${heading}\n`)
  assert.notEqual(sectionStart, -1, `文档必须包含章节：${heading}`)

  const contentStart = sectionStart + heading.length + 1
  const remainingDocument = document.slice(contentStart)
  const nextSectionOffset = remainingDocument.search(/^## /m)

  return nextSectionOffset === -1
    ? remainingDocument
    : remainingDocument.slice(0, nextSectionOffset)
}

function assertBashCodeLine(section, expectedLine) {
  const bashBlocks = [...section.matchAll(/```bash\n([\s\S]*?)\n```/g)].map(
    match => match[1],
  )
  const hasExactLine = bashBlocks.some(block =>
    block.split('\n').includes(expectedLine),
  )

  assert.equal(hasExactLine, true, `bash 代码块缺少独立命令：${expectedLine}`)
}

// `git grep --untracked` 同时读取 tracked 工作树内容和未被 ignore 的待纳入文件；
// NUL 分隔关闭 Git 的路径转义，确保中文路径和空格不会改变白名单比较结果。
function gitGrepPaths({
  root = repositoryRoot,
  pattern,
  pathspecs = ['.'],
  ignoreCase = false,
}) {
  const result = spawnSync(
    'git',
    [
      '-c',
      'core.quotepath=false',
      'grep',
      '--untracked',
      '-I',
      '-l',
      '-z',
      '-E',
      ...(ignoreCase ? ['-i'] : []),
      pattern,
      '--',
      ...pathspecs,
    ],
    { cwd: root, encoding: 'utf8' },
  )

  assert.equal(result.error, undefined, '无法执行 Git 残留扫描')
  assert.ok(
    result.status === 0 || result.status === 1,
    `Git 残留扫描异常退出：${result.status ?? 'unknown'}`,
  )
  if (result.status === 1) return []
  return result.stdout
    .split('\0')
    .filter(Boolean)
    .map(relativePath => relativePath.replace(/^\.\//u, ''))
    .sort()
}

function runFixtureGit(root, args) {
  const result = spawnSync('git', args, {
    cwd: root,
    encoding: 'utf8',
  })

  assert.equal(result.error, undefined, '无法执行临时 Git fixture 命令')
  assert.equal(
    result.status,
    0,
    `临时 Git fixture 命令失败：git ${args.join(' ')}\n${result.stderr}`,
  )
}

function assertSupplierResidueBoundary({
  root = repositoryRoot,
  allowlist = supplierResidueAllowlist,
}) {
  assert.deepEqual(
    gitGrepPaths({
      root,
      pattern: supplierResiduePattern,
      ignoreCase: true,
    }),
    [...allowlist].sort(),
  )
}

function checkIgnore(relativePath) {
  // 明确固定 Git 的工作目录，使忽略规则回归测试不依赖调用测试时所在的 cwd。
  const result = spawnSync(
    'git',
    ['check-ignore', '-q', '--no-index', '--', relativePath],
    { cwd: repositoryRoot, encoding: 'utf8' },
  )

  assert.equal(result.error, undefined, `无法执行 git check-ignore：${relativePath}`)
  assert.ok(
    result.status === 0 || result.status === 1,
    `git check-ignore 异常退出：${relativePath}\n${result.stderr}`,
  )
  return result.status
}

test('Markdown code 过滤遵循 fence 与 code span 边界', async t => {
  const scenarios = [
    {
      name: '双反引号 code span 不产生真实链接',
      document: '``[示例](missing.md)``\n[当前文档](visible.md)',
      expectedTargets: ['visible.md'],
    },
    {
      name: '四反引号 fence 内的三反引号不会提前关闭 fence',
      document: [
        '````markdown',
        '[示例一](missing-one.md)',
        '```',
        '[示例二](missing-two.md)',
        '````',
        '[当前文档](visible.md)',
      ].join('\n'),
      expectedTargets: ['visible.md'],
    },
    {
      name: '四空格缩进 marker 不会开启 fence',
      document: [
        '    ```markdown',
        '[当前文档](visible.md)',
        '    ```',
      ].join('\n'),
      expectedTargets: ['visible.md'],
    },
  ]

  for (const scenario of scenarios) {
    await t.test(scenario.name, () => {
      assert.deepEqual(localMarkdownLinks(scenario.document), scenario.expectedTargets)
    })
  }
})

test('Markdown link parser 解析治理所需链接语法', async t => {
  const scenarios = [
    {
      name: '嵌套 label',
      document: '[outer [inner]](missing.md)',
      expectedTargets: ['missing.md'],
    },
    {
      name: 'target 中的平衡括号',
      document: '[x](docs/foo(bar).md)',
      expectedTargets: ['docs/foo(bar).md'],
    },
    {
      name: 'reference-style link',
      document: '[guide][ref]\n\n[ref]: ./guide.md',
      expectedTargets: ['./guide.md'],
    },
    {
      name: 'reference label 忽略首尾空白、连续空白与大小写',
      document: '[guide][  ReF   Label ]\n\n[ref label]: ./guide.md',
      expectedTargets: ['./guide.md'],
    },
    {
      name: '转义 bracket 与 target 括号',
      document: '[escaped \\[label\\]](docs/foo\\(bar\\).md)',
      expectedTargets: ['docs/foo(bar).md'],
    },
    {
      name: 'image 不作为文档链接',
      document: '![image](image.png)',
      expectedTargets: [],
    },
    {
      name: 'angle target 保留空格',
      document: '[guide](<docs/guide file.md>)',
      expectedTargets: ['docs/guide file.md'],
    },
    {
      name: 'scheme、anchor 与 absolute target 被过滤',
      document: [
        '[web](https://example.com)',
        '[anchor](#section)',
        '[absolute](/docs/guide.md)',
      ].join('\n'),
      expectedTargets: [],
    },
  ]

  for (const scenario of scenarios) {
    await t.test(scenario.name, () => {
      assert.deepEqual(localMarkdownLinks(scenario.document), scenario.expectedTargets)
    })
  }
})

test('索引链接计数只使用 code 之外的真实 target', () => {
  const index = [
    '[工程归档](./工程归档/归档索引.md)',
    '``[inline 示例](./工程归档/归档索引.md)``',
    '```markdown',
    '[fenced 示例](./工程归档/虚构任务/归档说明.md)',
    '```',
  ].join('\n')
  const targets = localMarkdownLinks(index)

  assert.equal(
    targets.filter(target => target === './工程归档/归档索引.md').length,
    1,
  )
  assert.equal(
    targets.filter(target => /^\.\/工程归档\/[^/]+\/归档说明\.md$/u.test(target)).length,
    0,
  )
})

test('根 package 保持无依赖且不是 workspace', async () => {
  const manifest = JSON.parse(await readFile(fromRoot('package.json'), 'utf8'))

  assert.equal(manifest.name, 'qianshu-dms')
  // 根 manifest 是会随正式发布推进的产品版本真相源；治理测试只冻结严格稳定
  // SemVer 格式，避免合法版本升级因为测试硬编码旧值而无意义地破坏 CI。
  assert.match(
    manifest.version,
    /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/u,
    '根产品 version 必须是无前导零、prerelease 或 build metadata 的稳定 SemVer',
  )
  assert.equal(manifest.private, true)
  assert.equal(manifest.packageManager, 'pnpm@11.9.0')
  assert.equal(manifest.engines.node, '^24.15.0')
  assert.equal('workspaces' in manifest, false)
  assert.equal('dependencies' in manifest, false)
  assert.equal('devDependencies' in manifest, false)
  assert.deepEqual(manifest.scripts, {
    bootstrap: 'node ./scripts/bootstrap.mjs',
    'cleanup:root': 'node ./scripts/root-artifact-cleaner.mjs',
    dev: 'node ./scripts/dev.mjs',
    'dev:server': 'node ./scripts/dev.mjs server',
    'dev:web': 'node ./scripts/dev.mjs web',
    'contract:sync': 'node ./scripts/contract-sync.mjs',
    'contract:check': 'node ./scripts/contract-check.mjs',
    'ios:contract:sync': 'node ./ios/Scripts/sync-contract.mjs',
    'ios:contract:check': 'node ./ios/Scripts/check-contract.mjs',
    'ci:server-e2e': 'node ./scripts/ci-postgres.mjs -- node ./scripts/ci-server-e2e.mjs',
    'ci:browser-auth-e2e': 'node ./scripts/ci-postgres.mjs -- node ./scripts/ci-browser-auth-e2e.mjs',
    'ci:browser-dictionaries-e2e': 'node ./scripts/ci-postgres.mjs -- node ./scripts/ci-browser-dictionaries-e2e.mjs',
    'ci:browser-fund-accounts-e2e': 'node ./scripts/ci-postgres.mjs -- node ./scripts/ci-browser-fund-accounts-e2e.mjs',
    'ci:browser-numbering-e2e': 'node ./scripts/ci-postgres.mjs -- node ./scripts/ci-browser-numbering-e2e.mjs',
    'ci:browser-regions-e2e': 'node ./scripts/ci-postgres.mjs -- node ./scripts/ci-browser-regions-e2e.mjs',
    'ci:contract': 'node ./scripts/ci-contract-baseline.mjs',
    'release:check': 'node ./scripts/release-version.mjs',
    'release:package:web': 'node ./scripts/release-package.mjs web',
    'release:package:server': 'node ./scripts/release-package.mjs server',
    'release:smoke:server': 'node ./scripts/ci-postgres.mjs -- node ./scripts/release-package.mjs smoke-server',
    'release:images': 'node ./scripts/release-images.mjs',
    'release:manifest': 'node ./scripts/release-manifest.mjs',
    'release:publish': 'node ./scripts/release-github.mjs',
    'test:root': 'node --test ./scripts/*.test.mjs',
    check: 'node ./scripts/check.mjs',
    'check:server': 'pnpm -C server check',
    'check:web': 'pnpm -C web check',
    build: 'pnpm -C server build && pnpm -C web build',
    'build:server': 'pnpm -C server build',
    'build:web': 'pnpm -C web build',
  })
})

test('供应商残留只允许出现在冻结审计文件集合', () => {
  assertSupplierResidueBoundary({})
})

test('供应商残留门禁读取工作树与未忽略文件并允许冻结历史证据', async () => {
  const fixtureRoot = await mkdtemp(
    path.join(tmpdir(), 'qianshu-supplier-residue-'),
  )

  try {
    runFixtureGit(fixtureRoot, ['init', '--quiet'])
    await writeFile(
      path.join(fixtureRoot, '.gitignore'),
      'ignored-*\n',
      'utf8',
    )
    await writeFile(
      path.join(fixtureRoot, 'history.sql'),
      '-- Supplier retirement audit evidence\n',
      'utf8',
    )
    await writeFile(
      path.join(fixtureRoot, 'runtime.ts'),
      'export const active = true\n',
      'utf8',
    )
    runFixtureGit(fixtureRoot, ['add', '.gitignore', 'history.sql', 'runtime.ts'])

    // 已暂存文件随后发生的工作树修改也必须被识别，不能只检查 Git index。
    await writeFile(
      path.join(fixtureRoot, 'runtime.ts'),
      'export const supplierRuntime = true\n',
      'utf8',
    )
    await writeFile(
      path.join(fixtureRoot, 'new-feature.ts'),
      'export const serviceProviderRuntime = true\n',
      'utf8',
    )
    await writeFile(
      path.join(fixtureRoot, 'ignored-residue.txt'),
      'Supplier ignored by repository policy\n',
      'utf8',
    )

    assert.deepEqual(
      gitGrepPaths({
        root: fixtureRoot,
        pattern: supplierResiduePattern,
        ignoreCase: true,
      }),
      ['history.sql', 'new-feature.ts', 'runtime.ts'],
    )
    assert.throws(
      () => assertSupplierResidueBoundary({
        root: fixtureRoot,
        allowlist: ['history.sql'],
      }),
      { name: 'AssertionError' },
    )

    // 清除两个运行时残留后，冻结的退役历史证据应成为唯一合法命中。
    await writeFile(
      path.join(fixtureRoot, 'runtime.ts'),
      'export const active = true\n',
      'utf8',
    )
    await rm(path.join(fixtureRoot, 'new-feature.ts'))
    assertSupplierResidueBoundary({
      root: fixtureRoot,
      allowlist: ['history.sql'],
    })
  }
  finally {
    await rm(fixtureRoot, { force: true, recursive: true })
  }
})

test('退役扩展不进入 Regions，编号仅允许已批准的内部事务派发关联', async () => {
  assert.deepEqual(
    gitGrepPaths({
      pattern: 'RegionLookupService',
      pathspecs: ['server/src/modules/regions'],
    }),
    [],
  )
  // 批量货件派号已把结果类型/独立响应投影抽到 shared；沿真实导入链检查，避免只扫空壳 service。
  const [generator, shared, batch] = await Promise.all([
    'numbering-generator.service.ts', 'numbering-generator.shared.ts', 'numbering-generator.batch.ts',
  ].map(name => readFile(fromRoot('server/src/modules/numbering', name), 'utf8')))
  const originalResult = /export interface GenerateNumberResult \{([^}]+)\}/u.exec(shared)?.[1]
  assert.ok(originalResult)
  assert.doesNotMatch(originalResult, /issuanceId/u)
  assert.match(shared, /GenerateNumberInTransactionResult extends GenerateNumberResult/u)
  assert.match(generator, /export type \{ GenerateNumberResult, GenerateNumberInTransactionResult \} from '\.\/numbering-generator\.shared'/u)
  assert.match(generator, /async generateScopedInTransaction\(/u)
  assert.match(generator, /async generateScopedBatchInTransaction\(/u)
  assert.match(generator, /return toIndependentResult\(result\)/u)
  const projection = /export function toIndependentResult\([\s\S]*?\n\}/u.exec(shared)?.[0]
  assert.ok(projection)
  assert.doesNotMatch(projection, /issuanceId|\.\.\.result|return result\b/u)
  // 新入口不允许把具体供应商或采购规则匹配搬进通用生成算法。
  for (const source of [generator, shared, batch]) assert.doesNotMatch(source, /supplier|PurchaseOrder|purchase-shipping-marks/iu)
})

test('Dictionary production runner 保持无参且无业务工厂注入', async () => {
  const source = await readFile(
    fromRoot('scripts/ci-browser-dictionaries-e2e.mjs'),
    'utf8',
  )

  assert.match(
    source,
    /export async function runProductionBrowserDictionariesE2e\(\) \{/u,
  )
  assert.match(
    source,
    /if \(isDirectEntry\(import\.meta\.url\)\) \{\s+runProductionBrowserDictionariesE2e\(\)\.catch/u,
  )
  for (const retiredOption of [
    'databaseValidator',
    'planFactory',
    'sensitiveValuesFactory',
    'sessionPrefix',
  ]) {
    assert.equal(
      source.includes(retiredOption),
      false,
      `Dictionary production runner 不得保留 ${retiredOption} 注入点`,
    )
  }
})

test('供应商 Browser Root 入口与专属 runner 已退役', async () => {
  const manifest = JSON.parse(await readFile(fromRoot('package.json'), 'utf8'))

  assert.equal('ci:browser-suppliers-e2e' in manifest.scripts, false)
  assert.equal(await exists('scripts/ci-browser-suppliers-e2e.mjs'), false)
  assert.equal(await exists('scripts/ci-browser-suppliers-e2e.test.mjs'), false)
})

test('根目录不创建 workspace、lockfile 或依赖目录', async () => {
  assert.equal(await exists('pnpm-workspace.yaml'), false)
  assert.equal(await exists('pnpm-lock.yaml'), false)
  assert.equal(await exists('node_modules'), false)
  assert.equal(await exists('.pnpm-store'), false)
})

test('根自动清理授权只覆盖四类精确违规产物', async () => {
  const agents = await readFile(fromRoot('AGENTS.md'), 'utf8')
  const readme = await readFile(fromRoot('README.md'), 'utf8')
  const exactArtifacts = [
    'pnpm-workspace.yaml',
    'pnpm-lock.yaml',
    'node_modules/',
    '.pnpm-store/',
  ]

  assert.ok(agents.includes('无需再次确认'))
  assert.ok(agents.includes('不得把自动删除范围扩展'))
  assert.ok(readme.includes('`node --run cleanup:root`'))
  assert.ok(readme.includes('它不会扫描或删除 `web/`、`server/`'))
  for (const artifact of exactArtifacts) {
    assert.ok(agents.includes(`\`${artifact}\``), `AGENTS.md 缺少：${artifact}`)
  }
})

test('当前态架构文档统一声明四类根违规产物', async () => {
  const currentStateDocuments = [
    'docs/全局文档/开发工作流.md',
    'docs/后端文档/后端架构.md',
    'docs/全局文档/项目工程组织方案.md',
  ]
  const exactArtifacts = [
    'pnpm-workspace.yaml',
    'pnpm-lock.yaml',
    'node_modules/',
    '.pnpm-store/',
  ]

  for (const documentPath of currentStateDocuments) {
    const document = await readFile(fromRoot(documentPath), 'utf8')
    for (const artifact of exactArtifacts) {
      assert.ok(
        document.includes(`\`${artifact}\``),
        `${documentPath} 缺少：${artifact}`,
      )
    }
  }
})

test('发布清单与 GitHub Release 协调器均为真实文件', async () => {
  for (const file of [
    'release/manifest.schema.json',
    'scripts/release-manifest.mjs',
    'scripts/release-manifest.test.mjs',
    'scripts/release-github.mjs',
    'scripts/release-github.test.mjs',
  ]) {
    await assertRegularFile(file)
  }
})

test('主 CI Workflow 与源码结构测试均为真实文件', async () => {
  for (const file of [
    '.github/workflows/ci.yml',
    'scripts/ci-workflows.test.mjs',
  ]) {
    await assertRegularFile(file)
  }
})

test('根治理入口和当前指导文档均为真实文件', async () => {
  for (const file of [
    'README.md',
    'AGENTS.md',
    '.gitignore',
    '.editorconfig',
    '.node-version',
    'package.json',
    'scripts/root-artifact-cleaner.mjs',
    'scripts/root-artifact-cleaner.test.mjs',
    'scripts/root-governance.test.mjs',
    'docs/文档索引.md',
    'docs/全局文档/项目工程组织方案.md',
    'docs/全局文档/开发工作流.md',
    'docs/全局文档/发布与版本管理.md',
    'docs/全局文档/发布与部署流程.md',
    'docs/全局文档/生产部署与Gate OPS检查清单.md',
    'docs/全局文档/用户认证与权限体系设计.md',
    'docs/全局文档/腾讯云Docker部署手册.md',
    'docs/工程归档/归档索引.md',
  ]) {
    await assertRegularFile(file)
  }
})

test('Node.js 主版本配置为 24', async () => {
  const nodeVersion = await readFile(fromRoot('.node-version'), 'utf8')
  assert.equal(nodeVersion.trim(), '24')
})

test('全局文档只保留七份当前指导文档', async () => {
  assert.deepEqual(
    await directoryEntryKinds(path.join('docs', '全局文档')),
    expectedDirectoryEntryKinds({ files: currentGlobalDocuments }),
  )
})

test('工程归档按任务组织且每个任务文件集合精确', async () => {
  assert.deepEqual(
    await directoryEntryKinds(path.join('docs', '工程归档')),
    expectedDirectoryEntryKinds({
      directories: [...archiveTasks.keys()],
      files: ['归档索引.md'],
    }),
  )
  for (const [taskName, expectedFiles] of archiveTasks) {
    assert.deepEqual(
      await directoryEntryKinds(path.join('docs', '工程归档', taskName)),
      expectedDirectoryEntryKinds({ files: expectedFiles }),
      `归档任务文件集合不正确：${taskName}`,
    )
  }
})

test('文档索引只展开当前文档并通过唯一入口进入工程归档', async () => {
  const index = await readFile(fromRoot('docs', '文档索引.md'), 'utf8')
  const indexTargets = localMarkdownLinks(index)
  const currentLinks = [
    './全局文档/项目工程组织方案.md',
    './全局文档/开发工作流.md',
    './全局文档/发布与版本管理.md',
    './全局文档/发布与部署流程.md',
    './全局文档/生产部署与Gate OPS检查清单.md',
    './全局文档/用户认证与权限体系设计.md',
    './前端文档/前端架构.md',
    './前端文档/应用边界规范.md',
    './前端文档/接口接入规范.md',
    './后端文档/后端架构.md',
    './后端文档/数据库迁移规范.md',
    './后端文档/接口契约规范.md',
    './iOS文档/iOS架构.md',
    './iOS文档/iOS开发规范.md',
    './iOS文档/iOS界面设计规范.md',
    './iOS文档/iOS契约接入.md',
    './iOS文档/iOS发版与部署.md',
    './iOS文档/移动端Bearer鉴权评审.md',
    './iOS文档/AppStoreConnect与发布密钥配置.md',
  ]
  for (const link of currentLinks) {
    assert.equal(indexTargets.filter(target => target === link).length, 1)
  }
  assert.equal(
    indexTargets.filter(target => target === './工程归档/归档索引.md').length,
    1,
  )
  assert.equal(
    indexTargets.filter(target => target.startsWith('./工程归档/')).length,
    1,
    '项目文档索引只能通过一个入口进入工程归档',
  )
  assert.doesNotMatch(index, /\.\/全局文档\/阶段/u)
  assert.ok(index.includes('仅用于历史追溯，不作为当前执行依据'))
})

test('工程归档索引覆盖全部任务且任务说明包含完整字段', async () => {
  const archiveIndex = await readFile(
    fromRoot('docs', '工程归档', '归档索引.md'),
    'utf8',
  )
  const archiveIndexTargets = localMarkdownLinks(archiveIndex)
  const requiredHeadings = [
    '## 1. 归档范围',
    '## 2. 任务时间线',
    '## 3. 文档清单与阅读顺序',
    '## 4. 结果与归档原因',
    '## 5. 当前真相源',
    '## 6. 关联证据',
  ]
  assert.ok(archiveIndex.includes(
    '| 任务名称 | 任务类型 | 首次产出日期 | 完成日期 | 归档日期 | 最终结果 | 归档原因 | 当前真相源 | 归档说明 |',
  ))
  const indexedTaskNames = archiveIndexTargets
    .map(target => target.match(/^\.\/([^/]+)\/归档说明\.md$/u)?.[1])
    .filter(taskName => taskName !== undefined)
    .sort()
  assert.deepEqual(indexedTaskNames, [...archiveTasks.keys()].sort())
  for (const [taskName, expectedFiles] of archiveTasks) {
    assert.equal(
      archiveIndexTargets.filter(
        target => target === `./${taskName}/归档说明.md`,
      ).length,
      1,
      `工程归档索引必须且只能有一行任务：${taskName}`,
    )
    const explanation = await readFile(
      fromRoot('docs', '工程归档', taskName, '归档说明.md'),
      'utf8',
    )
    for (const heading of requiredHeadings) assert.ok(explanation.includes(heading))
    for (const file of expectedFiles.filter(file => file !== '归档说明.md')) {
      assert.ok(explanation.includes(file))
    }
    for (const field of [
      '首次产出日期',
      '文档声明日期',
      '首次 Commit',
      '原路径',
      '当前路径',
      '用途',
      '阶段',
      '归档原因',
    ]) {
      assert.ok(explanation.includes(field))
    }
  }
})

test('每份归档设计和实施计划都有归档提示', async () => {
  for (const [taskName, files] of archiveTasks) {
    for (const file of files.filter(file => file !== '归档说明.md')) {
      const document = await readFile(
        fromRoot('docs', '工程归档', taskName, file),
        'utf8',
      )
      const notice = leadingArchiveNotice(document)
      assert.ok(notice.includes('[归档说明](./归档说明.md)'))
      assert.match(
        notice,
        /\[(?:项目工程组织方案|开发工作流|发布与版本管理)\]\(\.\.\/\.\.\/全局文档\/(?:项目工程组织方案|开发工作流|发布与版本管理)\.md\)/u,
      )
    }
  }
})

test('docs 下全部本地 Markdown 链接都指向真实仓库路径', async () => {
  for (const source of await markdownFilesUnder('docs')) {
    const document = await readFile(fromRoot(source), 'utf8')
    for (const target of localMarkdownLinks(document)) {
      assert.equal(
        await safeLocalMarkdownTargetExists(
          resolveLocalMarkdownLink(source, target),
        ),
        true,
        `Markdown 链接失效或经过 symlink：${source} -> ${target}`,
      )
    }
  }
})

test('当前指导文档不保留平台待验收状态', async () => {
  const staleState =
    /Task 14|平台尚未(?:验收|验证)|尚未进行 GitHub 平台验收|当前不能声称 GitHub CI 已通过|GitHub 平台验证以 Task 14/u
  for (const file of currentGlobalDocuments) {
    const document = await readFile(
      fromRoot('docs', '全局文档', file),
      'utf8',
    )
    assert.doesNotMatch(document, staleState, `当前指导文档仍有旧状态：${file}`)
  }
})

test('开发工作流在安装前声明并验证受支持 runtime', async () => {
  const workflow = await readFile(
    fromRoot('docs', '全局文档', '开发工作流.md'),
    'utf8',
  )
  for (const fact of [
    '.node-version',
    'package.json#engines.node',
    'package.json#packageManager',
    '^24.15.0',
    'pnpm@11.9.0',
    'node --version',
    'pnpm --version',
  ]) {
    assert.ok(workflow.includes(fact), `开发工作流缺少 runtime 事实：${fact}`)
  }
})

test('根 README 使用当前时态且不保留阶段一至阶段四旧状态', async () => {
  const readme = await readFile(fromRoot('README.md'), 'utf8')
  const staleDescriptions = [
    '当前提交只完成根级治理与文档纳管',
    '待阶段二',
    '待阶段三',
    '当前处于根级工程治理阶段',
    '其余根命令依赖后续任务',
    '业务 API 与 OpenAPI 契约将在阶段四实施',
  ]

  assert.deepEqual(
    staleDescriptions.filter(description => readme.includes(description)),
    [],
  )
})

test('根 README 公开 CI、Release 与当前平台事实且不暗示根安装', async () => {
  const readme = await readFile(fromRoot('README.md'), 'utf8')
  const rootCommands = markdownSection(readme, '## 根命令')
  const releaseSection = markdownSection(readme, '## CI 与发布')
  const documentSection = markdownSection(readme, '## 项目文档')
  const requiredCommands = [
    'node --run ci:server-e2e',
    'node --run ci:contract',
    'node --run release:check',
    'node --run release:package:web',
    'node --run release:package:server',
    'node --run release:smoke:server',
    'node --run release:manifest',
    'node --run release:publish',
  ]

  for (const command of requiredCommands) {
    assert.ok(releaseSection.includes(`\`${command}\``), `根 README 缺少命令：${command}`)
  }
  assert.ok(releaseSection.includes('根目录仍不执行 `pnpm install`'))
  assert.ok(releaseSection.includes('平台证据表'))
  assert.ok(releaseSection.includes('本文不复制会随每次发布变化的流水线身份'))
  assert.doesNotMatch(releaseSection, /29317624359|29317866199|29240879781/u)
  assert.doesNotMatch(releaseSection, /平台验收以 Task 14 为准|当前不得.*平台已验收/u)
  assert.ok(rootCommands.includes('归档已构建的正式 Web 产物'))
  assert.ok(rootCommands.includes('归档已构建的 Server production 产物'))
  assert.ok(
    releaseSection.includes(
      '`release:package:*` 只归档已构建产物，单独执行前必须先完成对应 build',
    ),
  )
  for (const link of [
    './docs/全局文档/开发工作流.md',
    './docs/工程归档/归档索引.md',
  ]) {
    assert.ok(documentSection.includes(`(${link})`), `根 README 缺少文档入口：${link}`)
  }
})

test('根 README 给出两端独立安装、检查、migration 和 E2E 命令', async () => {
  const readme = await readFile(fromRoot('README.md'), 'utf8')
  const installSection = markdownSection(readme, '## 独立安装')
  const checkSection = markdownSection(readme, '## 检查与构建')
  const databaseSection = markdownSection(readme, '## 数据库 migration 与 E2E')
  const requiredCommandsBySection = [
    [installSection, 'pnpm -C server install --frozen-lockfile'],
    [installSection, 'pnpm -C web install --frozen-lockfile'],
    [
      checkSection,
      'env -u DATABASE_URL DOTENV_CONFIG_PATH=/dev/null pnpm -C server check',
    ],
    [checkSection, 'pnpm -C web check'],
    [databaseSection, 'pnpm -C server db:migrate:deploy'],
    [databaseSection, 'pnpm -C server test:e2e'],
  ]

  for (const [section, command] of requiredCommandsBySection) {
    assertBashCodeLine(section, command)
  }
})

test('根 README 的 migration 与 E2E 命令禁止静默回退到本地环境文件', async () => {
  const readme = await readFile(fromRoot('README.md'), 'utf8')
  const databaseSection = markdownSection(readme, '## 数据库 migration 与 E2E')
  const requiredGuards = [
    ': "${DATABASE_URL:?DATABASE_URL must reference the isolated test database}"',
    'export DOTENV_CONFIG_PATH=/dev/null',
    'unset DEBUG',
    'unset PRISMA_USER_CONSENT_FOR_DANGEROUS_AI_ACTION',
  ]

  for (const guard of requiredGuards) {
    assertBashCodeLine(databaseSection, guard)
  }
})

test('工程方案当前事实准确反映根、Server、Web 和 HTTP 能力边界', async () => {
  const design = await readFile(
    fromRoot('docs', '全局文档', '项目工程组织方案.md'),
    'utf8',
  )
  // 只检查“当前工程事实”，避免把后文保留的原始决策和阶段规划误判为已实施状态。
  const currentFacts = markdownSection(design, '## 2. 当前工程事实')
  const requiredFacts = [
    '根目录不是 pnpm workspace',
    '`server/package.json`',
    '`server/pnpm-lock.yaml`',
    '`server/pnpm-workspace.yaml`',
    '`allowBuilds`',
    '不声明 `packages`',
    '`web/apps/qsmds-arco/`',
    '`web/examples/core/`',
    '`web/examples/core-arco-design-vue/`',
    '`web/examples/example/`',
    '`GET /api/health`',
    '`server/openapi/openapi.json`',
    '`web/openapi/openapi.json`',
    '`contract:sync`',
    '`contract:check`',
    '`X-Request-Id`',
    '`ApiError`',
    '`apps/qsmds-arco/src/api/generated/`',
    '9 个 `fake: true`',
  ]

  assert.deepEqual(
    requiredFacts.filter(fact => !currentFacts.includes(fact)),
    [],
  )
  assert.match(currentFacts, /^- 根目录不是 pnpm workspace，/m)
  assert.match(currentFacts, /^- Server 已初始化为独立 NestJS 11 CommonJS /m)
  assert.match(
    currentFacts,
    /^- Server 已挂载 .*提供 `GET \/api\/health` 健康检查、Cookie Session 认证、本人资料、用户管理、RBAC 与审计查询能力。$/m,
  )
  assert.doesNotMatch(currentFacts, /server\/.*为空目录|尚未初始化后端框架/)
  assert.doesNotMatch(currentFacts, /web\/apps\/(?:core|example)\//)
  assert.doesNotMatch(currentFacts, /(?:尚未|未|没有)提供.*GET \/api\/health/)
  assert.doesNotMatch(currentFacts, /阶段四.*(?:尚未|未实施|待实施)/)
})

test('工程方案准确记录阶段四已实施契约能力', async () => {
  const design = await readFile(
    fromRoot('docs', '全局文档', '项目工程组织方案.md'),
    'utf8',
  )
  const requiredFacts = [
    'moduleFormat = "cjs"',
    '`server/test/app.e2e-spec.ts`',
    '当前 `scripts/check.mjs`',
    '`server/openapi/openapi.json`',
    '`web/openapi/openapi.json`',
    '`node --run contract:sync`',
    '`node --run contract:check`',
    '`pnpm -C web api:generate`',
    '环境变量模板已经纳入 Git',
  ]

  assert.deepEqual(
    requiredFacts.filter(fact => !design.includes(fact)),
    [],
  )
  assert.doesNotMatch(design, /HTTP 端到端测试放在 `test\/e2e\/`/)
  assert.doesNotMatch(design, /OpenAPI 契约能力将在阶段四实施/)
  assert.doesNotMatch(design, /`api:generate` 尚未实施/)
  assert.doesNotMatch(design, /当前仓库尚无 `contract:sync`/)
  assert.doesNotMatch(design, /最终运行时验收待完成/)
  assert.doesNotMatch(design, /Blob media type 不冲突/)
})

test('Server 文档限定 workspace 注入只服务现代 production deploy', async () => {
  const documentPaths = [
    'server/README.md',
    'server/AGENTS.md',
    'docs/后端文档/后端架构.md',
  ]

  for (const documentPath of documentPaths) {
    const document = await readFile(fromRoot(documentPath), 'utf8')
    assert.ok(
      document.includes('`injectWorkspacePackages` 只服务现代 production deploy'),
      `${documentPath} 必须限定 workspace 注入用途`,
    )
    assert.ok(document.includes('injectWorkspacePackages: true'))
    assert.ok(
      document.includes('`pnpm deploy --prod`'),
      `${documentPath} 缺少现代 deploy 命令`,
    )
    assert.ok(
      document.includes('不得使用 `--legacy`'),
      `${documentPath} 必须拒绝 legacy deploy`,
    )
    assert.doesNotMatch(
      document,
      /pnpm-workspace\.yaml[^\n。]*仅承载[^\n。]*安全配置/u,
      `${documentPath} 不得保留仅有安装安全配置的陈旧表述`,
    )
  }
})

test('工程方案记录三 Workflow、双端重建和本地与平台验收边界', async () => {
  const design = await readFile(
    fromRoot('docs', '全局文档', '项目工程组织方案.md'),
    'utf8',
  )
  const currentFacts = markdownSection(design, '## 2. 当前工程事实')
  const ciSection = markdownSection(design, '## 12. 当前 CI 与发布流程')
  const releaseSection = markdownSection(design, '## 13. 构建、部署与 Release Manifest')
  const requiredFacts = [
    '`.github/workflows/ci.yml`',
    '`.github/workflows/examples.yml`',
    '`.github/workflows/release.yml`',
    '`release/manifest.schema.json`',
    '`injectWorkspacePackages`',
  ]

  assert.deepEqual(requiredFacts.filter(fact => !currentFacts.includes(fact)), [])
  for (const fact of [
    '| 状态 | 工程组织基线已完成；用户认证与权限体系功能分支本地验收完成 |',
    '| 基线完成日期 | 2026-07-14 |',
    '| 当前事实更新日期 | 2026-10-08 |',
    '| 当前产品版本 | `v0.4.0` |',
    '| 当前正式版本 Source Commit | `dab103fe3e9987a0fa2981ae6127184e12b450a3` |',
    'Server release archive packaging',
    'Main CI Run `29317624359`',
    'Release Run `29317866199`',
    '[项目工程组织方案分阶段落地]',
  ]) {
    assert.ok(design.includes(fact), `工程方案缺少完成事实：${fact}`)
  }
  for (const fact of [
    '`ci.yml`',
    '`examples.yml`',
    '`release.yml`',
    '`ci-gate`',
    '不按路径跳过',
  ]) {
    assert.ok(ciSection.includes(fact), `当前 CI 章节缺少：${fact}`)
  }
  for (const fact of [
    '同一 Tag Commit',
    'qsmds-web-vX.Y.Z.tar.gz',
    'qsmds-server-vX.Y.Z-linux-x64.tar.gz',
    'release-manifest.json',
    'SHA256SUMS',
  ]) {
    assert.ok(releaseSection.includes(fact), `当前 Release 章节缺少：${fact}`)
  }

  for (const stale of [
    /ci-server\.yml/,
    /ci-web\.yml/,
    /ci-contract\.yml/,
    /ci-examples\.yml/,
    /`server\/\*\*` 变化时/,
    /`web\/\*\*`[^\n]*变化时/,
    /只发布 Web 时，Server 可以继续引用上一产品版本/,
    /未变化的组件重新构建或改版本/,
    /阶段五 CI 设计（尚未实施）/,
    /阶段 5：CI 与发布（待实施）/,
  ]) {
    assert.doesNotMatch(design, stale)
  }
  const implementationResult = markdownSection(
    design,
    '## 16. 实施结果与历史归档',
  )
  for (const phase of ['阶段一', '阶段二', '阶段三', '阶段四', '阶段五']) {
    assert.match(
      implementationResult,
      new RegExp(`^[^\\n]*${phase}[^\\n]*完成[^\\n]*$`, 'mu'),
      `工程方案缺少${phase}完成摘要`,
    )
  }
  assert.ok(implementationResult.includes('[项目工程组织方案分阶段落地]'))
})

test('阶段五历史设计保留实施计划链接并冻结已确认 EARS 需求', async () => {
  const design = await readFile(
    fromRoot(
      'docs',
      '工程归档',
      '项目工程组织方案分阶段落地',
      '阶段五CI与发布设计.md',
    ),
    'utf8',
  )
  const location = markdownSection(design, '## 1. 文档定位')
  const requirements = markdownSection(design, '## 5. EARS 需求')

  assert.ok(
    location.includes(
      '[阶段五 CI 与发布实施计划](./阶段五CI与发布实施计划.md)',
    ),
  )
  assert.doesNotMatch(location, /不声称相关能力已经落地|仓库仍没有/)
  // 需求章节是已经确认的设计输入；Task 13 只能更新实施状态，不得顺手改写 REQ。
  assert.equal(
    createHash('sha256').update(requirements).digest('hex'),
    '356740f4767a383461762f3d936335a2eab3c7cb32150c0bd63040c856554386',
    '已经确认的 REQ-001 至 REQ-054 不得在文档收口时改写',
  )
})

test('发布与版本管理文档覆盖平台基线、完整发布、恢复与外部配置边界', async () => {
  const guide = await readFile(
    fromRoot('docs', '全局文档', '发布与版本管理.md'),
    'utf8',
  )
  const requiredFactsBySection = [
    [
      '## 1. 状态与边界',
      [
        '`v0.4.0`',
        '`dab103fe3e9987a0fa2981ae6127184e12b450a3`',
        '37593751063',
        '36839640174',
        '37594095891',
        'attempt 2',
      ],
    ],
    [
      '## 2. 产品版本与准备',
      [
        '`package.json.version`',
        '`server/package.json.version`',
        '`web/apps/qsmds-arco/package.json.version`',
        '`web/package.json.version = 6.3.0`',
        'Fantastic Admin',
        '单独确认',
        '`contract:sync`',
        '版本准备 Commit',
      ],
    ],
    [
      '## 3. Annotated Tag',
      ['annotated Tag', '`origin/main`', '禁止移动', '禁止复用'],
    ],
    [
      '## 4. GitHub Actions 工作流',
      [
        '`ci.yml`',
        '`examples.yml`',
        '`release.yml`',
        '`ci-gate`',
        'Required Check',
        '非阻断',
        '双端 package Job 并行',
        'Actions 默认 `contents: read`',
      ],
    ],
    [
      '## 5. Release 附件与校验',
      [
        '`qsmds-web-vX.Y.Z.tar.gz`',
        '`qsmds-server-vX.Y.Z-linux-x64.tar.gz`',
        '`qsmds-server-image-vX.Y.Z-linux-x64.tar.gz`',
        '`qsmds-web-image-vX.Y.Z-linux-x64.tar.gz`',
        '`release-manifest.json`',
        '`SHA256SUMS`',
        '六个固定附件',
      ],
    ],
    [
      '## 6. Server 兼容范围',
      ['Ubuntu 24.04', 'glibc', 'x64', 'Node 24', 'Alpine/musl'],
    ],
    [
      '## 7. Draft 恢复与不可变发布',
      [
        '只重跑失败的 `publish` Job',
        'artifact ID',
        'artifact digest',
        '人工核对',
        '未发布 Draft',
        '新的 Patch 版本',
        '`v0.1.2`',
        'Release Run `29317866199`',
        'attempt `2`',
        '自然恢复',
      ],
    ],
    [
      '## 8. Migration 与部署边界',
      ['只向前', '不连接生产数据库', '不执行生产 migration', '不自动部署'],
    ],
    [
      '## 9. 平台治理基线',
      [
        '`ci-gate`',
        'Required Check',
        '`v*.*.*`',
        'Tag ruleset',
        'Release immutability',
        '`contents: read`',
      ],
    ],
  ]

  for (const [heading, facts] of requiredFactsBySection) {
    const section = markdownSection(guide, heading)
    assert.deepEqual(
      facts.filter(fact => !section.includes(fact)),
      [],
      `发布文档章节缺少事实：${heading}`,
    )
  }

  const tagSection = markdownSection(guide, '## 3. Annotated Tag')
  const orderedTagCommands = [
    ': "${RELEASE_VERSION:?RELEASE_VERSION must be an approved stable version}"',
    ': "${RELEASE_NOTES:?RELEASE_NOTES must point to the prepared release notes file}"',
    'test -s "$RELEASE_NOTES"',
    'git fetch origin main --tags',
    'source_commit="$(git rev-parse refs/remotes/origin/main)"',
    'git tag -a "v${RELEASE_VERSION}" "$source_commit" -F "$RELEASE_NOTES"',
    'test "$(git cat-file -t "refs/tags/v${RELEASE_VERSION}")" = tag',
    'test "$(git rev-parse "v${RELEASE_VERSION}^{commit}")" = "$source_commit"',
    'node --run release:check -- --tag "v${RELEASE_VERSION}" --source-commit "$source_commit"',
    'git push origin "v${RELEASE_VERSION}"',
  ]
  let previousCommandOffset = -1
  for (const command of orderedTagCommands) {
    assertBashCodeLine(tagSection, command)
    const commandOffset = tagSection.indexOf(command)
    assert.ok(
      commandOffset > previousCommandOffset,
      `Annotated Tag 安全命令顺序错误：${command}`,
    )
    previousCommandOffset = commandOffset
  }

  const assetSection = markdownSection(guide, '## 5. Release 附件与校验')
  for (const command of [
    ': "${RELEASE_TAG:?RELEASE_TAG must be an existing published version}"',
    'gh release download "$RELEASE_TAG" --dir "$release_dir"',
    '(cd "$release_dir" && sha256sum -c SHA256SUMS)',
    '(cd "$release_dir" && shasum -a 256 -c SHA256SUMS)',
  ]) {
    assertBashCodeLine(assetSection, command)
  }

  assert.doesNotMatch(
    guide,
    /v0\.0\.0|git tag -f|git push (?:--force|-f)|gh release delete|DATABASE_URL=postgres|ghp_|github_pat_/,
  )
})

test('后端架构文档记录当前运行时、接口契约、安全与测试边界', async () => {
  const architecture = await readFile(
    fromRoot('docs', '后端文档', '后端架构.md'),
    'utf8',
  )
  const requiredFactsBySection = [
    ['## 1. 文档定位', ['CommonJS']],
    ['## 2. 工程与依赖边界', ['`server/pnpm-workspace.yaml`', '`allowBuilds`']],
    ['## 4. 启动配置与 HTTP 基线', ['`ValidationPipe`', '`422`']],
    [
      '## 5. Prisma 与 PostgreSQL 生命周期',
      [
        '`PrismaPg`',
        '`pg.Pool`',
        '原子预占',
        '不跨 Argon2',
        '释放本次预占',
        '`Database initialization failed`',
        '`Database shutdown failed`',
        '`DEBUG`',
        '`prisma:*`',
      ],
    ],
    [
      '## 6. 健康检查',
      ['`GET /api/health`', 'Terminus', '全局成功 envelope', '`X-Request-Id`'],
    ],
    [
      '## 7. 接口契约与 OpenAPI',
      [
        '`ApiError`',
        '`operationId`',
        '`x-qianshu-contract`',
        '`server/openapi/openapi.json`',
        '不开放 Swagger route',
      ],
    ],
  ]

  for (const [heading, facts] of requiredFactsBySection) {
    const section = markdownSection(architecture, heading)
    assert.deepEqual(
      facts.filter(fact => !section.includes(fact)),
      [],
      `后端架构章节缺少事实：${heading}`,
    )
  }

  const healthSection = markdownSection(architecture, '## 6. 健康检查')
  assert.match(healthSection, /^当前提供 `GET \/api\/health`。/m)
  assert.doesNotMatch(healthSection, /(?:尚未|未|没有)提供.*GET \/api\/health/)
  assert.doesNotMatch(architecture, /OpenAPI 契约将在阶段四实施/)
  assert.doesNotMatch(architecture, /这些接口契约能力将在阶段四/)
})

test('后端接口契约规范记录 Request ID、ApiError、OpenAPI 与安全边界', async () => {
  const guide = await readFile(
    fromRoot('docs', '后端文档', '接口契约规范.md'),
    'utf8',
  )
  const requiredFactsBySection = [
    [
      '## 1. 契约真相源',
      [
        'Controller',
        'DTO',
        'OpenAPI decorators',
        '`server/openapi/openapi.json`',
        '`/api/auth`',
        '`/api/users`',
        '`/api/roles`',
        '`/api/permissions`',
        '`/api/audit-events`',
      ],
    ],
    [
      '## 2. Request ID 与 ApiError',
      [
        '`X-Request-Id`',
        'Server-generated',
        '`ApiError`',
        '`fieldErrors`',
        '`422`',
        '`REQUEST_REJECTED`',
        '中文',
        'health',
        'Terminus',
      ],
    ],
    [
      '## 3. OpenAPI 响应描述',
      [
        '`operationId`',
        '`x-qianshu-contract`',
        '`ApiContractResponse`',
        '`204`',
        'binary',
        '`ApiApplicationContract`',
      ],
    ],
    [
      '## 4. 生成、同步与检查',
      [
        'preview',
        '`openapi:generate`',
        '`contract:sync`',
        '`contract:check`',
        '不读取 `.env`',
        '不连接数据库',
        '不监听端口',
      ],
    ],
    [
      '## 5. 安全边界',
      ['不开放 Swagger route', '密码', '连接字符串', '堆栈'],
    ],
  ]

  for (const [heading, facts] of requiredFactsBySection) {
    const section = markdownSection(guide, heading)
    assert.deepEqual(
      facts.filter(fact => !section.includes(fact)),
      [],
      `后端接口契约章节缺少事实：${heading}`,
    )
  }
  assert.doesNotMatch(guide, /当前正式契约只包含 `GET \/api\/health`/)
})

test('前端接口接入规范记录类型、响应、错误、重试、取消与 fake 边界', async () => {
  const guide = await readFile(
    fromRoot('docs', '前端文档', '接口接入规范.md'),
    'utf8',
  )
  const requiredFactsBySection = [
    [
      '## 1. 快照与类型生成',
      [
        '`web/openapi/openapi.json`',
        '`api:generate`',
        '`apps/qsmds-arco/src/api/generated/`',
        '`types.gen.ts`',
        '不得手工修改',
      ],
    ],
    [
      '## 2. 成功响应',
      ['`HealthGetResponses[200]`', '`AxiosResponse<T>`', '`res.data`'],
    ],
    [
      '## 3. 错误与 Blob',
      [
        '`ApiClientError`',
        '`1 MiB`',
        '`Content-Type`',
        '`Blob.type`',
        '不读取或要求',
        '`application/json`',
        '`401 AUTHENTICATION_REQUIRED`',
        '`403 FORBIDDEN`',
        '`403 PASSWORD_CHANGE_REQUIRED`',
        '`403 CSRF_REJECTED`',
        '`errorPresentation: \'local\'`',
      ],
    ],
    [
      '## 4. 重试与取消',
      [
        '`GET`',
        '`HEAD`',
        '`OPTIONS`',
        '`PUT`',
        '`502`',
        '`503`',
        '`504`',
        '`Retry-After`',
        '`500/1000/2000 ms`',
        '`CanceledError`',
      ],
    ],
    [
      '## 5. Fake 与网络前提',
      [
        '裸 DTO',
        '`ApiError`',
        '`AUTHENTICATION_REQUIRED`',
        '同源',
        '反向代理',
        '不声称支持跨域',
        '`Access-Control-Expose-Headers: X-Request-Id, Retry-After`',
      ],
    ],
  ]

  for (const [heading, facts] of requiredFactsBySection) {
    const section = markdownSection(guide, heading)
    assert.deepEqual(
      facts.filter(fact => !section.includes(fact)),
      [],
      `前端接口接入章节缺少事实：${heading}`,
    )
  }

  assert.match(guide, /默认生成失败不承诺恢复旧目录/)
  assert.doesNotMatch(guide, /Blob 自身 media type 不与响应 Header 冲突/)
  assert.doesNotMatch(guide, /失败时恢复原目录/)
})

test('前端架构与协作文档使用当前契约时态并固定生成规则', async () => {
  const architecture = await readFile(
    fromRoot('docs', '前端文档', '前端架构.md'),
    'utf8',
  )
  const contractSection = markdownSection(architecture, '## 8. 前后端契约')
  const webReadme = await readFile(fromRoot('web', 'README.md'), 'utf8')
  const agents = await readFile(fromRoot('web', 'AGENTS.md'), 'utf8')
  const agentContractSection = markdownSection(agents, '## 前后端契约')
  const requiredCurrentFacts = [
    '`web/openapi/openapi.json`',
    '`api:generate`',
    '`apps/qsmds-arco/src/api/generated/`',
    '`types.gen.ts`',
    '`contract:sync`',
    '`contract:check`',
  ]

  for (const document of [contractSection, webReadme, agentContractSection]) {
    assert.deepEqual(
      requiredCurrentFacts.filter(fact => !document.includes(fact)),
      [],
    )
  }

  const staleDescriptions = [
    'OpenAPI 客户端生成在阶段四实施',
    'OpenAPI 客户端生成将在阶段四落地',
    '当前工作区尚未提供 `api:generate`',
    'OpenAPI 客户端生成安排在阶段四实施',
    '当前不得假设 `api:generate` 已存在',
  ]
  for (const document of [architecture, webReadme, agents]) {
    assert.deepEqual(
      staleDescriptions.filter(description => document.includes(description)),
      [],
    )
  }

  assertBashCodeLine(agentContractSection, 'node --run contract:sync')
  assertBashCodeLine(agentContractSection, 'node --run contract:check')
  assertBashCodeLine(agentContractSection, 'pnpm -C web api:generate')
  for (const fact of [
    '`lint`',
    '`typecheck`',
    '`build`',
    '`build:test`',
    '`test:api`',
    '`apps/qsmds-arco/src/api/index.ts`',
    '唯一生产 Axios Client',
    '`AxiosResponse<T>`',
    '`res.data`',
  ]) {
    assert.ok(agentContractSection.includes(fact), `web/AGENTS.md 缺少：${fact}`)
  }
})

test('根与 Server 入口文档记录当前契约命令和运行时事实', async () => {
  const rootReadme = await readFile(fromRoot('README.md'), 'utf8')
  const serverReadme = await readFile(fromRoot('server', 'README.md'), 'utf8')
  const serverAgents = await readFile(fromRoot('server', 'AGENTS.md'), 'utf8')
  const contractSection = markdownSection(rootReadme, '## 接口契约')

  assertBashCodeLine(contractSection, 'node --run contract:sync')
  assertBashCodeLine(contractSection, 'node --run contract:check')
  assertBashCodeLine(contractSection, 'pnpm -C web api:generate')
  assert.ok(
    contractSection.includes('`web/apps/qsmds-arco/src/api/generated/types.gen.ts`'),
  )

  const requiredServerFacts = [
    '`server/openapi/openapi.json`',
    '`openapi:generate`',
    '`X-Request-Id`',
    '`ApiError`',
    '不开放 Swagger route',
  ]
  for (const document of [serverReadme, serverAgents]) {
    assert.deepEqual(
      requiredServerFacts.filter(fact => !document.includes(fact)),
      [],
    )
  }
  assert.ok(serverReadme.includes('preview application 本身不读取 `.env`'))
  assert.doesNotMatch(
    serverReadme,
    /`openapi:generate`[^\n]*过程不读取 `\.env`/,
  )
})

test('Server 安装与运行文档跟随可执行配置和环境模板', async () => {
  const serverReadme = await readFile(fromRoot('server', 'README.md'), 'utf8')
  const serverAgents = await readFile(fromRoot('server', 'AGENTS.md'), 'utf8')
  const backendArchitecture = await readFile(
    fromRoot('docs', '后端文档', '后端架构.md'),
    'utf8',
  )
  const pnpmSettings = await readFile(
    fromRoot('server', 'pnpm-workspace.yaml'),
    'utf8',
  )
  const envTemplate = await readFile(fromRoot('server', '.env.example'), 'utf8')
  const manifest = JSON.parse(
    await readFile(fromRoot('server', 'package.json'), 'utf8'),
  )

  assert.match(pnpmSettings, /^\s*argon2: true$/m)
  for (const document of [serverReadme, serverAgents, backendArchitecture]) {
    assert.match(document, /^\s*argon2: true$/m)
  }

  const environmentSection = markdownSection(serverReadme, '## 环境变量')
  const environmentNames = [...envTemplate.matchAll(/^([A-Z][A-Z0-9_]*)=/gm)]
    .map(match => match[1])
  assert.ok(environmentNames.length > 0)
  assert.deepEqual(
    environmentNames.filter(name => !environmentSection.includes(`\`${name}\``)),
    [],
  )

  const commandsSection = markdownSection(serverReadme, '## 常用命令')
  const authCommands = Object.keys(manifest.scripts)
    .filter(name => name.startsWith('auth:'))
    .map(name => `pnpm -C server ${name}`)
  assert.deepEqual(
    authCommands.filter(command => !commandsSection.includes(command)),
    [],
  )
})

test('数据库迁移规范记录不可变迁移、安全验证和向前修复规则', async () => {
  const migrationGuide = await readFile(
    fromRoot('docs', '后端文档', '数据库迁移规范.md'),
    'utf8',
  )
  const migrationsRoot = fromRoot('server', 'prisma', 'migrations')
  const migrationNames = (await readdir(migrationsRoot, { withFileTypes: true }))
    .filter(entry => entry.isDirectory())
    .map(entry => entry.name)
    .sort()
  const requiredFactsBySection = [
    [
      '## 1. 目的与真相源',
      ['`prisma/schema.prisma`', '`prisma/migrations/`', '`src/generated/prisma/`'],
    ],
    [
      '## 2. 当前迁移基线',
      [
        ...migrationNames.map(name => `\`${name}\``),
        '`AuthSession`',
        '`AuthRateLimit`',
        '`AuditEvent`',
        'PostgreSQL 16',
      ],
    ],
    ['## 3. 不可变与只追加原则', ['向前修复']],
    [
      '## 4. 命令使用边界',
      [
        '`prisma migrate dev`',
        '`prisma migrate deploy`',
        '`prisma migrate status`',
        '`prisma db push`',
      ],
    ],
    ['## 5. 空库部署验证', ['`_prisma_migrations`']],
    [
      '## 6. 临时 PostgreSQL 安全流程',
      ['`trap`', '`127.0.0.1`', '`DATABASE_URL`'],
    ],
  ]

  for (const [heading, facts] of requiredFactsBySection) {
    const section = markdownSection(migrationGuide, heading)
    assert.deepEqual(
      facts.filter(fact => !section.includes(fact)),
      [],
      `数据库迁移章节缺少事实：${heading}`,
    )
  }

  assert.doesNotMatch(migrationGuide, /当前 `schema\.prisma` 也没有任何业务 model/)
  assert.doesNotMatch(migrationGuide, /migration history 只有一条成功记录/)
  assert.doesNotMatch(
    migrationGuide,
    /`_prisma_migrations` 只有 `20260710152144_init` 一条成功记录/,
  )
  assert.doesNotMatch(migrationGuide, /public schema 没有业务表/)
})

test('数据库迁移命令要求显式临时 URL 且禁止回退本地 .env', async () => {
  const migrationGuide = await readFile(
    fromRoot('docs', '后端文档', '数据库迁移规范.md'),
    'utf8',
  )
  const commandSection = markdownSection(migrationGuide, '## 4. 命令使用边界')
  const requiredGuards = [
    ': "${DATABASE_URL:?DATABASE_URL must reference the isolated database}"',
    'export DOTENV_CONFIG_PATH=/dev/null',
    'unset DEBUG',
    'unset PRISMA_USER_CONSENT_FOR_DANGEROUS_AI_ACTION',
  ]

  for (const guard of requiredGuards) {
    assertBashCodeLine(commandSection, guard)
  }
})

test('Git 忽略真实环境文件、系统文件和生成目录，但保留环境模板', () => {
  const ignoredPaths = [
    'server/.env',
    'web/apps/qsmds-arco/.env.development',
    '.DS_Store',
    'docs/.DS_Store',
    'server/src/generated/prisma/client.ts',
    'web/apps/qsmds-arco/src/api/generated/schema.d.ts',
  ]
  const trackedTemplatePaths = [
    'server/.env.example',
    'server/.env.test.example',
  ]

  for (const file of ignoredPaths) {
    assert.equal(checkIgnore(file), 0, `路径应被 Git 忽略：${file}`)
  }
  for (const file of trackedTemplatePaths) {
    assert.equal(checkIgnore(file), 1, `环境模板不应被 Git 忽略：${file}`)
  }
})
