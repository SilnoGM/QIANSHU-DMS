import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
// eslint-disable-next-line test/no-import-node-test -- 销售订单详情组件使用 Node.js 内置 runner 校验只读展示契约。
import test from 'node:test'

function readRelativeSource(relativePath: string): string {
  return readFileSync(new URL(relativePath, import.meta.url), 'utf8')
}

test('QsSalesOrderDesc 使用独立只读 ViewModel，且不依赖创建表单或接口 DTO', () => {
  const source = readRelativeSource(
    '../../src/components/business/QsSalesOrderDesc/index.vue',
  )
  const typesSource = readRelativeSource(
    '../../src/components/business/QsSalesOrderDesc/types.ts',
  )

  assert.match(source, /defineOptions\(\{ name: 'QsSalesOrderDesc' \}\)/u)
  assert.match(source, /import type \{[\s\S]*QsSalesOrderDescProps[\s\S]*\} from '.\/types'/u)
  assert.match(source, /defineProps<QsSalesOrderDescProps>\(\)/u)
  assert.match(typesSource, /export interface QsSalesOrderDescViewModel/u)
  assert.match(typesSource, /readonly currencyCode: string/u)
  assert.match(typesSource, /readonly customer: Readonly<QsSalesOrderDescCustomerViewModel>/u)
  assert.match(typesSource, /readonly lines: readonly QsSalesOrderDescLineViewModel\[\]/u)
  assert.match(typesSource, /readonly description: null \| string/u)
  assert.match(typesSource, /readonly mainImage: null \| Readonly<QsSalesOrderDescImageViewModel>/u)
  assert.match(typesSource, /readonly documents: readonly QsSalesOrderDescDocumentViewModel\[\]/u)
  assert.match(typesSource, /readonly currencies: readonly CurrencyDescriptor\[\]/u)
  assert.doesNotMatch(typesSource, /standardUnitPriceAmount|readonly remark:/u)
  assert.doesNotMatch(
    `${source}\n${typesSource}`,
    /@\/api|sales-order-create|SalesOrderFormModel|useApp\w*Store/u,
  )
})

test('详情按五个业务区块固定排序并使用可关联的语义标题', () => {
  const source = readRelativeSource(
    '../../src/components/business/QsSalesOrderDesc/index.vue',
  )
  const slots = [
    'sales-order-desc-basic',
    'sales-order-desc-customer',
    'sales-order-desc-lines',
    'sales-order-desc-sales',
    'sales-order-desc-documents',
  ]

  let previousIndex = -1
  for (const slot of slots) {
    const index = source.indexOf(`data-slot="${slot}"`)
    assert.ok(index > previousIndex, `${slot} 应按业务顺序出现`)
    previousIndex = index
  }

  assert.match(source, /data-slot="qs-sales-order-desc"/u)
  assert.match(
    source,
    /data-slot="qs-sales-order-desc"[\s\S]*?class="[^"]*rounded-xl[^"]*"/u,
    '共享订单详情组件外层必须使用与页面详情区域一致的 rounded-xl',
  )
  assert.doesNotMatch(
    source,
    /data-slot="qs-sales-order-desc"[\s\S]*?class="[^"]*rounded-2xl[^"]*"/u,
  )
  assert.match(source, /<section[\s\S]*:aria-labelledby=/u)
  assert.match(source, /<h3[\s\S]*:id=/u)
  assert.match(source, /<dl/u)
  assert.match(source, /<dt/u)
  assert.match(source, /<dd/u)
  assert.doesNotMatch(source, /<FaDescriptions/u)
})

