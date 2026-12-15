import { ProductStatus } from '../../generated/prisma/enums'
import { UpdateProductRequestDto } from './dto/product-update.dto'
import {
  buildProductUpdateTarget,
  normalizeProductUpdatePatch,
} from './product-update.normalizer'

const current = {
  name: '原产品',
  categoryName: '原分类',
  productHeadName: '原产品头',
  status: ProductStatus.INACTIVE,
  supplierValue: 'HISTORICAL',
  twdSalePrice: { amount: '10.00', currency: 'TWD' },
  myrSalePrice: { amount: null, currency: 'MYR' },
  purchaseCost: { amount: '5.50', currency: 'CNY' },
  attributes: [{ title: '颜色', value: '红色' }],
  remark: null,
  excludeFromShippingMark: false,
  excludeFromSalesReport: false,
}

describe('product update normalizer', () => {
  it('normalizes a partial patch and builds one complete immutable target', () => {
    const patch = normalizeProductUpdatePatch({
      name: '  新产品  ',
      attributes: [{ title: ' 尺寸 ', value: ' XL ' }],
      expectedVersion: 3,
    })
    const target = buildProductUpdateTarget(current, patch)

    expect(patch.expectedVersion).toBe(3)
    expect(target.command).toMatchObject({
      name: '新产品',
      status: ProductStatus.INACTIVE,
      supplierValue: 'HISTORICAL',
      attributes: [{ title: '尺寸', value: 'XL' }],
    })
    expect(target.changedFields).toEqual(['attributes', 'name'])
    expect(Object.isFrozen(patch)).toBe(true)
    expect(Object.isFrozen(target.command.attributes)).toBe(true)
  })

  it('checks expectedVersion before treating a normalized request as no-op', () => {
    const patch = normalizeProductUpdatePatch({
      name: ' 原产品 ',
      expectedVersion: 2,
    })
    expect(buildProductUpdateTarget(current, patch).changedFields).toEqual([])
    expect(patch.expectedVersion).toBe(2)
  })

  it('accepts the validated DTO instance produced by the global ValidationPipe', () => {
    const dto = Object.assign(new UpdateProductRequestDto(), {
      name: ' DTO 产品 ',
      expectedVersion: 4,
    })

    const patch = normalizeProductUpdatePatch(dto)
    expect(patch).toEqual({
      name: ' DTO 产品 ',
      expectedVersion: 4,
    })
    expect(buildProductUpdateTarget(current, patch)).toMatchObject({
      changedFields: ['name'],
      command: { name: 'DTO 产品', status: ProductStatus.INACTIVE },
    })
  })

  it('treats the shipping mark exclusion flag as a standalone valid patch', () => {
    const patch = normalizeProductUpdatePatch({
      excludeFromShippingMark: true,
      expectedVersion: 5,
    })

    expect(patch).toEqual({
      excludeFromShippingMark: true,
      expectedVersion: 5,
    })
    expect(buildProductUpdateTarget(current, patch)).toMatchObject({
      changedFields: ['excludeFromShippingMark'],
      command: { excludeFromShippingMark: true },
    })
  })

  it('keeps an unchanged shipping mark exclusion flag out of changedFields', () => {
    const patch = normalizeProductUpdatePatch({
      excludeFromShippingMark: false,
      expectedVersion: 5,
    })

    expect(buildProductUpdateTarget(current, patch).changedFields).toEqual([])
  })

  it('treats the report statistics exclusion flag as a standalone valid patch', () => {
    const patch = normalizeProductUpdatePatch({
      excludeFromSalesReport: true,
      expectedVersion: 5,
    })

    expect(patch).toEqual({
      excludeFromSalesReport: true,
      expectedVersion: 5,
    })
    expect(buildProductUpdateTarget(current, patch)).toMatchObject({
      changedFields: ['excludeFromSalesReport'],
      command: { excludeFromSalesReport: true },
    })
  })

  it('keeps an unchanged report statistics exclusion flag out of changedFields', () => {
    const patch = normalizeProductUpdatePatch({
      excludeFromSalesReport: false,
      expectedVersion: 5,
    })

    expect(buildProductUpdateTarget(current, patch).changedFields).toEqual([])
  })

  it.each([
    null,
    { expectedVersion: 1 },
    { name: '产品' },
    { name: '产品', expectedVersion: 0 },
    { name: '产品', expectedVersion: 1, productNo: 'P001' },
  ])('rejects invalid or forbidden update input: %j', (input) => {
    expect(() => normalizeProductUpdatePatch(input)).toThrow(expect.objectContaining({
      code: 'VALIDATION_FAILED',
    }))
  })

  it('rejects clearing the supplier even on a non-Active target', () => {
    const patch = normalizeProductUpdatePatch({
      supplierValue: null,
      expectedVersion: 1,
    })
    expect(() => buildProductUpdateTarget(current, patch)).toThrow(
      expect.objectContaining({ code: 'PRODUCT_SUPPLIER_REQUIRED' }),
    )
  })
})
