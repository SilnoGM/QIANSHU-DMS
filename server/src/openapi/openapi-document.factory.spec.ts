import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

import {
  Controller,
  Get,
  type INestApplication,
  Module,
  type NestApplicationOptions,
  type Type,
} from '@nestjs/common'
import { NestFactory } from '@nestjs/core'
import { SwaggerModule } from '@nestjs/swagger'
import { HealthCheckService } from '@nestjs/terminus'

import { DatabaseHealthIndicator } from '../modules/health/database-health.indicator'
import { HealthController } from '../modules/health/health.controller'
import { MISSING_OPERATION_ID_PREFIX } from './openapi.constants'
import {
  createOpenApiDocument,
  type OpenApiApplicationFactory,
} from './openapi-document.factory'
import { OPENAPI_TAGS } from './openapi-tags'

@Controller('missing-operation-id')
class MissingOperationIdController {
  @Get()
  getWithoutExplicitOperationId(): { ok: true } {
    return { ok: true }
  }
}

@Module({ controllers: [MissingOperationIdController] })
class MissingOperationIdModule {}

@Module({
  controllers: [HealthController],
  providers: [
    { provide: HealthCheckService, useValue: {} },
    { provide: DatabaseHealthIndicator, useValue: {} },
  ],
})
class HealthContractModule {}

function readExpectedPackageVersion(): string {
  const packageJson = JSON.parse(
    readFileSync(resolve(__dirname, '../../package.json'), 'utf8'),
  ) as { version?: unknown }

  if (typeof packageJson.version !== 'string') {
    throw new Error('Test package version is missing')
  }

  return packageJson.version
}

async function createPreviewApplication(
  rootModule: Type<unknown>,
  options: NestApplicationOptions,
): Promise<INestApplication> {
  return NestFactory.create(rootModule, {
    ...options,
    logger: false,
  })
}

function observeApplicationClose(
  application: INestApplication,
): { application: INestApplication; closeSpy: jest.Mock } {
  const closeApplication = application.close.bind(application)
  const closeSpy = jest.fn(() => closeApplication())

  return {
    application: new Proxy(application, {
      get(target, property) {
        if (property === 'close') {
          return closeSpy
        }

        return Reflect.get(target, property, target) as unknown
      },
    }),
    closeSpy,
  }
}

