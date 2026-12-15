import { ValidationPipe } from '@nestjs/common'
import { plainToInstance } from 'class-transformer'
import { validate } from 'class-validator'

import { createValidationException } from '../../../infrastructure/http/validation-exception.factory'
import { CreateProductRequestDto } from './product-create.dto'
import { ProductListQueryDto } from './product-list-query.dto'
import {
  BatchUpdateProductReportStatisticsRequestDto,
  ProductIdParamDto,
  UpdateProductRequestDto,
  UpdateProductStatusRequestDto,
} from './product-update.dto'

const createDtoPipe = new ValidationPipe({
  transform: true,
  whitelist: true,
  forbidNonWhitelisted: true,
  exceptionFactory: createValidationException,
})

function validCreateBody(): Record<string, unknown> {
  return {
    name: '测试产品',
    categoryName: '微耕机',
    productHeadName: '旱地履带',
    status: 'INACTIVE',
    supplierValue: 'SUPPLIER_A',
    twdSalePrice: { amount: null, currency: 'TWD' },
    myrSalePrice: { amount: '10.20', currency: 'MYR' },
    purchaseCost: { amount: '5', currency: 'CNY' },
    attributes: [{ title: '颜色', value: '红色' }],
  }
}

describe('ProductListQueryDto', () => {
  it('coerces pagination, trims keyword and preserves exact supplier raw value', async () => {
    const defaults = plainToInstance(ProductListQueryDto, {})
    const complete = plainToInstance(ProductListQueryDto, {
      keyword: '  Product-001  ',
      page: '2',
      pageSize: '100',
      status: 'ACTIVE',
      supplierValue: ' raw-value ',
      categoryId: '11111111-1111-4111-8111-111111111111',
      productHeadId: '22222222-2222-4222-8222-222222222222',
    })

    expect(defaults).toMatchObject({ page: 1, pageSize: 20 })
    expect(complete).toMatchObject({
      keyword: 'Product-001',
      page: 2,
      pageSize: 100,
      status: 'ACTIVE',
      supplierValue: ' raw-value ',
      categoryId: '11111111-1111-4111-8111-111111111111',
      productHeadId: '22222222-2222-4222-8222-222222222222',
    })
    expect(await validate(defaults)).toEqual([])
    expect(await validate(complete)).toEqual([])
  })

  it.each([
    { page: '0' },
    { pageSize: '101' },
    { keyword: '   ' },
    { keyword: '😀'.repeat(129) },
    { status: 'UNKNOWN' },
    { supplierValue: '' },
    { supplierValue: '   ' },
    { supplierValue: '😀'.repeat(65) },
    { categoryId: 'not-a-uuid' },
    { productHeadId: 'not-a-uuid' },
  ])('rejects invalid public query input: %j', async (input) => {
    expect(await validate(plainToInstance(ProductListQueryDto, input)))
      .not.toHaveLength(0)
  })
})

describe('CreateProductRequestDto', () => {
  it('accepts the exact create body including nullable amounts and supplier', async () => {
    const transformed = await createDtoPipe.transform(validCreateBody(), {
      type: 'body',
      metatype: CreateProductRequestDto,
    }) as unknown

    expect(transformed).toEqual(validCreateBody())
    expect(transformed).toBeInstanceOf(CreateProductRequestDto)
  })

  it.each([
    ['name', { name: undefined }],
    ['categoryName', { categoryName: undefined }],
    ['productHeadName', { productHeadName: undefined }],
    ['categoryName', { categoryName: '   ' }],
    ['productHeadName', { productHeadName: '😀'.repeat(65) }],
    ['status', { status: 'UNKNOWN' }],
    ['supplierValue', { supplierValue: undefined }],
    ['twdSalePrice', { twdSalePrice: undefined }],
    ['twdSalePrice.amount', { twdSalePrice: { amount: -1, currency: 'TWD' } }],
    ['twdSalePrice.currency', { twdSalePrice: { amount: null, currency: 'USD' } }],
    ['myrSalePrice.currency', { myrSalePrice: { amount: null, currency: 'TWD' } }],
    ['purchaseCost.currency', { purchaseCost: { amount: null, currency: 'cny' } }],
    ['attributes', { attributes: 'not-an-array' }],
  ])('rejects invalid create DTO field %s', async (_field, override) => {
    await expect(createDtoPipe.transform({
      ...validCreateBody(),
      ...override,
    }, {
      type: 'body',
      metatype: CreateProductRequestDto,
    })).rejects.toMatchObject({ code: 'VALIDATION_FAILED' })
  })

  it.each([
    { mainImage: 'https://example.invalid/image.png' },
    { images: [] },
    { videos: [] },
    { unknown: true },
    { attributes: [{ title: '颜色', value: '红色', extra: true }] },
    { twdSalePrice: { amount: null, currency: 'TWD', extra: true } },
  ])('rejects non-whitelisted create fields: %j', async (extra) => {
    await expect(createDtoPipe.transform({
      ...validCreateBody(),
      ...extra,
    }, {
      type: 'body',
      metatype: CreateProductRequestDto,
    })).rejects.toMatchObject({ code: 'VALIDATION_FAILED' })
  })
})