test('销售产品复用采购详情结构展示主图、说明、真实售价、数量和本行小计', () => {
  const source = readRelativeSource(
    '../../src/components/business/QsSalesOrderDesc/index.vue',
  )
  const zhCn = readRelativeSource(
    '../../src/locales/lang/sales-order-desc/zh-cn.json',
  )

  assert.match(source, /import AmountDisplay from '@\/components\/base\/AmountDisplay\/index\.vue'/u)
  assert.match(source, /import ImageGroup from '@\/components\/base\/ImageGroup\/index\.vue'/u)
  assert.match(source, /data-slot="sales-order-desc-line"/u)
  assert.match(source, /lineImageItems\(line\)/u)
  assert.match(source, /line\.mainImage/u)
  assert.match(source, /line\.description/u)
  assert.match(source, /salesOrderDesc\.fields\.lineRemark/u)
  assert.doesNotMatch(source, /v-if="line\.description"/u)
  assert.match(source, /displayText\(line\.description\)/u)
  assert.match(source, /i-lucide:image-off/u)
  assert.match(source, /<div class="flex gap-3 min-w-0 items-start">/u)
  assert.match(source, /line\.lineType/u)
  assert.match(source, /line\.productName/u)
  assert.match(source, /line\.productNo/u)
  assert.match(source, /line\.actualUnitPriceAmount/u)
  assert.match(source, /line\.quantity/u)
  assert.match(source, /line\.lineSubtotalAmount/u)
  assert.match(source, /grid-cols-\[minmax\(0,1fr\)_auto\] items-end/u)
  assert.match(source, /qs-type-meta text-muted-foreground m-0 flex flex-wrap gap-x-1 items-baseline/u)
  assert.match(source, /<div class="text-right min-w-0">/u)
  assert.match(zhCn, /"lines": "销售产品与小计（\{count\}）"/u)
  assert.match(zhCn, /"lineRemark": "备注："/u)
  assert.match(source, /model\.amounts\.lineSubtotalAmount/u)
})

