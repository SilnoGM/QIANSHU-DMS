import type { OceanContainerLine } from '../../src/components/business/QsOceanContainerList/types'
import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
// eslint-disable-next-line test/no-import-node-test -- 校验木架补报入口的归属、仓库与货件门槛及页面接线。
import test from 'node:test'
import { buildOceanPackagingReportTarget } from '../../src/views/operations/ocean-containers/packaging-report.logic'

const container = { id: 'container-1', containerBatchName: '1222-02柜', warehouseValue: 'SLH.SZ.BA.SJJD.HSNP.B5', myItemCount: 1 }
const line: OceanContainerLine = {
  id: 'line-1',
  shipmentId: 'part-1',
  oceanShippingMarkText: 'L-122235',
  goodsName: '工业撕碎机',
  shipmentNo: 'PKG/01',
  shippingMark: 'SSJ/20261208-0183',
  salesOrderId: 'so-1',
  salesOrderNo: 'SO/01',
  purchaseOrderId: 'po-1',
  purchaseOrderNo: 'PO/01',
  recipientName: null,
  recipientPhone: null,
  recipientAddress: null,
  codAmountTwd: null,
  mine: true,
}
const base = { enabled: true, canReportPackaging: true, scope: 'SELF' as const, container, line, request: { containerId: 'container-1', lineId: 'line-1' } }

test('木架补报目标从柜次明细带入货件与兜底展示字段', () => {
  assert.deepEqual(buildOceanPackagingReportTarget(base), {
    containerId: 'container-1',
    lineId: 'line-1',
    containerName: '1222-02柜',
    shipmentId: 'part-1',
    shipmentNo: 'PKG/01',
    shippingMarkText: 'SSJ/20261208-0183',
    purchaseOrderNo: 'PO/01',
    salesOrderNo: 'SO/01',
  })
  assert.equal(buildOceanPackagingReportTarget({ ...base, scope: 'ALL', line: { ...line, mine: true } })?.shipmentId, 'part-1')
  assert.equal(buildOceanPackagingReportTarget({ ...base, container: { ...container, warehouseValue: 'SLH.SZ.BA.SJ.BRDWLY.17-21' } })?.shipmentId, 'part-1')
})

test('无权限、非开放仓库、缺货件、他人行、计数为零或请求错位均不可打开', () => {
  assert.equal(buildOceanPackagingReportTarget({ ...base, enabled: false }), null)
  assert.equal(buildOceanPackagingReportTarget({ ...base, canReportPackaging: false }), null)
  assert.equal(buildOceanPackagingReportTarget({ ...base, container: { ...container, warehouseValue: 'SLH.DW.FHSNL.4HGYQ.B' } }), null)
  assert.equal(buildOceanPackagingReportTarget({ ...base, container: { ...container, myItemCount: 0 } }), null)
  assert.equal(buildOceanPackagingReportTarget({ ...base, line: { ...line, shipmentId: null } }), null)
  assert.equal(buildOceanPackagingReportTarget({ ...base, scope: 'ALL', line: { ...line, mine: false } }), null)
  assert.equal(buildOceanPackagingReportTarget({ ...base, container: null }), null)
  assert.equal(buildOceanPackagingReportTarget({ ...base, line: undefined }), null)
  assert.equal(buildOceanPackagingReportTarget({ ...base, request: { containerId: 'container-1', lineId: 'other-line' } }), null)
})

test('海运柜次卡片与页面接入木架补报入口并复用包装费用弹窗', async () => {
  const [card, list, page, readme] = await Promise.all([
    readFile(new URL('../../src/components/business/QsOceanContainerList/OceanContainerCard.vue', import.meta.url), 'utf8'),
    readFile(new URL('../../src/components/business/QsOceanContainerList/index.vue', import.meta.url), 'utf8'),
    readFile(new URL('../../src/views/operations/ocean-containers/index.vue', import.meta.url), 'utf8'),
    readFile(new URL('../../src/components/business/QsOceanContainerList/README.md', import.meta.url), 'utf8'),
  ])
  assert.match(card, /w-\[280px\]/u)
  assert.match(card, /grid-cols-3/u)
  assert.equal((card.match(/emit\('reportPackaging'/gu) ?? []).length, 2)
  assert.equal((card.match(/qsOceanContainer\.reportPackaging\b/gu) ?? []).length >= 4, true)
  assert.match(list, /canReportPackaging/u)
  assert.match(list, /reportPackaging/u)
  assert.match(page, /packaging-costs:create/u)
  assert.match(page, /PackagingCostAction/u)
  assert.match(page, /@report-packaging="reportPackaging"/u)
  assert.match(page, /can-report-packaging/u)
  assert.match(readme, /280px/u)
})
