import assert from 'node:assert/strict'
import * as fs from 'node:fs/promises'
import os from 'node:os'
import path from 'node:path'
import test from 'node:test'

import {
  assertOpenApiDocumentation,
  collectDocumentationGaps,
  createEmptyDocumentationBaseline,
  normalizeDocumentationBaseline,
  serializeDocumentationBaseline,
  writeDocumentationBaseline,
} from './openapi-doc-quality.mjs'

function createDocument() {
  return {
    openapi: '3.0.3',
    info: {
      title: 'Fixture API',
      version: '1.0.0',
      description: '用于文档质量检查的测试接口契约。',
    },
    tags: [{ name: 'widgets', description: '控件管理' }],
    paths: {
      '/api/widgets': {
        get: {
          operationId: 'widgets_list',
          summary: '查询控件列表',
          description: '分页返回控件摘要。',
          tags: ['widgets'],
          responses: {
            200: {
              description: '请求成功',
              content: {
                'application/json': {
                  schema: { $ref: '#/components/schemas/WidgetDto' },
                  example: { id: '00000000-0000-4000-8000-000000000001', name: '示例控件' },
                },
              },
            },
          },
        },
        post: {
          operationId: 'widgets_create',
          summary: '创建控件',
          description: '创建并返回控件。',
          tags: ['widgets'],
          requestBody: {
            required: true,
            content: {
              'application/json': {
                schema: { $ref: '#/components/schemas/WidgetInput' },
                example: { name: '示例控件' },
              },
            },
          },
          responses: {
            201: {
              description: '创建成功',
              content: {
                'application/json': {
                  schema: { $ref: '#/components/schemas/WidgetDto' },
                  example: { id: '00000000-0000-4000-8000-000000000001', name: '示例控件' },
                },
              },
            },
          },
        },
      },
      '/api/widgets/{widgetId}': {
        delete: {
          operationId: 'widgets_delete',
          summary: '删除控件',
          description: '删除指定控件。',
          tags: ['widgets'],
          responses: {
            204: {
              description: '无响应内容',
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
            name: { type: 'string', description: '控件名称。', example: '示例控件' },
          },
          required: ['name'],
        },
        WidgetDto: {
          type: 'object',
          properties: {
            id: {
              type: 'string',
              format: 'uuid',
              description: '控件唯一标识。',
              example: '00000000-0000-4000-8000-000000000001',
            },
            name: { type: 'string', description: '控件名称。', example: '示例控件' },
            status: {
              type: 'string',
              enum: ['ACTIVE', 'DISABLED'],
              description: '控件状态：ACTIVE=启用；DISABLED=停用。',
              example: 'ACTIVE',
            },
          },
          required: ['id', 'name'],
        },
      },
    },
  }
}

function gapsOf(mutate) {
  const document = createDocument()
  mutate(document)
  return collectDocumentationGaps(document)
}

test('passes a fully documented minimal contract', () => {
  const document = createDocument()
  assert.deepEqual(collectDocumentationGaps(document), {
    operations: [],
    fields: [],
    examples: [],
    responses: [],
    global: [],
  })
  assert.doesNotThrow(() => assertOpenApiDocumentation(document))
})

test('detects missing or non-Chinese operation summaries and descriptions', () => {
  const missing = gapsOf((document) => {
    document.paths['/api/widgets'].get.summary = ''
    delete document.paths['/api/widgets'].get.description
  })
  assert.deepEqual(missing.operations, ['widgets_list'])

  const english = gapsOf((document) => {
    document.paths['/api/widgets'].post.description = 'Create widget.'
  })
  assert.deepEqual(english.operations, ['widgets_create'])
})

test('detects missing field descriptions and primitive examples with exemptions', () => {
  const document = createDocument()
  document.components.schemas.WidgetDto.properties = {
    ...document.components.schemas.WidgetDto.properties,
    owner: { $ref: '#/components/schemas/WidgetInput' },
    metadata: {
      type: 'object',
      description: '扩展元数据。',
      properties: {
        note: { type: 'string' },
      },
    },
    attachment: { type: 'string', format: 'binary', description: '附件内容。' },
    tags: { type: 'array', items: { type: 'string' }, description: '标签列表。' },
  }
  const gaps = collectDocumentationGaps(document)
  assert.deepEqual(gaps.fields, ['WidgetDto.metadata.note'])
  assert.deepEqual(gaps.examples, [
    'field:WidgetDto.metadata.note',
    'field:WidgetDto.tags',
  ])
})

test('detects missing request and response examples and response descriptions', () => {
  const document = createDocument()
  delete document.paths['/api/widgets'].post.requestBody.content['application/json'].example
  delete document.paths['/api/widgets'].get.responses['200'].content['application/json'].example
  document.paths['/api/widgets'].get.responses['200'].description = ''
  const gaps = collectDocumentationGaps(document)
  assert.deepEqual(gaps.examples, ['widgets_create:request', 'widgets_list:response'])
  assert.deepEqual(gaps.responses, ['widgets_list:200'])
})

test('exempts HEAD, 204 and binary responses from body examples', () => {
  const document = createDocument()
  document.paths['/api/widgets/{widgetId}'].head = {
    operationId: 'widgets_exist',
    summary: '检查控件是否存在',
    description: '仅返回响应头，不返回响应体。',
    tags: ['widgets'],
    responses: {
      200: { description: '资源存在', content: { 'application/json': { schema: { type: 'string' } } } },
    },
  }
  document.paths['/api/widgets'].get.responses['200'].content['application/octet-stream'] = {
    schema: { type: 'string', format: 'binary' },
  }
  const gaps = collectDocumentationGaps(document)
  assert.deepEqual(gaps.examples, [])
  assert.deepEqual(gaps.fields, [])
})

test('checks multi-part inline body fields but does not require JSON examples', () => {
  const document = createDocument()
  document.paths['/api/widgets'].post.requestBody = {
    required: true,
    content: {
      'multipart/form-data': {
        schema: {
          type: 'object',
          properties: {
            mediaType: { type: 'string', description: '媒体类型。', example: 'IMAGE' },
            file: { type: 'string', format: 'binary', description: '文件内容。' },
          },
        },
      },
    },
  }
  const gaps = collectDocumentationGaps(document)
  assert.deepEqual(gaps.fields, [])
  assert.deepEqual(gaps.examples, [])
})

test('detects missing parameter descriptions and examples', () => {
  const document = createDocument()
  document.paths['/api/widgets'].get.parameters = [
    {
      name: 'page',
      in: 'query',
      required: false,
      schema: { type: 'integer' },
    },
  ]
  const missing = collectDocumentationGaps(document)
  assert.deepEqual(missing.fields, ['widgets_list:parameter:query:page'])
  assert.deepEqual(missing.examples, ['field:widgets_list:parameter:query:page'])

  document.paths['/api/widgets'].get.parameters[0].description = '页码，从 1 开始。'
  document.paths['/api/widgets'].get.parameters[0].example = 1
  const complete = collectDocumentationGaps(document)
  assert.deepEqual(complete.fields, [])
  assert.deepEqual(complete.examples, [])
})

test('detects missing global info description and tag descriptions', () => {
  const document = createDocument()
  document.info.description = ''
  document.tags[0].description = 'Widgets'
  document.paths['/api/widgets'].get.tags = ['unknown']
  const gaps = collectDocumentationGaps(document)
  assert.deepEqual(gaps.global, [
    'info.description',
    'operation-tag:unknown',
    'tag:widgets',
  ])
})

test('baseline subset mode blocks new gaps but allows stale entries', () => {
  const document = createDocument()
  delete document.components.schemas.WidgetDto.properties.name.description
  const baseline = {
    version: 1,
    operations: ['legacy_operation'],
    fields: [],
    examples: [],
  }
  assert.throws(
    () => assertOpenApiDocumentation(document, { baseline, mode: 'subset' }),
    /fields=1/,
  )
  assert.doesNotThrow(() => assertOpenApiDocumentation(createDocument(), {
    baseline,
    mode: 'subset',
  }))
})

test('baseline exact mode rejects stale entries to prevent fixed docs regressing', () => {
  const document = createDocument()
  assert.throws(
    () => assertOpenApiDocumentation(document, {
      baseline: { version: 1, operations: ['legacy_operation'], fields: [], examples: [] },
      mode: 'exact',
    }),
    /baseline is stale/,
  )
  assert.doesNotThrow(() => assertOpenApiDocumentation(document, {
    baseline: createEmptyDocumentationBaseline(),
    mode: 'exact',
  }))
})

test('normalizes and serializes baselines deterministically', () => {
  assert.deepEqual(
    normalizeDocumentationBaseline({
      operations: ['b', 'a', 'a'],
      fields: [],
      examples: ['c'],
    }),
    { version: 1, operations: ['a', 'b'], fields: [], examples: ['c'] },
  )
  const serialized = serializeDocumentationBaseline({
    version: 1,
    operations: ['b', 'a'],
    fields: [],
    examples: [],
  })
  assert.equal(serialized, '{\n  "version": 1,\n  "operations": [\n    "a",\n    "b"\n  ],\n  "fields": [],\n  "examples": []\n}\n')
  assert.throws(() => normalizeDocumentationBaseline({ operations: 'x' }), /Invalid OpenAPI documentation baseline/)
})

test('writes a baseline from the tracked snapshot in an isolated repository', async () => {
  const directory = await fs.mkdtemp(path.join(os.tmpdir(), 'qianshu-doc-baseline-'))
  try {
    await fs.mkdir(path.join(directory, 'server', 'openapi'), { recursive: true })
    await fs.mkdir(path.join(directory, 'scripts'), { recursive: true })
    const document = createDocument()
    delete document.components.schemas.WidgetDto.properties.name.description
    await fs.writeFile(
      path.join(directory, 'server', 'openapi', 'openapi.json'),
      `${JSON.stringify(document, null, 2)}\n`,
    )
    const baseline = await writeDocumentationBaseline({ repositoryRoot: directory })
    assert.deepEqual(baseline.fields, ['WidgetDto.name'])
    const written = JSON.parse(
      await fs.readFile(path.join(directory, 'scripts', 'openapi-doc-baseline.json'), 'utf8'),
    )
    assert.deepEqual(written.fields, ['WidgetDto.name'])
  } finally {
    await fs.rm(directory, { recursive: true, force: true })
  }
})