describe('createOpenApiDocument', () => {
  it('builds the fixed baseline, includes ApiError, and emits a missing-operation sentinel', async () => {
    let closeSpy: jest.Mock | undefined
    const applicationFactory: OpenApiApplicationFactory = async (
      rootModule: Type<unknown>,
      options: NestApplicationOptions,
    ) => {
      expect(options).toEqual({
        preview: true,
        logger: false,
        abortOnError: false,
      })
      const application = await createPreviewApplication(
        rootModule,
        options,
      )
      const observed = observeApplicationClose(application)
      closeSpy = observed.closeSpy
      return observed.application
    }

    const document = await createOpenApiDocument(
      MissingOperationIdModule,
      applicationFactory,
    )

    expect(document.openapi).toBe('3.0.3')
    expect(document.info).toMatchObject({
      title: 'Qianshu DMS API',
      description:
        '千树 DMS 内部管理接口。Web 默认使用 Cookie Session，小程序接口使用 Bearer 会话；' +
        '错误响应统一为 ApiError 并携带 X-Request-Id。本文档由离线快照生成，不提供在线 Swagger 路由。',
      version: readExpectedPackageVersion(),
    })
    expect(document.tags).toEqual(
      OPENAPI_TAGS.map(tag => ({ name: tag.name, description: tag.description })),
    )
    expect(document.components?.securitySchemes).toEqual({
      sessionCookie: {
        type: 'apiKey',
        in: 'cookie',
        name: '__Host-qianshu_session',
      },
      bearerSession: {
        type: 'http',
        scheme: 'bearer',
        bearerFormat: 'opaque',
      },
    })
    expect(
      document.paths['/api/missing-operation-id']?.get?.operationId,
    ).toBe(
      `${MISSING_OPERATION_ID_PREFIX}MissingOperationIdController_getWithoutExplicitOperationId`,
    )
    expect(document.components?.schemas?.ApiError).toEqual({
      type: 'object',
      properties: {
        code: { type: 'string', description: '错误码。', example: 'INTERNAL_ERROR' },
        message: { type: 'string', description: '公开错误信息。', example: '服务器内部错误' },
        fieldErrors: {
          type: 'object',
          description: '字段校验错误映射。',
          additionalProperties: {
            type: 'array',
            items: { type: 'string' },
          },
        },
        issues: {
          description: '结构化业务校验问题；客户端可据此定位渠道、消息项与字段',
          type: 'array',
          items: { $ref: '#/components/schemas/ApiErrorIssue' },
        },
        requestId: { type: 'string', description: '服务端生成的请求 ID。', example: 'req_00000000-0000-4000-8000-000000000001' },
      },
      required: ['code', 'message', 'requestId'],
    })
    expect(document.components?.schemas?.ApiErrorIssue).toEqual({
      type: 'object',
      properties: {
        code: { type: 'string', description: '问题码。', example: 'CHANNEL_CONTENT_INVALID' },
        message: { type: 'string', description: '问题说明。', example: '渠道内容不合法' },
        field: { type: 'string', description: '出错字段路径，例如 content 或 cover.mediaAssetId', example: 'content' },
        itemIndex: { type: 'number', description: '出错项在所属集合中的 0-based 序号', example: 0 },
        channel: { type: 'string', description: '业务渠道标识，例如 IN_APP 或 WECOM', example: 'IN_APP' },
      },
      required: ['code', 'message'],
    })
    expect(closeSpy).toHaveBeenCalledTimes(1)
  })

  it('does not initialize, listen or expose Swagger routes while scanning metadata', async () => {
    const application = {
      setGlobalPrefix: jest.fn(),
      init: jest.fn(),
      listen: jest.fn(),
      close: jest.fn().mockResolvedValue(undefined),
    } as unknown as INestApplication
    const applicationFactory = jest
      .fn<ReturnType<OpenApiApplicationFactory>, Parameters<OpenApiApplicationFactory>>()
      .mockResolvedValue(application)
    const document = {
      openapi: '3.0.3',
      info: { title: 'Qianshu DMS API', version: '0.0.0' },
      paths: {},
    }
    const createDocumentSpy = jest
      .spyOn(SwaggerModule, 'createDocument')
      .mockReturnValue(document)
    const setupSpy = jest.spyOn(SwaggerModule, 'setup')

    try {
      await expect(
        createOpenApiDocument(
          MissingOperationIdModule,
          applicationFactory,
        ),
      ).resolves.toBe(document)
      expect(applicationFactory).toHaveBeenCalledWith(
        MissingOperationIdModule,
        {
          preview: true,
          logger: false,
          abortOnError: false,
        },
      )
      expect(application.setGlobalPrefix).toHaveBeenCalledWith('api')
      expect(application.init).not.toHaveBeenCalled()
      expect(application.listen).not.toHaveBeenCalled()
      expect(setupSpy).not.toHaveBeenCalled()
      expect(application.close).toHaveBeenCalledTimes(1)
    } finally {
      createDocumentSpy.mockRestore()
      setupSpy.mockRestore()
    }
  })

  it('closes the preview application when document creation fails', async () => {
    let closeSpy: jest.Mock | undefined
    const applicationFactory: OpenApiApplicationFactory = async (
      rootModule: Type<unknown>,
      options: NestApplicationOptions,
    ) => {
      const application = await createPreviewApplication(
        rootModule,
        options,
      )
      const observed = observeApplicationClose(application)
      closeSpy = observed.closeSpy
      return observed.application
    }
    const createDocumentSpy = jest
      .spyOn(SwaggerModule, 'createDocument')
      .mockImplementationOnce(() => {
        throw new Error('contract document failure')
      })

    try {
      await expect(
        createOpenApiDocument(
          MissingOperationIdModule,
          applicationFactory,
        ),
      ).rejects.toThrow('contract document failure')
      expect(closeSpy).toHaveBeenCalledTimes(1)
    } finally {
      createDocumentSpy.mockRestore()
    }
  })

  it('publishes the dedicated health operation and Terminus response schemas', async () => {
    const document = await createOpenApiDocument(
      HealthContractModule,
      createPreviewApplication,
    )
    const operation = document.paths['/api/health']?.get
    const contractMetadata = operation
      ? (Reflect.get(
          operation,
          'x-qianshu-contract',
        ) as unknown)
      : undefined

    expect(operation).toBeDefined()
    expect(operation?.operationId).toBe('health_get')
    expect(operation?.tags).toEqual(['health'])
    expect(contractMetadata).toEqual({
      kind: 'health',
      authentication: false,
      authorization: false,
      resourceLocator: false,
      conflict: false,
      validation: false,
    })
    expect(Object.keys(operation?.responses ?? {}).sort()).toEqual([
      '200',
      '503',
    ])

    for (const [status, schemaName] of [
      ['200', 'HealthSuccessResponseDto'],
      ['503', 'HealthFailureResponseDto'],
    ] as const) {
      const response = operation?.responses[status]
      expect(response).toBeDefined()
      expect(response).not.toHaveProperty('$ref')

      if (!response || '$ref' in response) {
        throw new Error(`Missing inline health response ${status}`)
      }

      expect(response.headers?.['X-Request-Id']).toEqual({
        description: '服务端生成、用于关联请求日志的请求 ID。',
        schema: { type: 'string' },
      })
      expect(response.content?.['application/json']?.schema).toEqual({
        $ref: `#/components/schemas/${schemaName}`,
      })
    }

    const indicatorMapSchema = {
      type: 'object',
      additionalProperties: {
        type: 'object',
        properties: {
          status: { type: 'string', description: '探针状态。', example: 'up' },
        },
        required: ['status'],
        additionalProperties: true,
      },
    }
    expect(document.components?.schemas?.HealthSuccessResponseDto).toEqual({
      type: 'object',
      properties: {
        status: { type: 'string', enum: ['ok'], description: '健康状态：ok 表示服务正常。', example: 'ok' },
        info: { ...indicatorMapSchema, description: '各健康探针的详细信息映射。' },
        error: { ...indicatorMapSchema, description: '各健康探针的错误信息映射。' },
        details: { ...indicatorMapSchema, description: '各健康探针的附加详情映射。' },
      },
      required: ['status', 'info', 'error', 'details'],
    })
    expect(document.components?.schemas?.HealthFailureResponseDto).toEqual({
      type: 'object',
      properties: {
        status: { type: 'string', enum: ['error'], description: '健康状态：error 表示服务异常。', example: 'error' },
        info: { ...indicatorMapSchema, description: '各健康探针的详细信息映射。' },
        error: { ...indicatorMapSchema, description: '各健康探针的错误信息映射。' },
        details: { ...indicatorMapSchema, description: '各健康探针的附加详情映射。' },
      },
      required: ['status', 'info', 'error', 'details'],
    })
  })
})
