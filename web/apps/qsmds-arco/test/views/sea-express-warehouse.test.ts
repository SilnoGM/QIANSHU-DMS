import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 海快仓库白名单解析使用 Node.js 内置 runner 验证。
import test from 'node:test'
import { isSeaExpressWarehouse, isYoujiSeaExpressWarehouse, resolveSeaExpressVendorPath } from '../../src/views/workbenches/sea-express/logic'

test('海快仓库白名单同时接纳顺联航 B5 与深圳百荣达，仍拒绝其他仓库', () => {
  for (const warehouseValue of ['SLH.SZ.BA.SJJD.HSNP.B5', 'SLH.SZ.BA.SJ.BRDWLY.17-21']) {
    assert.equal(isSeaExpressWarehouse(warehouseValue), true)
    assert.equal(resolveSeaExpressVendorPath(warehouseValue), 'slh')
    assert.equal(isYoujiSeaExpressWarehouse(warehouseValue), false)
  }
  assert.equal(resolveSeaExpressVendorPath('YJ.594540.DGHM.ZTBHCG.B.DXM'), 'youji')
  assert.equal(resolveSeaExpressVendorPath('SLH.DW.FHSNL.4HGYQ.B'), null)
  assert.equal(resolveSeaExpressVendorPath('QITA'), null)
  assert.equal(resolveSeaExpressVendorPath(null), null)
})
