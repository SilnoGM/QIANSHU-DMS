import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 卡片模式判定使用 Node.js 内置 runner 验证。
import test from 'node:test'
import {
  canReportOceanContainerPackaging,
  hasOceanContainerDetails,
  isOceanContainerLineActionable,
  isOceanContainerLineHighlighted,
  isOwnOceanContainer,
  oceanContainerActionLayout,
  visibleOceanContainerColumns,
} from '../../src/components/business/QsOceanContainerList/logic'

test('柜次归属与明细加载门槛分别匹配个人页和全部柜次页', () => {
  assert.equal(isOwnOceanContainer({ myItemCount: 1 }), true)
  assert.equal(isOwnOceanContainer({ myItemCount: 0 }), false)
  assert.equal(hasOceanContainerDetails({ itemCount: 30, myItemCount: 0 }, 'mine'), false)
  assert.equal(hasOceanContainerDetails({ itemCount: 30, myItemCount: 0 }, 'all'), true)
  assert.equal(hasOceanContainerDetails({ itemCount: 0, myItemCount: 0 }, 'all'), false)
})

test('修改与来源入口只在全部柜次页按 mine 逐行放行', () => {
  assert.equal(isOceanContainerLineActionable({}, false), true)
  assert.equal(isOceanContainerLineActionable({ mine: false }, false), true)
  assert.equal(isOceanContainerLineActionable({ mine: true }, true), true)
  assert.equal(isOceanContainerLineActionable({ mine: false }, true), false)
  assert.equal(isOceanContainerLineActionable({}, true), false)
})

test('明细行底色只在全部柜次页且属于本人时启用', () => {
  assert.equal(isOceanContainerLineHighlighted({ mine: true }, 'all'), true)
  assert.equal(isOceanContainerLineHighlighted({ mine: false }, 'all'), false)
  assert.equal(isOceanContainerLineHighlighted({ mine: true }, 'mine'), false)
})

test('全部柜次页隐藏来源列，个人页保留来源入口', () => {
  assert.deepEqual(visibleOceanContainerColumns(true), ['recipient', 'mark', 'goods', 'shippingMark', 'cod', 'source', 'actions'])
  assert.deepEqual(visibleOceanContainerColumns(false), ['recipient', 'mark', 'goods', 'shippingMark', 'cod', 'actions'])
})

test('木架补报向 B5 与深圳百荣达仓库开放，操作列按两行三列排布', () => {
  const b5 = 'SLH.SZ.BA.SJJD.HSNP.B5'
  const bairongda = 'SLH.SZ.BA.SJ.BRDWLY.17-21'
  assert.deepEqual(oceanContainerActionLayout({ canModify: true, canReportPackaging: true, warehouseValue: b5 }), { packaging: true, columns: 3 })
  assert.deepEqual(oceanContainerActionLayout({ canModify: true, canReportPackaging: true, warehouseValue: bairongda }), { packaging: true, columns: 3 })
  assert.deepEqual(oceanContainerActionLayout({ canModify: true, canReportPackaging: true, warehouseValue: 'QITA' }), { packaging: false, columns: 2 })
  assert.deepEqual(oceanContainerActionLayout({ canModify: true, canReportPackaging: true, warehouseValue: null }), { packaging: false, columns: 2 })
  assert.deepEqual(oceanContainerActionLayout({ canModify: true, canReportPackaging: false, warehouseValue: b5 }), { packaging: false, columns: 2 })
  assert.deepEqual(oceanContainerActionLayout({ canModify: false, canReportPackaging: true, warehouseValue: b5 }), { packaging: true, columns: 2 })
  assert.deepEqual(oceanContainerActionLayout({ canModify: false, canReportPackaging: false, warehouseValue: b5 }), { packaging: false, columns: 1 })
})

test('木架补报只放行有货件标识的本人明细', () => {
  const base = { canReportPackaging: true, warehouseValue: 'SLH.SZ.BA.SJJD.HSNP.B5', restrictToOwned: false }
  assert.equal(canReportOceanContainerPackaging({ ...base, line: { shipmentId: 'part-1' } }), true)
  assert.equal(canReportOceanContainerPackaging({ ...base, warehouseValue: 'SLH.SZ.BA.SJ.BRDWLY.17-21', line: { shipmentId: 'part-1' } }), true)
  assert.equal(canReportOceanContainerPackaging({ ...base, line: { shipmentId: null } }), false)
  assert.equal(canReportOceanContainerPackaging({ ...base, line: {} }), false)
  assert.equal(canReportOceanContainerPackaging({ ...base, line: null }), false)
  assert.equal(canReportOceanContainerPackaging({ ...base, canReportPackaging: false, line: { shipmentId: 'part-1' } }), false)
  assert.equal(canReportOceanContainerPackaging({ ...base, warehouseValue: 'SLH.DW.FHSNL.4HGYQ.B', line: { shipmentId: 'part-1' } }), false)
  assert.equal(canReportOceanContainerPackaging({ ...base, restrictToOwned: true, line: { shipmentId: 'part-1', mine: false } }), false)
  assert.equal(canReportOceanContainerPackaging({ ...base, restrictToOwned: true, line: { shipmentId: 'part-1', mine: true } }), true)
})
