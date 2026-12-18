const API_ERROR_REF = '#/components/schemas/ApiError'

function requestIdHeader() {
  return {
    'X-Request-Id': {
      schema: { type: 'string' },
    },
  }
}

function jsonResponse(schemaRef, mediaType = 'application/json', example = {}) {
  return {
    description: '响应结果',
    headers: requestIdHeader(),
    content: {
      [mediaType]: {
        schema: { $ref: schemaRef },
        example,
      },
    },
  }
}

function apiErrorResponse(mediaType = 'application/json') {
  return jsonResponse(API_ERROR_REF, mediaType)
}

function noContentResponse() {
  return {
    description: '无响应内容',
    headers: requestIdHeader(),
  }
}

function binaryResponse() {
  return {
    description: '文件内容',
    headers: requestIdHeader(),
    content: {
      'application/pdf': {
        schema: {
          type: 'string',
          format: 'binary',
        },
      },
    },
  }
}

function contractMetadata(kind, overrides = {}) {
  return {
    kind,
    authentication: false,
    authorization: false,
    resourceLocator: false,
    conflict: false,
    validation: false,
    ...overrides,
  }
}

/**
 * 构造一份完全有效、可独立变异的 OpenAPI 基线。
 *
 * fixture 故意同时使用 schema、parameter、requestBody 与 response 的本地
 * `$ref`，并在 component 名中包含 `~` 和 `/`，让基线本身即可覆盖 JSON
 * Pointer 的 `~0`/`~1` 解码。递归与 diamond components 默认不参与成功响应，
 * 测试可用一次 `$ref` 替换将其接入任一操作。
 */
