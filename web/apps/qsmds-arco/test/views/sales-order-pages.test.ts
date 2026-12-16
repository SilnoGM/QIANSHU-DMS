import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
// eslint-disable-next-line test/no-import-node-test -- 销售订单 View 契约使用 Node.js 内置 runner。
import test from 'node:test'

const ROOT = new URL('../../src/views/operations/sales-orders/', import.meta.url)

test('销售订单列表先通过 QsGenericModal 选择唯一币种，再携带路由参数进入新增页', async () => {
  const source = await readFile(new URL('index.vue', ROOT), 'utf8')
  const currencyModalStart = source.indexOf('<QsGenericModal\n      v-model="currencyModalVisible"')
  const currencyModalSource = source.slice(currencyModalStart)

  assert.match(source, /<QsGenericModal/)
  assert.match(source, /<FaForm[^>]*:model="currencyFormModel"[^>]*>[\s\S]*<FaFormItem/u)
  assert.match(source, /选择订单币种/)
  assert.match(source, /TWD/)
  assert.match(source, /MYR/)
  assert.ok(currencyModalStart >= 0, '应存在订单币种选择弹窗')
  assert.match(source, /const orderCurrencyCardOptions = computed/u)
  assert.match(source, /currencyCatalog\.currencies\.value\.find/u)
  assert.match(source, /regionLabel: '中国台湾'/u)
  assert.match(source, /icon: 'i-lucide:flower-2'/u)
  assert.match(source, /regionLabel: '马来西亚'/u)
  assert.match(source, /icon: 'i-lucide:moon-star'/u)
  assert.match(source, /disabled: currency\?\.enabled !== true/u)
  assert.match(currencyModalSource, /class="[^"]*grid-cols-2/u)
  assert.match(currencyModalSource, /<fieldset[\s\S]*?<input[\s\S]*?type="radio"/u)
  assert.match(currencyModalSource, /name="sales-order-currency"/u)
  assert.match(currencyModalSource, /class="peer sr-only"/u)
  assert.match(currencyModalSource, /:checked="selectedCurrency === option\.value"/u)
  assert.match(currencyModalSource, /peer-focus-visible:ring-2/u)
  assert.match(currencyModalSource, /data-testid="sales-order-currency-card"/u)
  assert.match(currencyModalSource, /size="xl"/u)
  assert.match(currencyModalSource, /min-h-64/u)
  assert.doesNotMatch(currencyModalSource, /sm:max-w-\[72rem\]/u)
  assert.match(currencyModalSource, /#header-leading[\s\S]*?i-lucide:coins/u)
  assert.match(currencyModalSource, /data-testid="sales-order-currency-emblem"/u)
  assert.match(currencyModalSource, /data-testid="sales-order-currency-region"/u)
  assert.match(currencyModalSource, /border-dashed/u)
  assert.match(currencyModalSource, /i-lucide:mouse-pointer-click/u)
  assert.match(currencyModalSource, /币种确定后不可在订单编辑页修改，请谨慎选择。/u)
  assert.match(currencyModalSource, /已选中/u)
  assert.match(currencyModalSource, /当前不可用/u)
  assert.doesNotMatch(currencyModalSource, /<FaSelect/u)
  assert.match(source, /name: 'operationsSalesOrderCreate'/)
  assert.match(source, /query: \{ currency: selectedCurrency/u)
  assert.match(source, /<QsGenericTable/)
  assert.match(source, /salesOrdersApi\.list/)
  assert.match(source, /salesOrdersApi\.issuerOptions/u)
  assert.match(source, /import SalesOrderDetailDrawer from '.\/sales-order-detail-drawer\.vue'/u)
  assert.match(source, /const detailVisible = ref\(false\)/u)
  assert.match(source, /const detailOrder = shallowRef<SalesOrderListItemDto \| null>\(null\)/u)
  assert.match(source, /function openSalesOrderDetail\(order: SalesOrderListItemDto\): void/u)
  assert.match(source, /:aria-label="`\$\{row\.orderNo\}：详情`"/u)
  assert.match(source, /@click="openSalesOrderDetail\(row\)"/u)
  assert.match(source, /<SalesOrderDetailDrawer/u)
  assert.match(source, /v-model="detailVisible"/u)
  assert.match(source, /:order="detailOrder"/u)
  assert.match(source, /:currencies="currencyCatalog\.currencies\.value"/u)
  assert.match(source, /key: 'issuerUserId'[\s\S]*?label: '出单人'/u)
  assert.match(source, /issuerUserId[\s\S]*?buildListQuery/u)
  assert.doesNotMatch(source, /key: '(?:orderStatus|fulfillmentStatus)'/u)
})

test('销售订单列表通过路由视图模式和状态工具栏切换待办与全部订单', async () => {
  const source = await readFile(new URL('index.vue', ROOT), 'utf8')
  const headerStart = source.indexOf('<FaPageHeader')
  const toolbarStart = source.indexOf('<QsStatusSwitchToolbar')
  const tableStart = source.indexOf('<QsGenericTable\n', toolbarStart)

  assert.match(source, /defineProps<[\s\S]*?viewMode\?: SalesOrderListViewMode/u)
  assert.match(source, /import QsStatusSwitchToolbar from '@\/components\/business\/QsStatusSwitchToolbar\/index\.vue'/u)
  assert.match(source, /getSalesOrderStatusItems/u)
  assert.match(source, /normalizeSalesOrderStatusSelection/u)
  assert.match(source, /statusSelection: selectedStatus\.value/u)
  assert.match(source, /view: props\.viewMode/u)
  assert.match(source, /route\.query\.status/u)
  assert.match(source, /router\.push\(\{ query: nextQuery \}\)/u)
  assert.match(source, /function ensureCanonicalSalesOrderStatusQuery\(\): boolean/u)
  assert.match(source, /onMounted\(\(\) => \{[\s\S]*?ensureCanonicalSalesOrderStatusQuery\(\)[\s\S]*?scheduleQueryRefresh\(true\)/u)
  assert.match(source, /viewMode === 'pending'[\s\S]*?'待办订单'[\s\S]*?'全部订单'/u)
  assert.ok(headerStart >= 0, '应存在页面头')
  assert.ok(toolbarStart > headerStart, '状态切换工具栏应位于页面头之后')
  assert.ok(tableStart > toolbarStart, '订单表格应位于状态切换工具栏之后')
  assert.match(source, /v-model="selectedStatus"/u)
  assert.match(source, /:items="statusItems"/u)
  // 状态分桶已交给服务端单条 OR 谓词，页面不再合并多次全量查询。
  assert.doesNotMatch(source, /loadSalesOrderPage/u)
  assert.doesNotMatch(source, /deduplicateSalesOrderItems/u)
})

test('销售全部与待办状态工具栏使用服务端全量计数', async () => {
  const source = await readFile(new URL('index.vue', ROOT), 'utf8')

  assert.match(source, /salesOrdersApi\.statusCounts/u)
  assert.match(source, /withStatusSwitchCounts/u)
  assert.match(source, /buildSalesOrderStatusCountsQuery/u)
  assert.match(source, /let countRequestVersion = 0/u)
  assert.match(source, /countAbortController/u)
  assert.match(source, /selectedValue: selectedStatus\.value/u)
  assert.match(source, /selectedCount: loading\.value \? undefined : total\.value/u)
})

test('销售订单列表在搜索框前复用日期范围筛选并传递订单日期查询', async () => {
  const source = await readFile(new URL('index.vue', ROOT), 'utf8')
  const tableStart = source.indexOf('<QsGenericTable')
  const queryLeadingStart = source.indexOf('<template #query-leading>', tableStart)
  const dateFilterStart = source.indexOf('<QsDateRangeFilter', queryLeadingStart)

  assert.match(source, /import type \{ CalendarDateRangeValue \} from '@fantastic-admin\/components'/u)
  assert.match(source, /import QsDateRangeFilter from '@\/components\/business\/QsDateRangeFilter\/index\.vue'/u)
  assert.match(source, /const dateRange = shallowRef<CalendarDateRangeValue>/u)
  assert.ok(tableStart >= 0, '应存在销售通用表格')
  assert.ok(queryLeadingStart > tableStart, '销售日期筛选应进入通用表格查询前置插槽')
  assert.ok(dateFilterStart > queryLeadingStart, '查询前置插槽应渲染日期筛选组件')
  assert.match(source, /calendar-label="出单日期范围"/u)
  assert.match(source, /placeholder="出单日期范围"/u)
  assert.match(source, /@complete="handleDateRangeComplete"/u)
  assert.match(source, /@clear="clearDateRange"/u)
  assert.match(source, /orderDateFrom: dateRange\.value\.start\.toString\(\)/u)
  assert.match(source, /orderDateTo: dateRange\.value\.end\.toString\(\)/u)
  assert.match(source, /function handleDateRangeComplete\(\): void \{[\s\S]*?page\.value = 1[\s\S]*?scheduleQueryRefresh\(true\)/u)
  assert.match(source, /function clearDateRange\(\): void \{[\s\S]*?dateRange\.value = \{ end: undefined, start: undefined \}[\s\S]*?page\.value = 1[\s\S]*?scheduleQueryRefresh\(true\)/u)
})

test('销售订单列表使用十五个复合列并展示服务端全量筛选汇总', async () => {
  const source = await readFile(new URL('index.vue', ROOT), 'utf8')
  const columnsStart = source.indexOf('const columns:')
  const columnsEnd = source.indexOf('function enumFilter', columnsStart)
  const columnsSource = source.slice(columnsStart, columnsEnd)
  const productCellStart = source.indexOf('<template #cell-productSummary')
  const productCellEnd = source.indexOf('<template #cell-priceSummary', productCellStart)
  const productCellSource = source.slice(productCellStart, productCellEnd)
  const desktopAmountStart = source.indexOf('<template #cell-priceSummary')
  const desktopAmountEnd = source.indexOf('<template #cell-paymentStatusSummary', desktopAmountStart)
  const desktopAmountSource = source.slice(desktopAmountStart, desktopAmountEnd)
  const mobileProductStart = source.indexOf('<dt class="qs-type-compact-label mb-1">\n                  产品')
  const mobileProductEnd = source.indexOf('<dt class="qs-type-compact-label mb-1">\n                  售价', mobileProductStart)
  const mobileProductSource = source.slice(mobileProductStart, mobileProductEnd)
  const mobileAmountStart = mobileProductEnd
  const mobileAmountEnd = source.indexOf('<dt class="qs-type-compact-label mb-1">\n                  付款状态', mobileAmountStart)
  const mobileAmountSource = source.slice(mobileAmountStart, mobileAmountEnd)
  const mobilePaymentStart = mobileAmountEnd
  const mobilePaymentEnd = source.indexOf('<dt class="qs-type-compact-label mb-1">\n                  订单状态', mobilePaymentStart)
  const mobilePaymentSource = source.slice(mobilePaymentStart, mobilePaymentEnd)
  const summaryMatrixStart = source.indexOf('data-testid="sales-order-summary-matrix"')
  const summaryMatrixEnd = source.indexOf('<template #mobile-row', summaryMatrixStart)
  const summaryMatrixSource = source.slice(summaryMatrixStart, summaryMatrixEnd)
  const orderCellStart = source.indexOf('<template #cell-orderSummary')
  const orderCellEnd = source.indexOf('<template #cell-issuerSummary', orderCellStart)
  const orderCellSource = source.slice(orderCellStart, orderCellEnd)
  const mobileRowStart = source.indexOf('<template #mobile-row')
  const mobileDetailsStart = source.indexOf('<dl class="m-0 gap-x-4 gap-y-4 grid grid-cols-2">', mobileRowStart)
  const mobileCustomerStart = source.indexOf('                  客户', mobileRowStart)
  const mobileHeaderSource = source.slice(mobileRowStart, mobileDetailsStart)
  const mobileIssuerSource = source.slice(mobileDetailsStart, mobileCustomerStart)

  assert.ok(columnsStart >= 0 && columnsEnd > columnsStart, '应存在稳定的销售订单列定义')
  assert.ok(productCellStart >= 0 && productCellEnd > productCellStart, '应存在桌面端产品列插槽')
  assert.ok(desktopAmountStart >= 0 && desktopAmountEnd > desktopAmountStart, '应存在桌面端金额列插槽')
  assert.ok(mobileProductStart >= 0 && mobileProductEnd > mobileProductStart, '应存在窄屏端产品区域')
  assert.ok(mobileAmountStart >= 0 && mobileAmountEnd > mobileAmountStart, '应存在窄屏端金额区域')
  assert.ok(mobilePaymentStart >= 0 && mobilePaymentEnd > mobilePaymentStart, '应存在窄屏端付款状态区域')
  assert.ok(summaryMatrixStart >= 0 && summaryMatrixEnd > summaryMatrixStart, '应存在独立的金额汇总矩阵')
  assert.ok(orderCellStart >= 0 && orderCellEnd > orderCellStart, '订单列与出单人列应保持独立')
  assert.ok(mobileRowStart >= 0 && mobileDetailsStart > mobileRowStart, '应存在窄屏订单摘要头部')
  assert.ok(mobileCustomerStart > mobileDetailsStart, '应存在窄屏出单人与客户区域')
  assert.equal(columnsSource.match(/\bid:/gu)?.length, 15)
  assert.match(columnsSource, /id: 'customerSummary', minWidth: 300/u)
  assert.match(columnsSource, /id: 'issuerSummary', minWidth: 180, title: '出单人'/u)
  for (const columnId of [
    'orderSummary',
    'issuerSummary',
    'customerSummary',
    'productSummary',
    'priceSummary',
    'discountRateSummary',
    'termsSummary',
    'collectionSummary',
    'paymentRecordsSummary',
    'paymentStatusSummary',
    'orderStatusSummary',
    'documentSummary',
    'remarkSummary',
    'changeRecordsSummary',
    'auditSummary',
  ]) {
    assert.match(columnsSource, new RegExp(`id: '${columnId}'`, 'u'))
    assert.match(source, new RegExp(`#cell-${columnId}`, 'u'))
  }

  assert.match(source, /import ImageGroup from '@\/components\/base\/ImageGroup\/index\.vue'/u)
  assert.match(source, /import QsPersonDisplay from '@\/components\/business\/QsPersonDisplay\/index\.vue'/u)
  assert.match(source, /import QsGoodTooltipContent from '@\/components\/business\/QsGoodTooltip\/QsGoodTooltipContent\.vue'/u)
  assert.match(source, /import DateTimeDisplay from '@\/components\/base\/DateTimeDisplay\/index\.vue'/u)
  assert.match(source, /import \{ resolveMoneyDiscountRate \} from '@\/components\/base\/MoneyInput\/logic'/u)
  assert.match(source, /import QsTableStackedCell from '@\/components\/business\/QsGenericTable\/QsTableStackedCell\.vue'/u)
  assert.match(source, /import QsTableStackedLine from '@\/components\/business\/QsGenericTable\/QsTableStackedLine\.vue'/u)
  assert.match(source, /response\.data\.summariesByCurrency/u)
  assert.match(source, /<template #summary>/u)
  assert.match(source, /data-testid="sales-order-summary-matrix"/u)
  assert.match(source, /data-testid="sales-order-summary-desktop"/u)
  assert.match(source, /data-testid="sales-order-summary-mobile"/u)
  assert.match(source, /scope="colgroup"[^>]*colspan="2"[^>]*>\s*售价/u)
  assert.match(source, /scope="colgroup"[^>]*colspan="2"[^>]*>\s*付款约定/u)
  assert.match(source, /scope="colgroup"[^>]*colspan="2"[^>]*>\s*收款/u)
  assert.match(source, /v-for="summary in summariesByCurrency"/u)
  assert.match(source, /colspan="7"/u)
  assert.match(source, /formatSalesOrderSummaryAmount\(/u)
  assert.equal(summaryMatrixSource.match(/qs-type-data-emphasis text-foreground/gu)?.length, 12)
  assert.doesNotMatch(summaryMatrixSource, /text-(?:primary|destructive)/u)
  assert.doesNotMatch(source, /:summary-values="summaryValues"/u)
  assert.doesNotMatch(source, /#summary-(?:orderSummary|priceSummary|termsSummary|collectionSummary)/u)
  assert.doesNotMatch(columnsSource, /summary:/u)
  assert.match(source, /buildSalesOrderCustomerCopyText\(/u)
  assert.match(source, /<CopyCellButton[^>]*label="客户信息"[^>]*:text="buildSalesOrderCustomerCopyText\(row\.original\)"/u)
  assert.match(source, /productImageItems\(/u)
  assert.match(source, /resolveProductPreview\(/u)
  assert.match(source, /data-testid="sales-order-mobile-summary"/u)
  assert.match(source, /#cell-issuerSummary[\s\S]*?<QsPersonDisplay[\s\S]*?:display-name="row\.original\.issuer\.displayName"[\s\S]*?size="md"/u)
  assert.doesNotMatch(orderCellSource, /issuer\.displayName/u)
  assert.doesNotMatch(mobileHeaderSource, /issuer\.displayName/u)
  assert.equal(source.match(/:class="currencyTagClass\(/gu)?.length, 2)
  assert.equal(source.match(/class="qs-type-status-tag px-1\.5 py-0 shrink-0 !text-\[10px\] !leading-4"/gu)?.length, 2)
  assert.match(source, /TWD'[\s\S]*?border-emerald-500/u)
  assert.match(source, /border-blue-500/u)
  assert.ok(
    orderCellSource.indexOf('currencyTagClass(row.original.currencyCode)')
    < orderCellSource.indexOf('{{ row.original.orderDate }}'),
    '桌面订单列的币种标签应位于出单日期前',
  )
  assert.ok(
    mobileHeaderSource.indexOf('currencyTagClass(row.currencyCode)')
    < mobileHeaderSource.indexOf('{{ row.orderDate }}'),
    '窄屏订单摘要的币种标签应位于出单日期前',
  )
  assert.match(mobileIssuerSource, /出单人[\s\S]*?<QsPersonDisplay[\s\S]*?:display-name="row\.issuer\.displayName"[\s\S]*?size="md"/u)
  for (const productSource of [productCellSource, mobileProductSource]) {
    assert.match(productSource, /<ImageGroup/u)
    assert.match(productSource, /:max-count="3"/u)
    assert.match(productSource, /:size="40"/u)
    assert.match(productSource, /<template #tooltip="\{ item, index, total: imageTotal \}">/u)
    assert.match(productSource, /<QsGoodTooltipContent/u)
    assert.doesNotMatch(productSource, /lineCount|totalQuantity|catalogCount|customCount|lineSubtotalAmount/u)
  }
  const paymentRecordsCell = source.match(
    /#cell-paymentRecordsSummary[\s\S]*?<\/template>/u,
  )?.[0] ?? ''
  assert.match(source, /accessorKey: 'paymentRecordCount', align: 'right', id: 'paymentRecordsSummary', minWidth: 180, title: '收款申请记录'/u)
  assert.match(paymentRecordsCell, /v-for="item in paymentRecordRows\(row\.original\)"/u)
  assert.match(paymentRecordsCell, /openRecordsModal\('payments', row\.original, item\.tab\)/u)
  assert.match(paymentRecordsCell, /justify-end/u)
  assert.equal(source.match(/text-muted-foreground shrink-0 size-3/gu)?.length, 2)
  assert.doesNotMatch(source, /opacity-0[^"]*group-hover:opacity-100/u)
  assert.match(source, /function paymentRecordRows\(order: SalesOrderListItemDto\)/u)
  assert.match(source, /label: '有效'/u)
  assert.match(source, /label: '待审'/u)
  assert.match(source, /text-amber-700 dark:text-amber-300/u)
  assert.equal(source.match(/text-primary' : 'text-foreground'/gu)?.length, 1)
  assert.equal(source.match(/text-amber-700 dark:text-amber-300' : 'text-foreground'/gu)?.length, 1)
  assert.equal(source.match(/class="text-xs text-foreground">项记录/gu)?.length, 2)
  assert.match(source, /v-for="item in paymentRecordRows\(row\)"/u)
  assert.match(source, /openRecordsModal\('payments', row, item\.tab\)/u)
  assert.match(source, /:initial-receipt-tab="recordsModalInitialReceiptTab"/u)
  assert.match(source, /#cell-documentSummary[\s\S]*?documentSummary\.count[\s\S]*?openRecordsModal\('documents'/u)
  assert.match(source, /#cell-remarkSummary[\s\S]*?<FaTooltip[\s\S]*?row\.original\.remark/u)
  assert.match(source, /#cell-changeRecordsSummary[\s\S]*?changeRecordCount[\s\S]*?openRecordsModal\('changes'/u)
  assert.match(source, /const actionColumn = computed<QsGenericTableActionColumn>/u)
  assert.match(source, /resolveActionColumnWidth\(actions\)/u)
  assert.match(source, /pendingSlotActionKey\(selectedStatus\.value\)/u)
  assert.match(source, /\{ chars: 2, kind: 'text' \},\s*\{ chars: 2, kind: 'text' \},\s*\{ kind: 'icon' \}/u)
  assert.match(source, /:action-column="actionColumn"/u)
  assert.match(source, /<FaDropdown[\s\S]*?detailMenuItems\(row\)[\s\S]*?align="end"/u)
  assert.match(source, /<template #actions="\{ row \}">[\s\S]*?编辑[\s\S]*?<template v-else>[\s\S]*?v-for="action in pendingSlotActions\(row\)"/u)
  assert.match(source, /function pendingSlotActions\([\s\S]*?props\.viewMode !== 'pending'[\s\S]*?return \[\]/u)
  assert.match(source, /resolvePendingSalesOrderActionSlot/u)
  assert.match(source, /handleSalesOrderRowAction\(action, row\)/u)
  assert.match(source, /v-if="canCancelOrders"[\s\S]*?salesOrderCancelBlockedReason\(row\)[\s\S]*?取消[\s\S]*?openSalesOrderCancel\(row\)/u)
  assert.match(source, /:disabled="salesOrderCancelBlockedReason\(row\) !== null"/u)
  assert.match(source, /activePurchaseOrderCount: order\.activePurchaseOrderCount/u)
  assert.match(source, /<SalesOrderCancelModal[\s\S]*?@cancelled="handleSalesOrderCancelled"/u)
  assert.match(source, /action\.key === 'RECORD_PAYMENT'[\s\S]*?openRecordsModal\('payments', order\)/u)
  assert.match(source, /action\.key === 'DELIVERY_RECEIPT'[\s\S]*?openRecordsAction\('receipt', order\)/u)
  assert.match(source, /action\.key === 'WAREHOUSE_RECEIPT'[\s\S]*?openWarehouseReceipt\(order\.id\)/u)
  assert.match(source, /<SalesOrderRecordsModal/u)
  assert.match(source, /:initial-action="recordsModalInitialAction"/u)
  assert.match(source, /#cell-priceSummary[\s\S]*?label="实际售价"[\s\S]*?row\.original\.agreedTotalAmount/u)
  assert.match(source, /#cell-priceSummary[\s\S]*?label="标准售价"[\s\S]*?row\.original\.standardSubtotalAmount/u)
  assert.match(columnsSource, /align: 'right',[\s\S]*?id: 'discountRateSummary',[\s\S]*?minWidth: 120,[\s\S]*?title: '折扣率'/u)
  assert.match(source, /function salesOrderDiscountRate\([\s\S]*?row\.agreedTotalAmount[\s\S]*?row\.standardSubtotalAmount/u)
  assert.match(source, /function discountRateTextClass\([\s\S]*?below[\s\S]*?text-destructive[\s\S]*?above[\s\S]*?text-primary[\s\S]*?text-foreground/u)
  assert.match(source, /function discountRateTrendIcon\([\s\S]*?below[\s\S]*?i-lucide:trending-down[\s\S]*?above[\s\S]*?i-lucide:trending-up[\s\S]*?i-lucide:move-right/u)
  assert.match(source, /#cell-discountRateSummary[\s\S]*?<FaIcon[\s\S]*?discountRateTrendIcon\(salesOrderDiscountRate\(row\.original\)\?\.trend\)[\s\S]*?formattedValue \?\? '—'/u)
  assert.match(mobileAmountSource, /折扣率[\s\S]*?<FaIcon[\s\S]*?discountRateTrendIcon\(salesOrderDiscountRate\(row\)\?\.trend\)[\s\S]*?formattedValue \?\? '—'/u)
  assert.equal(source.match(/\[font-weight:var\(--qs-type-weight-medium,500\)\]/gu)?.length, 2)
  assert.equal(source.match(/class="shrink-0 size-3\.5 stroke-2"/gu)?.length, 2)
  assert.match(source, /#cell-termsSummary[\s\S]*?label="定金"[\s\S]*?row\.original\.depositDueAmount/u)
  assert.match(source, /#cell-termsSummary[\s\S]*?label="尾款"[\s\S]*?row\.original\.balanceDueAmount/u)
  for (const amountSource of [desktopAmountSource, mobileAmountSource]) {
    assert.equal(amountSource.match(/<AmountDisplay/gu)?.length, 6)
    assert.doesNotMatch(amountSource, /!font-normal/u)
    assert.doesNotMatch(amountSource, /tone="(?:success|danger)"|:tone=/u)
    assert.doesNotMatch(amountSource, /weight="semibold"/u)
  }
  assert.doesNotMatch(source, /hasPositiveAmount/u)
  assert.match(source, /#cell-paymentStatusSummary[\s\S]*?paymentStatusLabel\(row\.original\.paymentStatus\)/u)
  assert.match(source, /import \{[\s\S]*?calculateSalesOrderPaymentProgress[\s\S]*?\} from '.\/sales-order-list\.logic'/u)
  assert.equal(source.match(/<FaProgress/gu)?.length, 2)
  assert.match(source, /function paymentProgress\([\s\S]*?row\.receivedAmount[\s\S]*?row\.agreedTotalAmount/u)
  assert.match(source, /function paymentProgressClass\([\s\S]*?UNPAID[\s\S]*?bg-muted-foreground[\s\S]*?PARTIALLY_PAID[\s\S]*?bg-amber-500[\s\S]*?PAID[\s\S]*?bg-primary/u)
  assert.match(source, /#cell-paymentStatusSummary[\s\S]*?<FaTag[\s\S]*?<FaProgress[\s\S]*?paymentProgress\(row\.original\)\?\.progressValue[\s\S]*?formattedPercentage/u)
  assert.match(mobilePaymentSource, /付款状态[\s\S]*?<FaTag[\s\S]*?<FaProgress[\s\S]*?paymentProgress\(row\)\?\.progressValue[\s\S]*?formattedPercentage/u)
  assert.match(source, /#cell-orderStatusSummary[\s\S]*?orderStatusLabel\(row\.original\.orderStatus\)[\s\S]*?fulfillmentStatusLabel\(row\.original\.fulfillmentStatus\)/u)
  assert.equal(source.match(/:class="paymentStatusTagClass\(/gu)?.length, 2)
  assert.equal(source.match(/:class="orderStatusTagClass\(/gu)?.length, 2)
  assert.equal(source.match(/:class="fulfillmentStatusTagClass\(/gu)?.length, 2)
  assert.match(source, /UNPAID: '.*text-destructive'/u)
  assert.match(source, /PARTIALLY_PAID: '.*text-amber-700/u)
  assert.match(source, /PAID: '.*text-primary'/u)
  assert.match(source, /CONFIRMED: '.*text-primary'/u)
  assert.match(source, /PENDING_RECONCILIATION: '.*text-amber-700/u)
  assert.match(source, /COMPLETED: '.*text-primary'/u)
  assert.match(source, /CANCELLED: '.*text-destructive'/u)
  assert.match(source, /PENDING: '.*text-muted-foreground/u)
  assert.match(source, /PREPARING: '.*text-amber-700/u)
  assert.match(source, /LAND_TRANSIT: '.*text-sky-700/u)
  assert.match(source, /WAREHOUSE_ARRIVED: '.*text-teal-700/u)
  assert.match(source, /SEA_TRANSIT: '.*text-blue-700/u)
  assert.match(source, /SIGNED: '.*text-primary/u)
  assert.doesNotMatch(source, /SHIPPED/u)
  assert.doesNotMatch(source, /该订单状态尚未进入当前数据契约/u)
  for (const amountField of [
    'agreedTotalAmount',
    'standardSubtotalAmount',
    'depositDueAmount',
    'balanceDueAmount',
    'receivedAmount',
    'outstandingAmount',
  ]) {
    assert.match(source, new RegExp(`summary\\.${amountField}`, 'u'))
  }
  assert.match(source, /row\.documentSummary\.count/u)
  assert.match(source, /row\.depositDueAmount/u)
  assert.match(source, /row\.balanceDueAmount/u)
  assert.match(source, /row\.createdAt/u)
  assert.match(source, /row\.updatedAt/u)
})

test('第一步基础信息提供新订单与补发配件开关，并说明补发配件不发送提交通知', async () => {
  const source = await readFile(new URL('create.vue', ROOT), 'utf8')
  const baseStepStart = source.indexOf('data-testid="sales-order-step-base"')
  const baseStepSource = source.slice(
    baseStepStart,
    source.indexOf('data-testid="sales-order-step-customer"'),
  )

  assert.ok(baseStepStart >= 0, '应存在第一步基础信息区块')
  assert.match(baseStepSource, /name="isReplacementParts"/u)
  assert.match(baseStepSource, /label="订单类型"/u)
  assert.match(baseStepSource, /<FaSwitch/u)
  // 开关只切换布尔值，不允许把 undefined 当成开启。
  assert.match(baseStepSource, /formModel\.isReplacementParts = \$event === true/u)
  assert.match(baseStepSource, /不发送销售订单提交通知/u)
  assert.match(baseStepSource, /新订单/u)
  assert.match(baseStepSource, /补发配件/u)
})

test('销售订单编号列使用点击复制文本并按文本宽度收紧', async () => {
  const source = await readFile(new URL('index.vue', ROOT), 'utf8')
  // 订单列第二行在币种与出单日期之后可能追加“补发配件”标签，宽度随之放宽。
  assert.match(source, /id: 'orderSummary',[\s\S]*?minWidth: 210/u)
  assert.match(source, /<QsCopyableText label="订单编号" :text="row\.original\.orderNo" \/>/u)
  assert.doesNotMatch(source, /<CopyCellButton label="订单编号"/u)
})

test('补发配件标签只在补发配件订单上出现在订单列与详情抽屉头部', async () => {
  const [listSource, drawerSource] = await Promise.all([
    readFile(new URL('index.vue', ROOT), 'utf8'),
    readFile(
      new URL('../../src/components/business/QsSalesOrderDrawer/index.vue', import.meta.url),
      'utf8',
    ),
  ])

  assert.match(listSource, /v-if="row\.original\.isReplacementParts"[\s\S]*?补发配件/u)
  assert.match(drawerSource, /v-if="currentOrder\.isReplacementParts"[\s\S]*?salesOrderDesc\.orderTypes\.REPLACEMENT_PARTS/u)
})

test('全部销售订单通过统一编辑弹窗提供订单信息与产品修改入口', async () => {
  const [source, modalSource, panelSource] = await Promise.all([
    readFile(new URL('index.vue', ROOT), 'utf8'),
    readFile(new URL('sales-order-edit-modal.vue', ROOT), 'utf8'),
    readFile(
      new URL('../../src/components/business/QsSalesOrderProductsEditorModal/Panel.vue', import.meta.url),
      'utf8',
    ),
  ])

  assert.match(source, /import SalesOrderEditModal/u)
  assert.match(source, /const canUpdateProducts = computed\(\(\) => auth\('sales-orders:update'\)\)/u)
  assert.match(source, /v-if="canUpdateProducts"[\s\S]*?编辑/u)
  assert.match(source, /@click="openSalesOrderEdit\(row\)"/u)
  assert.match(source, /@saved="handleSalesOrderEditSaved"/u)
  // 产品编辑已内嵌进统一弹窗，列表页不再挂载独立的产品弹窗。
  assert.doesNotMatch(source, /QsSalesOrderProductsEditorModal/u)
  assert.doesNotMatch(source, /productEditContext/u)

  // 编辑弹窗使用与产品编辑器一致的大尺寸，产品行与价格对照表才有足够宽度。
  assert.match(modalSource, /size="3xl"/u)
  assert.match(modalSource, /sm:!max-w-\[90rem\]/u)
  // 页签改用铺满宽度的状态切换组件，不再使用 FaTabs；业务组件必须显式 import，
  // 否则 Vue 解析不到组件，页签会整块不渲染。
  assert.match(modalSource, /import QsStatusSwitchToolbar from '@\/components\/business\/QsStatusSwitchToolbar\/index\.vue'/u)
  assert.match(modalSource, /<QsStatusSwitchToolbar/u)
  assert.match(modalSource, /stretch/u)
  assert.doesNotMatch(modalSource, /<FaTabs/u)

  // 产品上下文、选项与保存都收敛到编辑弹窗，并复用同一份面板与复核流程。
  assert.match(modalSource, /QsSalesOrderProductsEditorPanel/u)
  assert.match(modalSource, /salesOrdersApi\.productEditContext/u)
  assert.match(modalSource, /salesOrdersApi\.productEditOptions/u)
  assert.match(modalSource, /salesOrdersApi\.updateProducts/u)
  assert.match(modalSource, /toast\.success\('销售订单产品已更新'\)/u)
  assert.match(modalSource, /tab === 'products'/u)
  assert.match(modalSource, /productLoaded/u)
  assert.match(modalSource, /emit\('saved'\)/u)
  assert.match(panelSource, /检查并确认修改/u)
  assert.match(panelSource, /确认调整定金并保存/u)
  assert.match(panelSource, /quantity-minimum-reached/u)
})

test('销售订单记录弹窗按需读取详情并分开展示收款、凭证与变更记录', async () => {
  const source = await readFile(new URL('sales-order-records-modal.vue', ROOT), 'utf8')
  const headerExtraStart = source.indexOf('<template #header-extra>')
  const headerExtraEnd = source.indexOf('</template>', headerExtraStart)
  const headerExtraSource = source.slice(headerExtraStart, headerExtraEnd)
  const documentsStart = source.indexOf('<section v-else-if="kind === \'documents\'"')
  const documentsEnd = source.indexOf('<section v-else-if="kind === \'changes\'"', documentsStart)
  const documentsSource = source.slice(documentsStart, documentsEnd)

  // 记录弹窗与表外收款取消确认弹窗各一个；旧的独立收付款/签收弹窗状态已收口。
  assert.equal(source.match(/<QsGenericModal/gu)?.length, 2)
  assert.match(source, /salesOrdersApi\.getById/u)
  assert.match(source, /kind === 'payments'/u)
  assert.match(source, /kind === 'documents'/u)
  assert.match(source, /kind === 'changes'/u)
  assert.match(source, /payment\.voidedAt/u)
  assert.match(source, /salesReceipt\.submit/u)
  assert.doesNotMatch(headerExtraSource, /货物签收|openReceiptModal|canSubmitDeliveryReceipt/u)
  assert.match(source, /<QsDictionarySelect/u)
  assert.match(source, /dictionary-code="payment\.method"/u)
  assert.match(source, /v-model="paymentMethod"/u)
  assert.match(source, /:currency-selectable="false"/u)
  assert.doesNotMatch(source, /paymentModalVisible|receiptModalVisible/u)
  assert.match(source, /salesReceiptsApi\.submit/u)
  assert.match(source, /salesOrdersApi\.submitDeliveryReceipt/u)
  assert.match(source, /previousOrderStatus/u)
  assert.match(source, /response\.data\.orderStatus === 'PENDING_RECONCILIATION'/u)
  assert.match(source, /订单已签收且已付清，已自动进入待对账/u)
  assert.match(source, /salesReceipt\.submitted/u)
  assert.match(source, /签收单上传成功，订单及全部货件已签收/u)
  assert.doesNotMatch(source, /签收单上传成功，订单进度保持不变/u)
  assert.match(source, /提交后作为订单级凭证保存，并自动将订单进度更新为已签收/u)
  assert.match(source, /data-testid="sales-order-delivery-receipt-input"/u)
  assert.match(source, /:accept="IMAGE_ONLY_ACCEPT"/u)
  assert.match(source, /target === 'payment' \? 'PAYMENT_VOUCHER' : 'DELIVERY_RECEIPT'/u)
  assert.match(source, /buildSalesOrderPaymentRequest/u)
  assert.match(source, /buildSalesOrderDeliveryReceiptRequest/u)
  // 新增表外收款不预填收款类型与收款时间，两项都必须由用户主动选择。
  assert.match(source, /const paymentType = ref<SalesOrderPaymentDraft\['paymentType'\]>\(null\)/u)
  assert.doesNotMatch(source, /paymentType\.value = 'DEPOSIT'/u)
  assert.doesNotMatch(source, /currentDateTimeValue\('minute'\)/u)
  assert.match(source, /placeholder="请选择收款类型"/u)
  assert.match(source, /placeholder="请选择收款时间"/u)
  assert.match(source, /payment\.voucher\.contentUrl/u)
  assert.match(source, /class="qs-type-data-emphasis text-primary font-semibold/u)
  // 表内代收的收款：类型与来源标签固定，且没有凭证文件时走「无凭证」分支。
  assert.match(source, /COD_BALANCE: '代收尾款'/u)
  assert.match(source, /paymentOriginLabel\(payment\.origin\)/u)
  assert.match(source, /COD_SETTLEMENT: '表内代收'/u)
  assert.match(source, /v-if="payment\.voucher"[\s\S]*?<p v-else[\s\S]{0,80}?无收款凭证/u)
  assert.doesNotMatch(source, /referenceNo|参考编号/u)
  assert.match(source, /document\.detachedAt === null/u)
  // 列表缩略位下发派生缩略图，原件仍是失败时的回退与预览地址。
  assert.match(documentsSource, /<FaImagePreview[\s\S]*?v-if="document\.mediaType === 'IMAGE'"[\s\S]*?:src="mediaThumbnailUrl\(document\.contentUrl\) \?\? document\.contentUrl"/u)
  assert.match(documentsSource, /<template #error>/u)
  assert.match(documentsSource, /<a[\s\S]*?v-else/u)
  assert.doesNotMatch(documentsSource, /<img/u)
  assert.match(documentsSource, /documentAssociationLabel\(document\)/u)
  assert.match(documentsSource, /documentTypeTagClass\(document\.documentType\)/u)
  assert.doesNotMatch(documentsSource, /未关联收款记录/u)
  assert.match(source, /<FaTabs/u)
  assert.match(source, /变更记录（\$\{detail\.value\?\.statusHistory\.length \?\? 0\}）/u)
  assert.match(source, /金额变更（\$\{detail\.value\?\.amountRevisions\.length \?\? 0\}）/u)
  assert.match(source, /#status/u)
  assert.match(source, /#amount/u)
  assert.match(source, /splitSalesOrderPaymentStatusReason\(optionalText\(history\.reason\)\)/u)
  assert.match(source, /received: 'text-emerald-700 dark:text-emerald-300 font-semibold'/u)
  assert.match(source, /outstanding: 'text-destructive font-semibold'/u)
  assert.match(source, /@click="loadDetail"/u)
  assert.match(source, /每笔收款必须上传且只能上传一份凭证/u)
  assert.doesNotMatch(source, /暂不自动更新订单进度/u)
  assert.match(source, /v-model="deliveryReceiptRemark"/u)
  assert.match(source, /name="deliveryReceiptRemark"/u)
  assert.match(source, /:maxlength="500"/u)
  assert.match(source, /buildSalesOrderDeliveryReceiptRequest\([\s\S]*?deliveryReceiptRemark\.value/u)
  assert.match(source, /LAND_TRANSIT: '陆运中'/u)
  assert.match(source, /WAREHOUSE_ARRIVED: '已到仓'/u)
  assert.match(source, /SEA_TRANSIT: '海运中'/u)
  assert.doesNotMatch(source, /SHIPPED/u)
})

test('新增页使用四步表单与独立双栏实时订单详情', async () => {
  const source = await readFile(new URL('create.vue', ROOT), 'utf8')

  assert.match(source, /parseSalesOrderCurrency\(route\.query\.currency\)/)
  assert.match(source, /<QsDateTimeField/)
  assert.match(source, /precision="date"/)
  assert.match(source, /disable-future/)
  assert.match(source, /resolveSalesOrderIssuerLabel\(/)
  assert.match(source, /appAccountStore\.account/)
  assert.match(source, /<QsRegionSelector/)
  assert.match(source, /data-testid="sales-order-region-selector"/u)
  assert.match(source, /<SalesOrderLines/)
  assert.doesNotMatch(source, /name="productSearchKeyword"/u)
  assert.doesNotMatch(source, />\s*搜索产品\s*</u)
  assert.match(source, /<MoneyInput/g)
  assert.match(source, /salesOrdersApi\.uploadTemporaryDocument/)
  assert.match(source, /:accept="IMAGE_ONLY_ACCEPT"/u)
  assert.match(source, /salesOrdersApi\.create/)
  assert.match(source, /beginSalesOrderSubmission/)
  assert.match(source, /useTemplateRef<FormExpose<SalesOrderFormModel>>\('formRef'\)/u)
  assert.match(source, /formRef\.value\?\.setFieldError\(/u)
  assert.match(source, /const appliedFormErrorFields = new Set<string>\(\)/u)
  assert.match(source, /for \(const field of appliedFormErrorFields\)[\s\S]*?setFieldError\(field, undefined\)/u)
  assert.match(source, /ref="formRef"/u)
  assert.match(source, /name="region"[\s\S]*?:auto-bind="false"[\s\S]*?<QsRegionSelector/u)
  assert.match(source, /使用相同请求重新确认/)
  assert.match(source, /const activeStep = ref/)
  assert.match(source, /<FaSteps[^>]*v-model="activeStep"/u)
  assert.match(source, /订单基础信息/)
  assert.match(source, /客户与地址/)
  assert.match(source, /产品明细与销售信息/)
  assert.match(source, /出单凭证/)
  assert.match(source, /data-testid="sales-order-step-products-sales"[\s\S]*?<SalesOrderLines[\s\S]*?title="销售与付款信息"/u)
  assert.match(source, /title="销售与付款信息"[\s\S]*?content-class="gap-4 grid grid-cols-1 md:grid-cols-3"/u)
  assert.match(source, /name="agreedTotalAmount"[\s\S]*?name="depositDueAmount"[\s\S]*?name="balanceDueAmount"/u)
  assert.match(source, /import QsSalesOrderDesc from '@\/components\/business\/QsSalesOrderDesc\/index\.vue'/u)
  assert.match(source, /import QsGenericDrawer from '@\/components\/business\/QsGenericDrawer\/index\.vue'/u)
  assert.match(source, /data-testid="sales-order-create-layout"/u)
  assert.match(source, /grid-template-columns: minmax\(0, calc\(100% - 31\.5rem\)\) minmax\(0, 30rem\)/u)
  assert.match(source, /data-testid="sales-order-create-form-column"/u)
  assert.match(source, /data-testid="sales-order-create-summary-column"/u)
  assert.match(source, /class="sales-order-summary-column min-w-0 self-stretch"/u)
  assert.match(source, /\.sales-order-create-layout--form \.sales-order-summary-column \{[\s\S]*?height: 100%;[\s\S]*?min-height: calc\(100dvh - var\(--sales-order-sticky-top\) - 1rem\);[\s\S]*?max-height: none;[\s\S]*?contain: size;/u)
  assert.match(source, /\.sales-order-create-layout--form \.sales-order-summary-shell \{[\s\S]*?height: 100%;[\s\S]*?min-height: 0;/u)
  assert.match(source, /\.sales-order-create-layout--form \.sales-order-summary-region \{[\s\S]*?flex: 1 1 auto;[\s\S]*?min-height: 0;[\s\S]*?overflow-y: auto;/u)
  assert.doesNotMatch(source, /\.sales-order-summary-column \{[\s\S]*?max-height: calc\(100dvh - var\(--sales-order-sticky-top\) - 1rem\);/u)
  const formEnd = source.indexOf('</FaForm>')
  const pageMainEnd = source.indexOf('</FaPageMain>', source.indexOf('<FaForm'))
  const summaryStart = source.indexOf('data-testid="sales-order-create-summary-column"')
  assert.ok(formEnd >= 0 && formEnd < summaryStart, '订单详情必须位于表单之外')
  assert.ok(pageMainEnd >= 0 && pageMainEnd < summaryStart, '订单详情必须位于表单面板之外')
  assert.match(source, /<QsSalesOrderDesc[\s\S]*?:model="salesOrderDescModel"[\s\S]*?:currencies="fixedCurrencies"/u)
  assert.match(
    source,
    /<QsSalesOrderDesc[\s\S]*?class="border-0 rounded-none shadow-none md:rounded-xl"/u,
    '销售订单详情抽屉在桌面端必须沿用共享组件的 rounded-xl',
  )
  assert.match(source, /<QsGenericDrawer[\s\S]*?data-testid="sales-order-details-drawer"/u)
  assert.match(source, /data-testid="sales-order-submit-confirmation"/u)
  assert.match(source, /确认提交销售订单？/u)
  assert.match(source, /返回检查/u)
  assert.match(source, /确认提交订单/u)
  assert.match(source, /const submitReady = computed/u)
  assert.match(source, /:disabled="!submitReady"/u)
  assert.doesNotMatch(source, /<FaForm[\s\S]*?@submit(?:\.|=)/u)
  assert.match(source, /function requestSubmitConfirmation\(\): void/u)
  assert.match(source, /async function confirmSubmitOrder\(\): Promise<void>/u)
  assert.match(source, /function requestSubmitConfirmation\(\): void \{[\s\S]*?!submitReady\.value[\s\S]*?return/u)
  assert.match(source, /function nextStep\(\): void \{[\s\S]*?clearGlobalFailure\(\)/u)
  assert.match(source, /function nextStep\(\): void \{[\s\S]*?replaceFieldErrors\(\{ \.\.\.fieldErrors\.value, \.\.\.result\.fieldErrors \}\)/u)
  assert.match(source, /const STEP_VALIDATION_MESSAGE = '请先完成并修正当前步骤的必填资料'/u)
  assert.match(
    source,
    /function nextStep\(\): void \{[\s\S]*?if \(!result\.valid\) \{[\s\S]*?toast\.warning\(STEP_VALIDATION_MESSAGE\)[\s\S]*?focusFirstSalesOrderError\(result\.fieldErrors\)[\s\S]*?return/u,
  )
  assert.match(
    source,
    /function enterSalesOrderReview\(\): void \{[\s\S]*?toast\.warning\('部分资料未通过校验，请修正后再进入订单核对'\)/u,
  )
  assert.doesNotMatch(source, /formError\.value = '部分资料未通过校验，请修正后再进入订单核对'/u)
  assert.match(source, /function nextStep\(\): void \{[\s\S]*?persistedStepErrors[\s\S]*?Object\.keys\(persistedStepErrors\)\.length > 0[\s\S]*?return/u)
  assert.match(source, /function replayUnknownResult\(\): void \{[\s\S]*?authEpoch !== appAccountStore\.authEpoch[\s\S]*?return/u)
  assert.match(source, /if \(canRead\.value\) \{[\s\S]*?router\.push[\s\S]*?else \{[\s\S]*?createSalesOrderSubmissionState\(\)/u)
  assert.match(source, /useMediaQuery\('\(min-width: 1280px\)'\)/u)
  assert.match(source, /async function waitForOverlayFocusRestore\(\): Promise<void> \{[\s\S]*?await nextTick\(\)[\s\S]*?await nextTick\(\)[\s\S]*?setTimeout[\s\S]*?requestAnimationFrame/u)
  assert.match(source, /async function runDeferredOverlayAction\(\): Promise<boolean> \{[\s\S]*?waitForOverlayFocusRestore\(\)[\s\S]*?openDiscardConfirmation\(\)/u)
  assert.match(source, /async function handleDetailsDrawerClosed\(\): Promise<void> \{[\s\S]*?runDeferredOverlayAction\(\)/u)
  assert.match(source, /ref="summaryRegionRef"/u)
  assert.match(source, /handleDetailsDrawerClosed[\s\S]*?isDesktopSummary\.value[\s\S]*?summaryRegionRef\.value\?\.focus/u)
  assert.match(source, /@closed="handleSubmitConfirmationClosed"/u)
  assert.match(source, /function restorePendingSubmissionFeedback\(\): void \{[\s\S]*?pendingSubmissionFeedback[\s\S]*?focusFirstSalesOrderError/u)
  assert.match(source, /handleSubmitConfirmationClosed[\s\S]*?restorePendingSubmissionFeedback\(\)/u)
  assert.match(source, /onBeforeRouteLeave\(\(\) => \{[\s\S]*?submission\.value\.phase === 'submitting'[\s\S]*?return false[\s\S]*?discardIntent\.value = submission\.value\.phase/u)
  assert.match(source, /discardIntent\.value = submission\.value\.phase === 'unknown'[\s\S]*?'unknown-abandon'[\s\S]*?: 'navigation'/u)
  assert.match(source, /intent === 'unknown-abandon'[\s\S]*?resetSalesOrderForm\(\)[\s\S]*?resolve\?\.\(true\)/u)
  assert.match(source, /function requestUnknownAbandon\(\): void \{[\s\S]*?deferDiscardUntilOverlayClosed\(\)[\s\S]*?openDiscardConfirmation\(\)/u)
  assert.match(source, /function requestSubmitConfirmation\(\): void \{[\s\S]*?createSurface\.value !== 'review'[\s\S]*?return/u)
  assert.match(source, /function openDetailsDrawer\(\): void \{[\s\S]*?detailsDrawerActive\.value = true[\s\S]*?detailsDrawerVisible\.value = true/u)
  assert.match(source, /function openSubmitConfirmation\(\): void \{[\s\S]*?submitConfirmationActive\.value = true[\s\S]*?submitConfirmVisible\.value = true/u)
  assert.match(source, /const discardActive = ref\(false\)/u)
  assert.match(source, /function clearFeedback\(path\?: string\): void \{[\s\S]*?Object\.keys\(next\)\.length === 0 \|\| formFailure\.value === null[\s\S]*?clearGlobalFailure\(\)/u)
  assert.match(source, /function handleAgreedTotalAmountUpdate\(\): void \{[\s\S]*?clearFeedback\('agreedTotalAmount'\)[\s\S]*?clearFeedback\('balanceDueAmount'\)/u)
  assert.match(source, /function handleDepositDueAmountUpdate\(\): void \{[\s\S]*?clearFeedback\('depositDueAmount'\)[\s\S]*?clearFeedback\('balanceDueAmount'\)/u)
  assert.doesNotMatch(source, /SalesOrderCreateReview/u)
  assert.doesNotMatch(source, /sales-order-step-review/u)
  assert.doesNotMatch(source, /SALES_ORDER_CREATE_REVIEW_STEP/u)
  assert.match(source, /resolveSalesOrderCreateStepForErrors\(/)
  assert.match(source, /validateSalesOrderCreateStep\(/)
  assert.match(source, /function nextStep\(\): void \{[\s\S]*?validateSalesOrderCreateStep\([\s\S]*?if \(!result\.valid\)[\s\S]*?return[\s\S]*?advanceToNextStep\(\)/u)
  assert.match(source, /function nextStep\(\): void \{[\s\S]*?persistedStepErrors[\s\S]*?requiresSalesOrderCashOnDeliveryConfirmation\([\s\S]*?openCashOnDeliveryConfirmation\(\)[\s\S]*?return[\s\S]*?advanceToNextStep\(\)/u)
  assert.match(source, /function openCashOnDeliveryConfirmation\(\): void \{[\s\S]*?cashOnDeliveryConfirmationActive\.value = true[\s\S]*?cashOnDeliveryConfirmVisible\.value = true/u)
  assert.match(source, /data-testid="sales-order-cash-on-delivery-confirmation"/u)
  assert.match(source, /定金为0，该笔订单是货到付款？/u)
  assert.match(source, /不是货到付款/u)
  assert.match(source, /确认货到付款/u)
  assert.match(source, /function rejectCashOnDelivery\(\): void \{[\s\S]*?cashOnDeliveryConfirmVisible\.value = false[\s\S]*?toast\.warning\('不是货到付款定金不可以为0'\)/u)
  assert.match(source, /function confirmCashOnDelivery\(\): void \{[\s\S]*?cashOnDeliveryConfirmVisible\.value = false[\s\S]*?advanceToNextStep\(\)/u)
  assert.match(source, /deferDiscardUntilOverlayClosed[\s\S]*?cashOnDeliveryConfirmVisible\.value \|\| cashOnDeliveryConfirmationActive\.value/u)
  assert.match(source, /stepNavigationRef\.value\?\.scrollIntoView\(\{ block: 'start' \}\)/u)
  assert.match(source, /createSalesOrderDocumentAutoTitle\(/)
  assert.match(source, /autoTitleTimestamp/)
  assert.match(source, /@update:model-value="handleCustomerNameUpdate"/u)
  assert.match(source, /formModel\.value\.issuanceVoucher = \{/u)
  assert.match(source, /出单凭证必传且只能上传一份/u)
  assert.doesNotMatch(source, /handleDocumentTypeUpdate|handleDocumentTitleUpdate/u)
  assert.doesNotMatch(source, /type="file"[^>]*multiple/u)
  assert.match(source, /createSalesOrderDocumentPreviewRegistry/u)
  assert.match(source, /documentPreviewRegistry\.register/u)
  assert.match(source, /documentPreviewRegistry\.release/u)
  assert.match(source, /documentPreviewRegistry\.clear/u)
  assert.doesNotMatch(source, /gradient|#[\dA-F]{3,8}/i)
})

test('第四步通过完整校验后进入独立全页核对态', async () => {
  const source = await readFile(new URL('create.vue', ROOT), 'utf8')

  assert.match(source, /type SalesOrderCreateSurface = 'form' \| 'review'/u)
  assert.match(source, /const createSurface = ref<SalesOrderCreateSurface>\('form'\)/u)
  assert.match(source, /const reviewReady = computed/u)
  assert.match(source, /const submitReady = computed\(\(\) => \([\s\S]*?createSurface\.value === 'review'[\s\S]*?reviewReady\.value/u)
  assert.match(source, /function enterSalesOrderReview\(\): void \{[\s\S]*?buildCreateSalesOrderRequest\([\s\S]*?resolveSalesOrderCreateStepForErrors\([\s\S]*?createSurface\.value = 'review'/u)
  assert.match(source, /function enterSalesOrderReview\(\): void \{[\s\S]*?if \(!reviewReady\.value\)[\s\S]*?return[\s\S]*?createSurface\.value = 'review'\s+toast\.info\('请检查订单信息是否正确'\)/u)
  assert.equal(source.match(/toast\.info\('请检查订单信息是否正确'\)/gu)?.length, 1)
  assert.match(source, /function nextStep\(\): void \{[\s\S]*?activeStep\.value === SALES_ORDER_CREATE_LAST_STEP[\s\S]*?enterSalesOrderReview\(\)[\s\S]*?return/u)
  assert.match(source, /function returnToSalesOrderForm\(\): void \{[\s\S]*?createSurface\.value = 'form'[\s\S]*?goToStep\(SALES_ORDER_CREATE_LAST_STEP\)/u)
  assert.match(source, /function requestSubmitConfirmation\(\): void \{[\s\S]*?createSurface\.value !== 'review'[\s\S]*?return/u)
  assert.match(source, /function resetSalesOrderForm\(\): void \{[\s\S]*?createSurface\.value = 'form'/u)
  assert.match(source, /function restorePendingSubmissionFeedback\(\): void \{[\s\S]*?feedback\.step === null[\s\S]*?return[\s\S]*?createSurface\.value = 'form'[\s\S]*?goToStep\(feedback\.step\)/u)

  assert.match(source, /data-testid="sales-order-create-layout"[\s\S]*?sales-order-create-layout--review/u)
  assert.match(source, /data-testid="sales-order-create-review"/u)
  assert.match(source, /data-testid="sales-order-review-actions"/u)
  assert.doesNotMatch(source, /useElementSize|reviewSummaryStyle|reviewActionsRef/u)
  assert.match(source, /<\/div>\s*<Transition name="sales-order-submit-bar">\s*<div\s+v-if="createSurface === 'review'"\s+data-testid="sales-order-review-actions"/u)
  assert.match(source, /返回修改/u)
  assert.match(source, /提交订单/u)
  assert.match(source, /\.sales-order-create-layout[\s\S]*?grid-template-columns 1100ms/u)
  assert.match(source, /\.sales-order-form-track \{[\s\S]*?opacity 720ms[\s\S]*?transform 960ms/u)
  assert.match(source, /\.sales-order-submit-bar-enter-active[\s\S]*?opacity 660ms[\s\S]*?transform 960ms/u)
  assert.match(source, /\.sales-order-create-layout--review \.sales-order-summary-column \{[\s\S]*?position: relative;[\s\S]*?top: auto;/u)
  assert.doesNotMatch(source, /sales-order-review-actions-(?:layer|viewport)/u)
  assert.match(source, /\.sales-order-submit-bar-enter-from[\s\S]*?translateY/u)
  assert.match(source, /@media \(prefers-reduced-motion: reduce\)/u)

  const fillSummaryStart = source.indexOf('data-testid="sales-order-create-summary-column"')
  const reviewActionsStart = source.indexOf('data-testid="sales-order-review-actions"')
  const unknownAlertStart = source.indexOf('title="订单保存结果暂时无法确认"')
  const formTrackStart = source.indexOf('class="sales-order-form-track')
  const drawerStart = source.indexOf('<QsGenericDrawer')
  const drawerEnd = source.indexOf('</QsGenericDrawer>', drawerStart)
  assert.ok(
    unknownAlertStart >= 0 && unknownAlertStart < formTrackStart,
    '未知结果恢复入口必须位于被隐藏的表单面板之外',
  )
  assert.ok(fillSummaryStart >= 0 && reviewActionsStart > fillSummaryStart)
  assert.doesNotMatch(
    source.slice(fillSummaryStart, reviewActionsStart),
    /提交订单/u,
    '填写态右栏不得保留提交按钮或提交卡',
  )
  assert.ok(drawerStart >= 0 && drawerEnd > drawerStart)
  assert.doesNotMatch(
    source.slice(drawerStart, drawerEnd),
    /提交订单/u,
    '移动端填写详情抽屉不得提供提交旁路',
  )
})

test('产品明细由薄销售适配层接入通用编辑器，不保留行内产品搜索', async () => {
  const adapter = await readFile(new URL('sales-order-lines.vue', ROOT), 'utf8')
  const editor = await readFile(new URL(
    '../../../components/business/QsOrderProductLineEditor/index.vue',
    ROOT,
  ), 'utf8')

  assert.match(adapter, /<QsOrderProductLineEditor/u)
  assert.match(adapter, /:catalog-line-initial-actual-unit-price-amount="null"/u)
  assert.match(adapter, /:temporary-line-initial-actual-unit-price-amount="null"/u)
  assert.match(adapter, /show-discount-rate/u)
  assert.match(adapter, /loadProducts: ProductPageLoader/u)
  assert.match(adapter, /本单售价/u)
  assert.match(adapter, /仅本订单/u)
  assert.doesNotMatch(adapter, /<FaCombobox/u)
  assert.match(editor, /step="1"/)
  assert.match(editor, /:min="lineMinimumQuantity\(line\)"/u)
  assert.match(editor, /<MoneyInput/u)
  assert.match(editor, /class="[^"]*overflow-x-auto[^"]*"/u)
  assert.match(
    editor,
    /v-if="modelValue\.length === 0 && readOnlyLines\.length === 0"/u,
    '通用编辑器只有在可编辑行与只读历史行都为空时才展示空状态',
  )
  assert.match(editor, /暂无产品明细/u)
  assert.match(editor, /labels\.actualSubtotal/u)
  assert.match(editor, /labels\.actualTotal/u)
  assert.doesNotMatch(editor, /<FaCombobox/u)
  assert.doesNotMatch(editor, /<FaTextarea/u)
})

test('销售待采购通过权限受控的采购前置弹窗复核并快捷新增采购', async () => {
  const source = await readFile(new URL('index.vue', ROOT), 'utf8')

  assert.match(source, /const canCreatePurchase = computed\(\(\) => auth\('purchase-orders:create'\)\)/u)
  assert.match(
    source,
    /key === 'SUBMIT_PURCHASE'[\s\S]*?return canCreatePurchase\.value/u,
    '新增采购操作必须服从采购创建权限',
  )
  assert.match(
    source,
    /action\.key === 'SUBMIT_PURCHASE'[\s\S]*?purchaseStartPreset\.value = \{ id, orderNo \}[\s\S]*?purchaseStartVisible\.value = true/u,
    '待采购操作应先打开带预选销售订单的采购前置弹窗',
  )
  assert.match(source, /<QsPurchaseStartModal[\s\S]*?purchase-type="SALES_LINKED"[\s\S]*?:preset-sales-order="purchaseStartPreset"/u)
  assert.match(source, /:validate-preset="validatePresetPurchaseSource"/u)
  assert.match(source, /purchaseOrdersApi\.sourceSalesOrders\(\{[\s\S]*?productMode: selection\.productMode[\s\S]*?salesOrderId: presetSalesOrder\.id/u)
  assert.match(source, /query: buildPurchaseStartRouteQuery\(selection, preset\)/u)
  assert.match(source, /catch \{[\s\S]*?toast\.error\('无法进入新增采购页面，请重试'\)[\s\S]*?purchaseStartVisible\.value = true/u)

  const handler = source.match(
    /function handleSalesOrderRowAction\([\s\S]*?\n\}/u,
  )
  assert.ok(handler, '应存在销售待办动作处理函数')
  assert.match(handler[0], /SUBMIT_PURCHASE/u)
  assert.match(handler[0], /purchaseStartVisible\.value = true/u)
  assert.match(handler[0], /WAREHOUSE_RECEIPT'\)[\s\S]*?openWarehouseReceipt\(order\.id\)/u)
})

test('采购审核中分类只保留查看与催办，催办为未建设的轻提示占位', async () => {
  const source = await readFile(new URL('index.vue', ROOT), 'utf8')
  const logic = await readFile(new URL('sales-order-list-view.logic.ts', ROOT), 'utf8')

  assert.match(logic, /\{ label: '采购审核中', value: 'AWAITING_PURCHASE_REVIEW' \}/u)
  assert.match(logic, /selection === 'AWAITING_PURCHASE_REVIEW'[\s\S]*?return \[URGE_PURCHASE_REVIEW_ACTION\]/u)
  assert.match(logic, /purchaseHold: 'AWAITING_PURCHASE_REVIEW'/u)

  const handler = source.match(
    /function handleSalesOrderRowAction\([\s\S]*?\n\}/u,
  )
  assert.ok(handler, '应存在销售待办动作处理函数')
  assert.match(
    handler[0],
    /URGE_PURCHASE_REVIEW'\)[\s\S]*?toast\.info\('催办功能开发中'\)/u,
    '催办只提示功能未建设，不打开表单也不写数据',
  )

  // 催办不写数据，因此不叠加采购权限门；其余动作仍按原权限收敛。
  const gate = source.match(
    /function canShowSalesOrderRowActionKey\([\s\S]*?\n\}/u,
  )
  assert.ok(gate, '应存在待办动作权限判断')
  assert.doesNotMatch(gate[0], /URGE_PURCHASE_REVIEW/u)

  // 行内以「采购状态」显示审核中事实，桌面表格与移动卡片各一处。
  assert.equal(
    [...source.matchAll(/label="采购状态"/gu)].length,
    2,
    '桌面与移动卡片都要展示采购审核中状态',
  )
  assert.match(source, /function purchaseHoldLabel\(/u)
  assert.match(source, /function purchaseHoldHint\(/u)
  assert.match(source, /审核通过后自动进入待发货/u)
})

test('销售待发货使用双更新权限打开聚合发货弹窗', async () => {
  const source = await readFile(new URL('index.vue', ROOT), 'utf8')

  assert.match(source, /import QsFactoryShipmentModal from '@\/components\/business\/QsFactoryShipmentModal\/index\.vue'/u)
  assert.match(
    source,
    /const canFactoryShipment = computed\(\(\) => \([\s\S]*?auth\('sales-orders:update'\)[\s\S]*?auth\('purchase-orders:update'\)/u,
    '工厂发货操作必须同时持有销售与采购更新权限',
  )
  assert.match(
    source,
    /key === 'FACTORY_SHIPMENT'[\s\S]*?return canFactoryShipment\.value/u,
  )
  assert.match(source, /salesOrdersApi\.factoryShipmentContext/u)
  assert.match(source, /salesOrdersApi\.factoryShipment/u)
  assert.match(source, /formatSalesFactoryShipmentSuccess/u)
  assert.match(source, /<QsFactoryShipmentModal[\s\S]*?mode="SALES_ORDER"/u)
  assert.match(source, /@submit="submitSalesFactoryShipment"/u)
  assert.match(source, /@retry="loadSalesFactoryShipmentContext"/u)
  assert.match(
    source,
    /action\.key === 'FACTORY_SHIPMENT'[\s\S]*?openSalesFactoryShipment\(order\)/u,
  )
})

test('销售待入仓使用双更新权限打开货件入仓范围弹窗', async () => {
  const source = await readFile(new URL('index.vue', ROOT), 'utf8')

  assert.match(
    source,
    /import SalesOrderWarehouseReceiptModal from '\.\/sales-order-warehouse-receipt-modal\.vue'/u,
  )
  assert.match(
    source,
    /const canWarehouseReceipt = computed\(\(\) => \([\s\S]*?auth\('sales-orders:update'\)[\s\S]*?auth\('purchase-orders:update'\)/u,
    '货件入仓操作必须同时持有销售与采购更新权限',
  )
  assert.match(
    source,
    /key === 'WAREHOUSE_RECEIPT'[\s\S]*?return canWarehouseReceipt\.value/u,
  )
  assert.match(source, /useSalesWarehouseReceipt\(/u)
  assert.match(source, /formatSalesWarehouseReceiptSuccess/u)
  assert.match(source, /<SalesOrderWarehouseReceiptModal[\s\S]*?:context="warehouseReceiptContext"/u)
  assert.match(source, /@submit="submitWarehouseReceipt"/u)
  assert.match(source, /@retry="reloadWarehouseReceipt"/u)
  assert.match(
    source,
    /action\.key === 'WAREHOUSE_RECEIPT'[\s\S]*?openWarehouseReceipt\(order\.id\)/u,
  )
  assert.doesNotMatch(source, /功能正在建设中/u)
})

test('销售分步表单保留 FaForm 回写，但必须兜底恢复被清理的 lines 数组', async () => {
  const source = await readFile(new URL('create.vue', ROOT), 'utf8')
  const formStart = source.indexOf('<FaForm')

  assert.ok(formStart >= 0, '销售新增页应通过 FaForm 提供表单语义')
  const formEnd = source.indexOf('>', formStart)
  const formTagSource = source.slice(formStart, formEnd + 1)

  assert.match(
    formTagSource,
    /:model="formModel"/u,
    '客户姓名与金额等字段依赖 FaForm 回写，不能移除 :model',
  )
  assert.match(
    source,
    /watch\(\(\) => formModel\.value\.lines,[\s\S]*?if \(!Array\.isArray\(lines\)\)[\s\S]*?formModel\.value\.lines = \[\]/u,
    '删除最后一个产品行时 vee-validate 的空容器清理会把 lines 键从回写结果中删除，导致产品编辑器因 undefined 崩溃；必须有同步兜底恢复',
  )
})