describe('Product detail and update DTOs', () => {
  it('accepts a UUID Product locator and a partial update with expectedVersion', async () => {
    expect(await validate(plainToInstance(ProductIdParamDto, {
      productId: '11111111-1111-4111-8111-111111111111',
    }))).toEqual([])

    const transformed = await createDtoPipe.transform({
      name: '  更新产品  ',
      supplierValue: 'SUPPLIER_A',
      expectedVersion: 2,
    }, {
      type: 'body',
      metatype: UpdateProductRequestDto,
    }) as UpdateProductRequestDto
    expect(transformed).toMatchObject({
      name: '更新产品',
      supplierValue: 'SUPPLIER_A',
      expectedVersion: 2,
    })

    const nameOnly = await createDtoPipe.transform({
      name: '  仅更新名称  ',
      expectedVersion: 3,
    }, {
      type: 'body',
      metatype: UpdateProductRequestDto,
    }) as UpdateProductRequestDto
    expect(nameOnly).toMatchObject({
      name: '仅更新名称',
      expectedVersion: 3,
    })
  })

  it('accepts the status-only patch shape', async () => {
    const transformed = await createDtoPipe.transform({
      status: 'INACTIVE',
      expectedVersion: 2,
    }, {
      type: 'body',
      metatype: UpdateProductStatusRequestDto,
    }) as UpdateProductStatusRequestDto
    expect(transformed).toEqual({
      status: 'INACTIVE',
      expectedVersion: 2,
    })
  })

  it.each([
    { expectedVersion: 2 },
    { status: 'ACTIVE' },
    { status: 'DRAFT', expectedVersion: 2 },
    { status: 'INACTIVE', expectedVersion: 0 },
    { status: 'INACTIVE', expectedVersion: 2, name: '禁止混入' },
  ])('rejects invalid status-only patch: %j', async (body) => {
    await expect(createDtoPipe.transform(body, {
      type: 'body',
      metatype: UpdateProductStatusRequestDto,
    })).rejects.toMatchObject({ code: 'VALIDATION_FAILED' })
  })

  it.each([
    { expectedVersion: 1 },
    { name: '产品' },
    { name: '产品', expectedVersion: 0 },
    { status: 'UNKNOWN', expectedVersion: 1 },
    { twdSalePrice: { amount: '1', currency: 'USD' }, expectedVersion: 1 },
    { attributes: Array.from({ length: 51 }, () => ({ title: 'a', value: 'b' })), expectedVersion: 1 },
  ])('rejects invalid update body: %j', async (body) => {
    await expect(createDtoPipe.transform(body, {
      type: 'body',
      metatype: UpdateProductRequestDto,
    })).rejects.toMatchObject({ code: 'VALIDATION_FAILED' })
  })

  it.each([
    { productNo: 'P001' },
    { mainImage: null },
    { images: [] },
    { videos: [] },
    { version: 2 },
    { updatedByUserId: '11111111-1111-4111-8111-111111111111' },
  ])('rejects immutable or media update fields: %j', async (extra) => {
    await expect(createDtoPipe.transform({
      name: '产品',
      expectedVersion: 1,
      ...extra,
    }, {
      type: 'body',
      metatype: UpdateProductRequestDto,
    })).rejects.toMatchObject({ code: 'VALIDATION_FAILED' })
  })
})


describe('BatchUpdateProductReportStatisticsRequestDto', () => {
  const ids = [
    '11111111-1111-4111-8111-111111111111',
    '22222222-2222-4222-8222-222222222222',
  ]
  const validBody = { productIds: ids, excludeFromSalesReport: true }

  it('accepts the exact batch body', async () => {
    const transformed = await createDtoPipe.transform(validBody, {
      type: 'body',
      metatype: BatchUpdateProductReportStatisticsRequestDto,
    }) as unknown
    expect(transformed).toEqual(validBody)
    expect(transformed).toBeInstanceOf(BatchUpdateProductReportStatisticsRequestDto)
  })

  it.each([
    { excludeFromSalesReport: true },
    { productIds: ids },
    { productIds: [], excludeFromSalesReport: true },
    { productIds: [ids[0], ids[0]], excludeFromSalesReport: true },
    { productIds: ['not-a-uuid'], excludeFromSalesReport: true },
    {
      productIds: Array.from({ length: 51 }, (_value, index) =>
        `00000000-0000-4000-8000-${String(index).padStart(12, '0')}`),
      excludeFromSalesReport: true,
    },
    { productIds: ids, excludeFromSalesReport: 'yes' },
    { ...validBody, expectedVersion: 1 },
  ])('rejects invalid batch body: %j', async (body) => {
    await expect(createDtoPipe.transform(body, {
      type: 'body',
      metatype: BatchUpdateProductReportStatisticsRequestDto,
    })).rejects.toMatchObject({ code: 'VALIDATION_FAILED' })
  })
})