export function createValidContractFixture() {
  return {
    openapi: '3.0.3',
    info: {
      title: 'Qianshu DMS API fixture',
      version: '1.0.0',
      description: '测试接口契约文档：do-not-log-openapi-document-body',
    },
    paths: {
      '/api/health': {
        get: {
          operationId: 'health_get',
          summary: '健康检查',
          description: '返回服务健康状态。',
          'x-qianshu-contract': contractMetadata('health'),
          responses: {
            200: {
              $ref: '#/components/responses/Health~0Success~1Response',
            },
            503: jsonResponse(
              '#/components/schemas/HealthFailureResponse',
            ),
          },
        },
      },
      '/api/widgets': {
        post: {
          operationId: 'widget_create',
          summary: '创建控件',
          description: '创建并返回控件结果。',
          'x-qianshu-contract': contractMetadata('application'),
          requestBody: {
            $ref: '#/components/requestBodies/WidgetCreateRequest',
          },
          responses: {
            201: jsonResponse(
              '#/components/schemas/WidgetCreateResponse',
            ),
            400: apiErrorResponse(),
            500: apiErrorResponse(),
          },
        },
      },
      '/api/widgets/{widgetId}': {
        parameters: [
          {
            $ref: '#/components/parameters/Widget~0Id~1Path',
          },
        ],
        put: {
          operationId: 'widget_update',
          summary: '更新控件',
          description: '按标识更新控件信息。',
          'x-qianshu-contract': contractMetadata('application', {
            authentication: true,
            authorization: true,
            resourceLocator: true,
            conflict: true,
            validation: true,
          }),
          responses: {
            200: jsonResponse(
              '#/components/schemas/Widget~0Response~1V1',
            ),
            400: apiErrorResponse(),
            401: apiErrorResponse(),
            403: apiErrorResponse(),
            404: apiErrorResponse(),
            409: apiErrorResponse(),
            418: {
              $ref: '#/components/responses/TeapotErrorResponse',
            },
            422: apiErrorResponse(),
            500: apiErrorResponse(),
          },
        },
        delete: {
          operationId: 'widget_delete',
          summary: '删除控件',
          description: '删除指定控件。',
          'x-qianshu-contract': contractMetadata('application'),
          responses: {
            204: noContentResponse(),
            400: apiErrorResponse(),
            500: apiErrorResponse(),
          },
        },
      },
      '/api/reports': {
        get: {
          operationId: 'report_download',
          summary: '下载报表',
          description: '按格式下载二进制报表文件。',
          'x-qianshu-contract': contractMetadata('application'),
          parameters: [
            {
              $ref: '#/components/parameters/ReportFormatQuery',
            },
          ],
          responses: {
            200: binaryResponse(),
            400: apiErrorResponse(),
            500: apiErrorResponse(),
          },
        },
      },
    },
    components: {
      parameters: {
        'Widget~Id/Path': {
          name: 'widgetId',
          in: 'path',
          required: true,
          description: '控件唯一标识。',
          example: '00000000-0000-4000-8000-000000000001',
          schema: {
            $ref: '#/components/schemas/Identifier',
          },
        },
        ReportFormatQuery: {
          name: 'format',
          in: 'query',
          required: false,
          description: '报表格式。',
          example: 'pdf',
          schema: { type: 'string' },
        },
      },
      requestBodies: {
        WidgetCreateRequest: {
          required: true,
          content: {
            'application/json': {
              schema: {
                $ref: '#/components/schemas/WidgetInput',
              },
              example: { name: '示例控件' },
            },
          },
        },
      },
      responses: {
        'Health~Success/Response': jsonResponse(
          '#/components/schemas/HealthSuccessResponse',
          'application/json',
          { status: 'ok' },
        ),
        TeapotErrorResponse: apiErrorResponse(
          'application/problem+json',
        ),
      },
      schemas: {
        ApiError: {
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
              type: 'array',
              description: '结构化问题列表。',
              items: { $ref: '#/components/schemas/ApiErrorIssue' },
            },
            requestId: { type: 'string', description: '请求 ID。', example: 'req_00000000-0000-4000-8000-000000000001' },
          },
          required: ['code', 'message', 'requestId'],
        },
        ApiErrorIssue: {
          type: 'object',
          properties: {
            code: { type: 'string', description: '问题码。', example: 'CHANNEL_CONTENT_INVALID' },
            message: { type: 'string', description: '问题说明。', example: '渠道内容不合法' },
            field: { type: 'string', description: '出错字段路径。', example: 'content' },
            itemIndex: { type: 'number', description: '出错项序号。', example: 0 },
            channel: { type: 'string', description: '业务渠道标识。', example: 'IN_APP' },
          },
          required: ['code', 'message'],
        },
        ApiErrorAlias: {
          $ref: API_ERROR_REF,
        },
        Identifier: {
          type: 'string',
        },
        WidgetInput: {
          type: 'object',
          properties: {
            name: { type: 'string', description: '控件名称。', example: '示例控件' },
          },
          required: ['name'],
        },
        WidgetCreateResponse: {
          type: 'object',
          properties: {
            id: {
              $ref: '#/components/schemas/Identifier',
            },
          },
          required: ['id'],
        },
        'Widget~Response/V1': {
          type: 'object',
          properties: {
            id: {
              $ref: '#/components/schemas/Identifier',
            },
            name: { type: 'string', description: '控件名称。', example: '示例控件' },
          },
          required: ['id', 'name'],
        },
        HealthSuccessResponse: {
          type: 'object',
          properties: {
            status: { type: 'string', enum: ['ok'], description: '健康状态：ok 表示正常。', example: 'ok' },
          },
          required: ['status'],
        },
        HealthFailureResponse: {
          type: 'object',
          properties: {
            status: { type: 'string', enum: ['error'], description: '健康状态：error 表示异常。', example: 'error' },
          },
          required: ['status'],
        },
        ForbiddenEnvelope: {
          type: 'object',
          properties: {
            code: { type: 'string', description: '错误码。', example: 'FORBIDDEN' },
            message: { type: 'string', description: '错误信息。', example: '没有权限执行此操作' },
            data: { type: 'object', description: '附加数据。' },
          },
          required: ['code', 'message', 'data'],
        },
        SelfRecursive: {
          type: 'object',
          properties: {
            next: {
              $ref: '#/components/schemas/SelfRecursive',
            },
          },
        },
        IndirectRecursiveA: {
          allOf: [
            {
              $ref: '#/components/schemas/IndirectRecursiveB',
            },
          ],
        },
        IndirectRecursiveB: {
          allOf: [
            {
              $ref: '#/components/schemas/IndirectRecursiveA',
            },
          ],
        },
        DiamondRoot: {
          allOf: [
            { $ref: '#/components/schemas/DiamondLeft' },
            { $ref: '#/components/schemas/DiamondRight' },
          ],
        },
        DiamondLeft: {
          type: 'object',
          properties: {
            shared: {
              $ref: '#/components/schemas/DiamondShared',
            },
          },
        },
        DiamondRight: {
          type: 'object',
          properties: {
            shared: {
              $ref: '#/components/schemas/DiamondShared',
            },
          },
        },
        DiamondShared: {
          type: 'object',
          properties: {
            value: { type: 'string', description: '共享值。', example: '示例值' },
          },
        },
      },
    },
  }
}
