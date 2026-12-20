import type { OpenAPIObject } from '@nestjs/swagger'

import {
  buildSchemaExample,
  materializeOperationExamples,
} from './openapi-examples'

function createDocument(): OpenAPIObject {
  return {
    openapi: '3.0.3',
    info: { title: 'Examples', version: '1.0.0' },
    paths: {
      '/api/widgets': {
        post: {
          operationId: 'widgets_create',
          requestBody: {
            required: true,
            content: {
              'application/json': {
                schema: { $ref: '#/components/schemas/WidgetInput' },
              },
            },
          },
          responses: {
            201: {
              description: '创建成功',
              content: {
                'application/json': {
                  schema: { $ref: '#/components/schemas/WidgetDto' },
                },
              },
            },
          },
        },
      },
      '/api/widgets/{id}': {
        head: {
          operationId: 'widgets_head',
          responses: {
            200: {
              description: '响应头',
              content: {
                'application/json': { schema: { type: 'string' } },
              },
            },
          },
        },
        delete: {
          operationId: 'widgets_delete',
          responses: {
            204: { description: '无内容' },
          },
        },
      },
      '/api/widgets/download': {
        get: {
          operationId: 'widgets_download',
          responses: {
            200: {
              description: '文件内容',
              content: {
                'application/pdf': {
                  schema: { type: 'string', format: 'binary' },
                },
              },
            },
          },
        },
      },
    },
    components: {
      schemas: {
        WidgetInput: {
          type: 'object',
          properties: {
            name: { type: 'string', example: '示例控件' },
            enabled: { type: 'boolean' },
          },
        },
        WidgetDto: {
          type: 'object',
          properties: {
            id: {
              type: 'string',
              format: 'uuid',
              example: '00000000-0000-4000-8000-000000000001',
            },
            status: {
              type: 'string',
              enum: ['ACTIVE', 'DISABLED'],
            },
            parent: { $ref: '#/components/schemas/WidgetDto' },
          },
        },
      },
    },
  }
}

describe('materializeOperationExamples', () => {
  it('根据字段示例与类型补全 JSON 请求和响应示例', () => {
    const document = createDocument()
    materializeOperationExamples(document)
    const post = document.paths['/api/widgets']?.post
    expect(
      post?.requestBody &&
      !('$ref' in post.requestBody) &&
      post.requestBody.content['application/json']?.example,
    ).toEqual({ name: '示例控件', enabled: true })
    expect(
      post?.responses['201'] &&
      !('$ref' in post.responses['201']) &&
      post.responses['201'].content?.['application/json']?.example,
    ).toEqual({
      id: '00000000-0000-4000-8000-000000000001',
      status: 'ACTIVE',
    })
  })

  it('保留显式示例并跳过 HEAD、204 与二进制响应', () => {
    const document = createDocument()
    const post = document.paths['/api/widgets']?.post
    const media =
      post?.requestBody &&
      !('$ref' in post.requestBody)
        ? post.requestBody.content['application/json']
        : undefined
    if (media) media.example = { name: '显式示例' }
    materializeOperationExamples(document)
    expect(media?.example).toEqual({ name: '显式示例' })
    const head = document.paths['/api/widgets/{id}']?.head
    expect(head?.responses['200']).not.toHaveProperty(
      'content.application/json.example',
    )
    expect(document.paths['/api/widgets/download']?.get?.responses['200'])
      .not.toHaveProperty('content.application/pdf.example')
  })

  it('递归引用时跳过循环分支而不抛出异常', () => {
    const document = createDocument()
    expect(
      buildSchemaExample(document, {
        $ref: '#/components/schemas/WidgetDto',
      }),
    ).toEqual({
      id: '00000000-0000-4000-8000-000000000001',
      status: 'ACTIVE',
    })
  })
})