test('销售信息统一复用 AmountDisplay，并突出总价、定金和尾款', () => {
  const source = readRelativeSource(
    '../../src/components/business/QsSalesOrderDesc/index.vue',
  )

  assert.match(source, /data-slot="sales-order-desc-total"/u)
  assert.match(source, /model\.amounts\.agreedTotalAmount/u)
  assert.match(source, /data-slot="sales-order-desc-deposit"/u)
  assert.match(source, /model\.amounts\.depositDueAmount/u)
  assert.match(source, /data-slot="sales-order-desc-balance"/u)
  assert.match(source, /model\.amounts\.balanceDueAmount/u)
  assert.equal(
    [...source.matchAll(/class="!text-xs sm:!text-base"/gu)].length,
    2,
  )
  assert.doesNotMatch(source, /line\.standardUnitPriceAmount/u)
  assert.doesNotMatch(source, /Number\(|parseFloat\(|parseInt\(/u)
})

test('附件缩略图复用 ImageGroup，类型标签使用可辨识语义色且未知类型稳定降级', () => {
  const source = readRelativeSource(
    '../../src/components/business/QsSalesOrderDesc/index.vue',
  )

  assert.match(source, /import ImageGroup from '@\/components\/base\/ImageGroup\/index\.vue'/u)
  assert.match(source, /<ImageGroup/u)
  assert.match(source, /document\.thumbnailSrc/u)
  assert.match(source, /document\.previewSrc/u)
  assert.match(source, /document\.originalFilename/u)
  assert.match(source, /i-lucide:(?:file-text|file|video)/u)
  assert.match(source, /sm:grid-cols-2/u)
  assert.match(source, /function documentTypeTagClass\(documentType: string\): string/u)
  assert.match(source, /case 'ORDER_ISSUANCE_VOUCHER':[\s\S]*?dark:border-sky-500\/35![\s\S]*?dark:bg-sky-500\/10![\s\S]*?dark:text-sky-300/u)
  assert.match(source, /case 'PAYMENT_VOUCHER':[\s\S]*?dark:border-emerald-500\/35![\s\S]*?dark:bg-emerald-500\/10![\s\S]*?dark:text-emerald-300/u)
  assert.match(source, /case 'DELIVERY_RECEIPT':[\s\S]*?dark:border-amber-500\/35![\s\S]*?dark:bg-amber-500\/10![\s\S]*?dark:text-amber-300/u)
  assert.match(source, /default:[\s\S]*?border-border bg-muted\/50 text-muted-foreground/u)
  assert.match(source, /:class="documentTypeTagClass\(document\.documentType\)"/u)
  assert.match(source, /defineSlots<[\s\S]*actions/u)
  assert.match(source, /<slot name="actions"/u)
  assert.doesNotMatch(source, /defineEmits|type="submit"|<FaButton|<button/u)
})

test('空态、主题和 i18n 契约保持稳定', () => {
  const source = readRelativeSource(
    '../../src/components/business/QsSalesOrderDesc/index.vue',
  )
  const zhCn = readRelativeSource(
    '../../src/locales/lang/sales-order-desc/zh-cn.json',
  )
  const zhTw = readRelativeSource(
    '../../src/locales/lang/sales-order-desc/zh-tw.json',
  )
  const en = readRelativeSource(
    '../../src/locales/lang/sales-order-desc/en.json',
  )

  assert.match(source, /const \{ t \} = useI18n\(\)/u)
  assert.match(source, /salesOrderDesc\.empty\.text/u)
  assert.match(source, /salesOrderDesc\.empty\.lines/u)
  assert.match(source, /salesOrderDesc\.empty\.documents/u)
  assert.match(source, /bg-background/u)
  assert.match(source, /text-foreground/u)
  assert.match(source, /text-muted-foreground/u)
  assert.match(source, /border-border/u)
  assert.doesNotMatch(
    source,
    /linear-gradient|radial-gradient|#[\da-f]{3,8}|purple|violet|indigo|fuchsia/iu,
  )
  for (const locale of [zhCn, zhTw, en]) {
    assert.match(locale, /"salesOrderDesc"/u)
    assert.match(locale, /"sections"/u)
    assert.match(locale, /"documents"/u)
  }
})

test('基础信息展示订单类型，补发配件与普通新订单使用不同的 i18n 文案', () => {
  const source = readRelativeSource(
    '../../src/components/business/QsSalesOrderDesc/index.vue',
  )
  const typesSource = readRelativeSource(
    '../../src/components/business/QsSalesOrderDesc/types.ts',
  )
  const locales = ['zh-cn', 'zh-tw', 'en'].map(locale => readRelativeSource(
    `../../src/locales/lang/sales-order-desc/${locale}.json`,
  ))

  assert.match(typesSource, /readonly isReplacementParts: boolean/u)
  assert.match(source, /model\.isReplacementParts/u)
  assert.match(source, /salesOrderDesc\.fields\.orderType/u)
  assert.match(source, /salesOrderDesc\.orderTypes\.REPLACEMENT_PARTS/u)
  assert.match(source, /salesOrderDesc\.orderTypes\.NEW/u)
  for (const locale of locales) {
    assert.match(locale, /"orderType"/u)
    assert.match(locale, /"REPLACEMENT_PARTS"/u)
    assert.match(locale, /"NEW"/u)
  }
})

test('中文文档说明显式导入、响应式布局和纯展示边界', () => {
  const readme = readRelativeSource(
    '../../src/components/business/QsSalesOrderDesc/README.md',
  )

  assert.match(readme, /QsSalesOrderDesc/u)
  assert.match(readme, /@\/components\/business\/QsSalesOrderDesc\/index\.vue/u)
  assert.match(readme, /ViewModel/u)
  assert.match(readme, /AmountDisplay/u)
  assert.match(readme, /ImageGroup/u)
  assert.match(readme, /actions/u)
  assert.match(readme, /响应式/u)
  assert.match(readme, /Object URL/u)
  assert.match(readme, /不负责.*校验/u)
  assert.match(readme, /不负责.*提交/u)
})
