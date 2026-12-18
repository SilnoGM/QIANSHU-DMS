import { readFile, writeFile } from 'node:fs/promises'
import path from 'node:path'
import process from 'node:process'
import { fileURLToPath } from 'node:url'

import {
  ContractValidationError,
  collectOperations,
  parseOpenApiSnapshot,
  serializeOpenApiSnapshot,
} from './openapi-contract.mjs'
import { isDirectEntry } from './run-command.mjs'

const CJK_PATTERN = /[\u3400-\u4dbf\u4e00-\u9fff]/u
const JSON_MEDIA_TYPE_PATTERN = /^application\/(?:[a-z0-9.+-]+\+)?json(?:\s*;.*)?$/iu
const SAMPLE_LIMIT = 5
const BASELINE_VERSION = 1
const DEFAULT_BASELINE = Object.freeze({
  version: BASELINE_VERSION,
  operations: Object.freeze([]),
  fields: Object.freeze([]),
  examples: Object.freeze([]),
})

const scriptsDirectory = path.dirname(fileURLToPath(import.meta.url))
const defaultRepositoryRoot = path.resolve(scriptsDirectory, '..')

function isRecord(value) {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function decodePointerSegment(segment) {
  return segment.replaceAll('~1', '/').replaceAll('~0', '~')
}

/**
 * 解析 OpenAPI 本地 `$ref`；外部或不可解析引用交给结构检查拒绝，这里保持原值以免误判为缺失。
 */
function resolveLocalReference(document, value) {
  if (!isRecord(value) || typeof value.$ref !== 'string') {
    return value
  }
  if (!value.$ref.startsWith('#/')) {
    return value
  }
  let current = document
  for (const rawSegment of value.$ref.slice(2).split('/')) {
    const segment = decodePointerSegment(rawSegment)
    if (!isRecord(current) || !Object.hasOwn(current, segment)) {
      return value
    }
    current = current[segment]
  }
  return current
}

function isChineseText(value) {
  return (
    typeof value === 'string'
    && value.trim().length > 0
    && CJK_PATTERN.test(value)
  )
}

function hasExampleValue(schema) {
  if (!isRecord(schema)) {
    return false
  }
  if (Object.hasOwn(schema, 'example') && schema.example !== undefined) {
    return !(typeof schema.example === 'string' && schema.example.trim().length === 0)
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

function hasMediaExample(media) {
  if (!isRecord(media)) {
    return false
  }
  return hasExampleValue(media)
}

function isJsonMediaType(mediaType) {
  return JSON_MEDIA_TYPE_PATTERN.test(mediaType)
}

function isSuccessStatus(status) {
  return /^2\d\d$/u.test(status)
}

function isRefSchema(schema) {
  return isRecord(schema) && typeof schema.$ref === 'string'
}

function isComposedSchema(schema) {
  return isRecord(schema)
    && (Array.isArray(schema.allOf)
      || Array.isArray(schema.oneOf)
      || Array.isArray(schema.anyOf))
}

function isPrimitiveSchema(schema) {
  if (!isRecord(schema) || isRefSchema(schema) || isComposedSchema(schema)) {
    return false
  }
  if (schema.type === 'object') {
    return false
  }
  if (schema.type === 'array') {
    const items = schema.items
    return isRecord(items)
      && !isRefSchema(items)
      && !isComposedSchema(items)
      && items.type !== 'object'
      && items.format !== 'binary'
      && (items.type === 'string'
        || items.type === 'number'
        || items.type === 'integer'
        || items.type === 'boolean'
        || Array.isArray(items.enum))
  }
  if (schema.format === 'binary') {
    return false
  }
  return (
    schema.type === 'string'
    || schema.type === 'number'
    || schema.type === 'integer'
    || schema.type === 'boolean'
    || Array.isArray(schema.enum)
  )
}

function addGap(set, key) {
  set.add(key)
}

function checkFieldSchema(schema, key, fieldGaps, exampleGaps) {
  if (!isRecord(schema) || isRefSchema(schema)) {
    return
  }
  if (!isChineseText(schema.description)) {
    addGap(fieldGaps, key)
  }
  if (isPrimitiveSchema(schema) && !hasExampleValue(schema)) {
    addGap(exampleGaps, `field:${key}`)
  }
}

/**
 * 递归遍历 inline schema 的属性，键名保留操作位置以便稳定生成基线；
 * `$ref` 目标由 components 遍历负责，不在容器字段重复要求描述或示例。
 */
function walkInlineSchema(document, schema, prefix, fieldGaps, exampleGaps) {
  if (!isRecord(schema) || isRefSchema(schema)) {
    return
  }
  if (isRecord(schema.properties)) {
    for (const propertyName of Object.keys(schema.properties).sort()) {
      const propertySchema = schema.properties[propertyName]
      const propertyKey = `${prefix}.${propertyName}`
      checkFieldSchema(propertySchema, propertyKey, fieldGaps, exampleGaps)
      walkInlineSchema(
        document,
        propertySchema,
        propertyKey,
        fieldGaps,
        exampleGaps,
      )
    }
  }
  if (isRecord(schema.items)) {
    walkInlineSchema(
      document,
      schema.items,
      `${prefix}[]`,
      fieldGaps,
      exampleGaps,
    )
  }
  if (isRecord(schema.additionalProperties)) {
    walkInlineSchema(
      document,
      schema.additionalProperties,
      `${prefix}.*`,
      fieldGaps,
      exampleGaps,
    )
  }
  for (const compositionKey of ['allOf', 'oneOf', 'anyOf']) {
    const composition = schema[compositionKey]
    if (!Array.isArray(composition)) {
      continue
    }
    for (const [index, member] of composition.entries()) {
      walkInlineSchema(
        document,
        member,
        `${prefix}.${compositionKey}[${index}]`,
        fieldGaps,
        exampleGaps,
      )
    }
  }
}

function collectComponentFieldGaps(document, fieldGaps, exampleGaps) {
  const schemas = document.components?.schemas
  if (!isRecord(schemas)) {
    return
  }
  for (const schemaName of Object.keys(schemas).sort()) {
    const schema = schemas[schemaName]
    if (!isRecord(schema) || !isRecord(schema.properties)) {
      continue
    }
    for (const propertyName of Object.keys(schema.properties).sort()) {
      const propertySchema = schema.properties[propertyName]
      const propertyKey = `${schemaName}.${propertyName}`
      checkFieldSchema(propertySchema, propertyKey, fieldGaps, exampleGaps)
      walkInlineSchema(
        document,
        propertySchema,
        propertyKey,
        fieldGaps,
        exampleGaps,
      )
    }
  }
}

function collectInlineFieldGaps(document, fieldGaps, exampleGaps) {
  for (const record of collectOperations(document)) {
    const { operation } = record
    const operationId = typeof operation.operationId === 'string'
      ? operation.operationId
      : `${record.method} ${record.path}`
    if (isRecord(operation.requestBody)) {
      const requestBody = resolveLocalReference(document, operation.requestBody)
      if (isRecord(requestBody) && isRecord(requestBody.content)) {
        for (const [mediaType, media] of Object.entries(requestBody.content)) {
          if (!isRecord(media)) {
            continue
          }
          // 仅遍历非 $ref 的内联 schema；$ref 目标的字段由 components 负责。
          if (isRecord(media.schema) && !isRefSchema(media.schema)) {
            walkInlineSchema(
              document,
              media.schema,
              `${operationId}:request`,
              fieldGaps,
              exampleGaps,
            )
          }
          void mediaType
        }
      }
    }
    if (!isRecord(operation.responses)) {
      continue
    }
    for (const status of Object.keys(operation.responses).sort()) {
      const response = resolveLocalReference(document, operation.responses[status])
      if (!isRecord(response) || !isRecord(response.content)) {
        continue
      }
      for (const [mediaType, media] of Object.entries(response.content)) {
        if (!isRecord(media)) {
          continue
        }
        if (isRecord(media.schema) && !isRefSchema(media.schema)) {
          walkInlineSchema(
            document,
            media.schema,
            `${operationId}:response:${status}`,
            fieldGaps,
            exampleGaps,
          )
        }
        void mediaType
      }
    }
  }
}

function operationHasRequestExample(document, operation) {
  if (!isRecord(operation.requestBody)) {
    return true
  }
  const requestBody = resolveLocalReference(document, operation.requestBody)
  if (!isRecord(requestBody) || !isRecord(requestBody.content)) {
    return true
  }
  for (const [mediaType, media] of Object.entries(requestBody.content)) {
    if (!isJsonMediaType(mediaType)) {
      continue
    }
    if (!hasMediaExample(media)) {
      return false
    }
  }
  return true
}

function operationHasResponseExample(document, record) {
  const { operation, method } = record
  if (method === 'head' || !isRecord(operation.responses)) {
    return true
  }
  for (const status of Object.keys(operation.responses).sort()) {
    if (!isSuccessStatus(status) || status === '204') {
      continue
    }
    const response = resolveLocalReference(document, operation.responses[status])
    if (!isRecord(response) || !isRecord(response.content)) {
      continue
    }
    for (const [mediaType, media] of Object.entries(response.content)) {
      if (!isJsonMediaType(mediaType)) {
        continue
      }
      if (!hasMediaExample(media)) {
        return false
      }
    }
  }
  return true
}

function collectOperationGaps(
  document,
  operationGaps,
  fieldGaps,
  exampleGaps,
  responseGaps,
) {
  for (const record of collectOperations(document)) {
    const { operation } = record
    const operationId = typeof operation.operationId === 'string' && operation.operationId.length > 0
      ? operation.operationId
      : `${record.method}:${record.path}`
    const missingDocs = !isChineseText(operation.summary)
      || !isChineseText(operation.description)
    if (missingDocs) {
      addGap(operationGaps, operationId)
    }
    if (!operationHasRequestExample(document, operation)) {
      addGap(exampleGaps, `${operationId}:request`)
    }
    if (!operationHasResponseExample(document, record)) {
      addGap(exampleGaps, `${operationId}:response`)
    }
    const parameters = Array.isArray(operation.parameters)
      ? operation.parameters
      : []
    for (const rawParameter of parameters) {
      const parameter = resolveLocalReference(document, rawParameter)
      if (
        !isRecord(parameter)
        || typeof parameter.name !== 'string'
        || typeof parameter.in !== 'string'
      ) {
        continue
      }
      const parameterKey = `${operationId}:parameter:${parameter.in}:${parameter.name}`
      if (!isChineseText(parameter.description)) {
        addGap(fieldGaps, parameterKey)
      }
      const parameterSchema = resolveLocalReference(document, parameter.schema)
      if (
        isPrimitiveSchema(parameterSchema)
        && !hasExampleValue(parameter)
        && !hasExampleValue(parameterSchema)
      ) {
        addGap(exampleGaps, `field:${parameterKey}`)
      }
    }
    if (isRecord(operation.responses)) {
      for (const status of Object.keys(operation.responses).sort()) {
        const response = resolveLocalReference(document, operation.responses[status])
        if (!isRecord(response)) {
          continue
        }
        if (!isChineseText(response.description)) {
          addGap(responseGaps, `${operationId}:${status}`)
        }
      }
    }
  }
}

function collectGlobalDocumentGaps(document, globalGaps) {
  const info = isRecord(document.info) ? document.info : {}
  if (!isChineseText(info.description)) {
    addGap(globalGaps, 'info.description')
  }
  const topLevelTags = Array.isArray(document.tags) ? document.tags : []
  const knownTags = new Set()
  for (const tag of topLevelTags) {
    if (!isRecord(tag) || typeof tag.name !== 'string' || tag.name.length === 0) {
      addGap(globalGaps, 'tags.invalid')
      continue
    }
    knownTags.add(tag.name)
    if (!isChineseText(tag.description)) {
      addGap(globalGaps, `tag:${tag.name}`)
    }
  }
  for (const record of collectOperations(document)) {
    const tags = Array.isArray(record.operation.tags) ? record.operation.tags : []
    for (const tag of tags) {
      if (typeof tag !== 'string' || !knownTags.has(tag)) {
        addGap(globalGaps, `operation-tag:${String(tag)}`)
      }
    }
  }
}

/**
 * 汇总所有 OpenAPI 人读文档缺口。返回值全部使用稳定排序，便于生成可比较基线；
 * 缺失键只包含 operationId、schema 路径等契约标识，不携带文档正文或敏感内容。
 */
export function collectDocumentationGaps(document) {
  if (!isRecord(document)) {
    throw new ContractValidationError('Invalid OpenAPI document for documentation check')
  }
  const operationGaps = new Set()
  const fieldGaps = new Set()
  const exampleGaps = new Set()
  const responseGaps = new Set()
  const globalGaps = new Set()

  collectOperationGaps(
    document,
    operationGaps,
    fieldGaps,
    exampleGaps,
    responseGaps,
  )
  collectComponentFieldGaps(document, fieldGaps, exampleGaps)
  collectInlineFieldGaps(document, fieldGaps, exampleGaps)
  collectGlobalDocumentGaps(document, globalGaps)

  return {
    operations: [...operationGaps].sort(),
    fields: [...fieldGaps].sort(),
    examples: [...exampleGaps].sort(),
    responses: [...responseGaps].sort(),
    global: [...globalGaps].sort(),
  }
}

export function createEmptyDocumentationBaseline() {
  return {
    version: BASELINE_VERSION,
    operations: [],
    fields: [],
    examples: [],
  }
}

export function normalizeDocumentationBaseline(value) {
  if (value === undefined || value === null) {
    return createEmptyDocumentationBaseline()
  }
  if (!isRecord(value)) {
    throw new ContractValidationError('Invalid OpenAPI documentation baseline')
  }
  const keys = Object.keys(value).sort()
  if (
    keys.includes('version')
    && value.version !== BASELINE_VERSION
  ) {
    throw new ContractValidationError('Unsupported OpenAPI documentation baseline version')
  }
  for (const key of ['operations', 'fields', 'examples']) {
    if (!Array.isArray(value[key]) || value[key].some(item => typeof item !== 'string')) {
      throw new ContractValidationError('Invalid OpenAPI documentation baseline')
    }
  }
  return {
    version: BASELINE_VERSION,
    operations: [...new Set(value.operations)].sort(),
    fields: [...new Set(value.fields)].sort(),
    examples: [...new Set(value.examples)].sort(),
  }
}

export function serializeDocumentationBaseline(baseline) {
  const normalized = normalizeDocumentationBaseline(baseline)
  return `${serializeOpenApiSnapshot(normalized).trimEnd()}\n`
}

function formatSample(label, values) {
  const sample = values.slice(0, SAMPLE_LIMIT).join(', ')
  const suffix = values.length > SAMPLE_LIMIT ? ` ... (+${values.length - SAMPLE_LIMIT})` : ''
  return `${label}=${values.length}${sample ? ` [${sample}${suffix}]` : ''}`
}

/**
 * 校验文档质量。subset 模式只阻止新增缺失并允许基线暂时过期；
 * exact 模式要求缺失集合与基线完全一致，防止已修复内容回退后仍被旧基线放行。
 */
export function assertOpenApiDocumentation(
  document,
  { baseline, mode = 'exact' } = {},
) {
  const gaps = collectDocumentationGaps(document)
  const normalizedBaseline = normalizeDocumentationBaseline(baseline)
  const hardGaps = [...gaps.responses, ...gaps.global]
  if (hardGaps.length > 0) {
    throw new ContractValidationError(
      `OpenAPI documentation check failed: ${formatSample('responses', gaps.responses)} ${formatSample('global', gaps.global)}`,
    )
  }
  const missing = {
    operations: gaps.operations,
    fields: gaps.fields,
    examples: gaps.examples,
  }

  const newOperations = missing.operations.filter(item => !normalizedBaseline.operations.includes(item))
  const newFields = missing.fields.filter(item => !normalizedBaseline.fields.includes(item))
  const newExamples = missing.examples.filter(item => !normalizedBaseline.examples.includes(item))
  if (newOperations.length > 0 || newFields.length > 0 || newExamples.length > 0) {
    throw new ContractValidationError(
      `OpenAPI documentation check failed: ${formatSample('operations', newOperations)} ${formatSample('fields', newFields)} ${formatSample('examples', newExamples)}`,
    )
  }

  if (mode === 'exact') {
    const staleOperations = normalizedBaseline.operations.filter(item => !missing.operations.includes(item))
    const staleFields = normalizedBaseline.fields.filter(item => !missing.fields.includes(item))
    const staleExamples = normalizedBaseline.examples.filter(item => !missing.examples.includes(item))
    if (staleOperations.length > 0 || staleFields.length > 0 || staleExamples.length > 0) {
      throw new ContractValidationError(
        `OpenAPI documentation baseline is stale: ${formatSample('operations', staleOperations)} ${formatSample('fields', staleFields)} ${formatSample('examples', staleExamples)}`,
      )
    }
  }

  return gaps
}

function resolveReadFile(fileSystem) {
  return typeof fileSystem?.readFile === 'function'
    ? fileSystem.readFile.bind(fileSystem)
    : readFile
}

function resolveWriteFile(fileSystem) {
  return typeof fileSystem?.writeFile === 'function'
    ? fileSystem.writeFile.bind(fileSystem)
    : writeFile
}

async function readBaselineFile(fileSystem, baselinePath) {
  try {
    const contents = await resolveReadFile(fileSystem)(baselinePath, 'utf8')
    return normalizeDocumentationBaseline(JSON.parse(contents))
  } catch (error) {
    if (error?.code === 'ENOENT') {
      return createEmptyDocumentationBaseline()
    }
    if (error instanceof ContractValidationError) {
      throw error
    }
    throw new ContractValidationError('Invalid OpenAPI documentation baseline')
  }
}

export async function readDocumentationBaseline(
  repositoryRoot = defaultRepositoryRoot,
  fileSystem,
) {
  const baselinePath = path.join(repositoryRoot, 'scripts', 'openapi-doc-baseline.json')
  return readBaselineFile(fileSystem, baselinePath)
}

/**
 * 从已跟踪的 `server/openapi/openapi.json` 生成基线文件。
 * 该命令只收缩常量文档质量缺口，不修改快照本身。
 */
export async function writeDocumentationBaseline({
  repositoryRoot = defaultRepositoryRoot,
  fileSystem,
} = {}) {
  const snapshotPath = path.join(repositoryRoot, 'server', 'openapi', 'openapi.json')
  const baselinePath = path.join(repositoryRoot, 'scripts', 'openapi-doc-baseline.json')
  const snapshotContents = await resolveReadFile(fileSystem)(snapshotPath)
  const document = parseOpenApiSnapshot(snapshotContents, 'OpenAPI snapshot')
  const gaps = collectDocumentationGaps(document)
  const baseline = {
    version: BASELINE_VERSION,
    operations: gaps.operations,
    fields: gaps.fields,
    examples: gaps.examples,
  }
  await resolveWriteFile(fileSystem)(baselinePath, serializeDocumentationBaseline(baseline), 'utf8')
  return baseline
}

function parseArguments(argv) {
  if (argv.length === 0 || (argv.length === 1 && argv[0] === '--report')) {
    return { mode: 'report' }
  }
  if (argv.length === 1 && argv[0] === '--write-baseline') {
    return { mode: 'write-baseline' }
  }
  throw new ContractValidationError('Usage: openapi-doc-quality [--report | --write-baseline]')
}

export async function runDocumentationQualityCli(argv = process.argv.slice(2)) {
  const { mode } = parseArguments(argv)
  if (mode === 'write-baseline') {
    const baseline = await writeDocumentationBaseline()
    console.log(
      `OpenAPI documentation baseline written: operations=${baseline.operations.length} fields=${baseline.fields.length} examples=${baseline.examples.length}`,
    )
    return
  }
  const repositoryRoot = defaultRepositoryRoot
  const snapshotPath = path.join(repositoryRoot, 'server', 'openapi', 'openapi.json')
  const document = parseOpenApiSnapshot(await readFile(snapshotPath), 'OpenAPI snapshot')
  const gaps = collectDocumentationGaps(document)
  console.log(
    `OpenAPI documentation gaps: operations=${gaps.operations.length} fields=${gaps.fields.length} examples=${gaps.examples.length} responses=${gaps.responses.length} global=${gaps.global.length}`,
  )
}

if (isDirectEntry(import.meta.url)) {
  runDocumentationQualityCli().catch((error) => {
    console.error('OpenAPI documentation quality check failed')
    process.exitCode = 1
  })
}
