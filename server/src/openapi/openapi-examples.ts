import type { OpenAPIObject } from '@nestjs/swagger'

const MAX_EXAMPLE_DEPTH = 6
const HTTP_METHODS = [
  'get',
  'put',
  'post',
  'delete',
  'options',
  'head',
  'patch',
  'trace',
] as const
const JSON_MEDIA_TYPE_PATTERN =
  /^application\/(?:[a-z0-9.+-]+\+)?json(?:\s*;.*)?$/iu

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function resolveLocalSchema(
  document: OpenAPIObject,
  reference: string,
): unknown {
  if (!reference.startsWith('#/')) {
    return undefined
  }

  let current: unknown = document
  for (const segment of reference.slice(2).split('/')) {
    const decoded = segment.replaceAll('~1', '/').replaceAll('~0', '~')
    if (!isRecord(current) || !Object.hasOwn(current, decoded)) {
      return undefined
    }
    current = current[decoded]
  }
  return current
}

function hasExampleValue(schema: Record<string, unknown>): boolean {
  if (Object.hasOwn(schema, 'example') && schema.example !== undefined) {
    return true
  }
  if (Object.hasOwn(schema, 'examples')) {
    const examples = schema.examples
    if (Array.isArray(examples)) {
      return examples.length > 0
    }
    if (isRecord(examples)) {
      return Object.keys(examples).length > 0
    }
  }
  return false
}

function primitiveExample(schema: Record<string, unknown>): unknown {
  if (Array.isArray(schema.enum) && schema.enum.length > 0) {
    return schema.enum[0]
  }
  if (schema.default !== undefined) {
    return schema.default
  }
  if (schema.type === 'boolean') {
    return true
  }
  if (schema.type === 'integer' || schema.type === 'number') {
    return 1
  }
  if (schema.type === 'string' || Array.isArray(schema.enum)) {
    switch (schema.format) {
      case 'uuid':
        return '00000000-0000-4000-8000-000000000001'
      case 'date':
        return '2026-12-01'
      case 'date-time':
        return '2026-12-01T08:00:00.000Z'
      case 'email':
        return 'example@example.com'
      case 'password':
        return 'ExamplePass123!'
      case 'binary':
        return undefined
      default:
        return '示例文本'
    }
  }
  return undefined
}

/**
 * 根据 DTO 字段示例和 schema 类型生成完整的操作级示例。
 * 递归引用会跳过当前分支以避免死循环；没有显式字段示例时使用合成默认值，
 * 确保快照中的请求/响应示例始终可读且不泄露真实业务数据。
 */
export function buildSchemaExample(
  document: OpenAPIObject,
  schema: unknown,
  depth = 0,
  ancestors: ReadonlySet<string> = new Set(),
): unknown {
  if (!isRecord(schema) || depth > MAX_EXAMPLE_DEPTH) {
    return undefined
  }

  if (typeof schema.$ref === 'string') {
    if (ancestors.has(schema.$ref)) {
      return undefined
    }
    const target = resolveLocalSchema(document, schema.$ref)
    const nextAncestors = new Set(ancestors)
    nextAncestors.add(schema.$ref)
    return buildSchemaExample(document, target, depth, nextAncestors)
  }

  if (hasExampleValue(schema)) {
    if (Object.hasOwn(schema, 'example') && schema.example !== undefined) {
      return schema.example
    }
    if (Array.isArray(schema.examples) && schema.examples.length > 0) {
      return schema.examples[0]
    }
  }

  if (Array.isArray(schema.allOf)) {
    const merged: Record<string, unknown> = {}
    for (const member of schema.allOf) {
      const value = buildSchemaExample(document, member, depth + 1, ancestors)
      if (isRecord(value)) {
        Object.assign(merged, value)
      }
    }
    if (Object.keys(merged).length > 0) {
      return merged
    }
  }

  for (const compositionKey of ['oneOf', 'anyOf'] as const) {
    const composition = schema[compositionKey]
    if (Array.isArray(composition)) {
      for (const member of composition) {
        const value = buildSchemaExample(document, member, depth + 1, ancestors)
        if (value !== undefined) {
          return value
        }
      }
    }
  }

  if (schema.type === 'object' || isRecord(schema.properties)) {
    const properties = isRecord(schema.properties) ? schema.properties : {}
    if (Object.keys(properties).length === 0) {
      return {}
    }
    const result: Record<string, unknown> = {}
    for (const propertyName of Object.keys(properties)) {
      const value = buildSchemaExample(
        document,
        properties[propertyName],
        depth + 1,
        ancestors,
      )
      if (value !== undefined) {
        result[propertyName] = value
      }
    }
    return result
  }

  if (schema.type === 'array') {
    const item = buildSchemaExample(document, schema.items, depth + 1, ancestors)
    return item === undefined ? [] : [item]
  }

  return primitiveExample(schema)
}

function mediaHasExample(media: Record<string, unknown>): boolean {
  return hasExampleValue(media)
}

function attachExample(
  document: OpenAPIObject,
  media: Record<string, unknown>,
): void {
  if (mediaHasExample(media)) {
    return
  }
  const example = buildSchemaExample(document, media.schema)
  if (example !== undefined) {
    media.example = example
  }
}

function resolveLocalObject(
  document: OpenAPIObject,
  value: unknown,
): Record<string, unknown> | undefined {
  if (!isRecord(value)) {
    return undefined
  }
  if (typeof value.$ref === 'string') {
    const target = resolveLocalSchema(document, value.$ref)
    return isRecord(target) ? target : undefined
  }
  return value
}

/**
 * 为所有适用的 JSON 请求体和成功响应补全操作级示例。
 * 调用方已显式提供的 `example`/`examples` 或 DTO 字段示例保持优先，
 * 该步骤只写文档字段，不改变 schema 结构、校验或运行时行为。
 */
export function materializeOperationExamples(document: OpenAPIObject): void {
  for (const pathItem of Object.values(document.paths)) {
    if (!isRecord(pathItem)) {
      continue
    }
    for (const method of HTTP_METHODS) {
      const operation = pathItem[method]
      if (!isRecord(operation)) {
        continue
      }

      const requestBody = resolveLocalObject(document, operation.requestBody)
      if (isRecord(requestBody) && isRecord(requestBody.content)) {
        for (const [mediaType, media] of Object.entries(requestBody.content)) {
          if (JSON_MEDIA_TYPE_PATTERN.test(mediaType) && isRecord(media)) {
            attachExample(document, media)
          }
        }
      }

      if (method === 'head' || !isRecord(operation.responses)) {
        continue
      }
      for (const [status, rawResponse] of Object.entries(operation.responses)) {
        if (!/^2\d\d$/u.test(status) || status === '204') {
          continue
        }
        const response = resolveLocalObject(document, rawResponse)
        if (!isRecord(response) || !isRecord(response.content)) {
          continue
        }
        for (const [mediaType, media] of Object.entries(response.content)) {
          if (JSON_MEDIA_TYPE_PATTERN.test(mediaType) && isRecord(media)) {
            attachExample(document, media)
          }
        }
      }
    }
  }
}
