#!/usr/bin/env node
/**
 * 校验当前 Server OpenAPI 快照相对 iOS 固定契约是否保持向后兼容。
 *
 * iOS 只消费已发布契约的固定快照；服务端新增字段、端点或枚举值可以继续前进，
 * 但删除操作/字段、收紧必填、改变类型或可空性都会让已发布客户端无法解码或调用。
 * 本脚本只比较契约可见结构，不修改任何文件；发现问题时列出具体路径并退出 1。
 */
import { readFile } from 'node:fs/promises'
import path from 'node:path'
import process from 'node:process'
import { fileURLToPath } from 'node:url'

const scriptsDirectory = path.dirname(fileURLToPath(import.meta.url))
const repositoryRoot = path.resolve(scriptsDirectory, '..', '..')
const baselinePath = path.join(repositoryRoot, 'ios', 'Contract', 'openapi.json')
const currentPath = path.join(repositoryRoot, 'server', 'openapi', 'openapi.json')
const httpMethods = ['get', 'put', 'post', 'delete', 'options', 'head', 'patch', 'trace']
const stableVersionPattern = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/u

function isRecord(value) {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function parseStableVersion(value) {
  if (typeof value !== 'string' || !stableVersionPattern.test(value)) {
    return null
  }
  return value.split('.').map(part => Number(part))
}

function compareVersions(left, right) {
  for (let index = 0; index < 3; index += 1) {
    if (left[index] !== right[index]) {
      return left[index] - right[index]
    }
  }
  return 0
}

function resolvePointer(document, reference) {
  if (typeof reference !== 'string' || !reference.startsWith('#/')) {
    throw new Error('unsupported reference')
  }
  const segments = reference
    .slice(2)
    .split('/')
    .map(segment => segment.replaceAll('~1', '/').replaceAll('~0', '~'))
  let current = document
  for (const segment of segments) {
    if (!isRecord(current) || !(segment in current)) {
      throw new Error(`unresolved reference: ${reference}`)
    }
    current = current[segment]
  }
  return current
}

function dereference(document, value, seen = new Set()) {
  if (!isRecord(value) || typeof value.$ref !== 'string') {
    return value
  }
  if (seen.has(value.$ref)) {
    return value
  }
  const nextSeen = new Set(seen)
  nextSeen.add(value.$ref)
  return dereference(document, resolvePointer(document, value.$ref), nextSeen)
}

function mergeSchema(target, part) {
  if (part.nullable === true) {
    target.nullable = true
  }
  if (part.type !== undefined && target.type === undefined) {
    target.type = part.type
  }
  if (part.format !== undefined && target.format === undefined) {
    target.format = part.format
  }
  if (Array.isArray(part.enum)) {
    target.enum = Array.isArray(target.enum)
      ? target.enum.filter(value => part.enum.includes(value))
      : [...part.enum]
  }
  if (isRecord(part.properties)) {
    target.properties = {
      ...part.properties,
      ...(isRecord(target.properties) ? target.properties : {}),
    }
  }
  if (Array.isArray(part.required)) {
    target.required = [...new Set([
      ...(Array.isArray(target.required) ? target.required : []),
      ...part.required,
    ])]
  }
  if (part.items !== undefined && target.items === undefined) {
    target.items = part.items
  }
  if (Array.isArray(part.oneOf) && !Array.isArray(target.oneOf)) {
    target.oneOf = part.oneOf
  }
  if (Array.isArray(part.anyOf) && !Array.isArray(target.anyOf)) {
    target.anyOf = part.anyOf
  }
  if (part.additionalProperties !== undefined && target.additionalProperties === undefined) {
    target.additionalProperties = part.additionalProperties
  }
}

/**
 * 展开 `$ref` 与 `allOf`，得到便于逐字段比较的有效 schema。
 *
 * 循环引用保留原 `$ref` 文本，避免无限递归；正常契约字段仍会逐层展开。
 */
function flattenSchema(document, schema, seen = new Set()) {
  if (!isRecord(schema)) {
    return {}
  }
  if (typeof schema.$ref === 'string') {
    if (seen.has(schema.$ref)) {
      return { $ref: schema.$ref }
    }
    const nextSeen = new Set(seen)
    nextSeen.add(schema.$ref)
    return flattenSchema(document, resolvePointer(document, schema.$ref), nextSeen)
  }
  const { allOf, ...rest } = schema
  const result = { ...rest }
  if (Array.isArray(allOf)) {
    for (const part of allOf) {
      mergeSchema(result, flattenSchema(document, part, seen))
    }
  }
  return result
}

function inferType(schema) {
  if (schema.type !== undefined) {
    return schema.type
  }
  if (isRecord(schema.properties) || schema.additionalProperties !== undefined) {
    return 'object'
  }
  if (schema.items !== undefined) {
    return 'array'
  }
  return undefined
}

function collectSchemaIssues(
  baselineDocument,
  currentDocument,
  baselineSchema,
  currentSchema,
  location,
  depth = 0,
  activeRefs = new Set(),
) {
  const issues = []
  if (depth > 64) {
    issues.push(`${location}: schema nesting is too deep to verify`)
    return issues
  }

  const baselineRef = isRecord(baselineSchema) ? baselineSchema.$ref : undefined
  const currentRef = isRecord(currentSchema) ? currentSchema.$ref : undefined
  let nextActiveRefs = activeRefs
  if (typeof baselineRef === 'string' && baselineRef === currentRef) {
    if (activeRefs.has(baselineRef)) {
      return issues
    }
    nextActiveRefs = new Set(activeRefs)
    nextActiveRefs.add(baselineRef)
  }

  let baseline
  let current
  try {
    baseline = flattenSchema(baselineDocument, baselineSchema)
    current = flattenSchema(currentDocument, currentSchema)
  }
  catch {
    issues.push(`${location}: unresolved schema reference`)
    return issues
  }

  if (typeof baseline.$ref === 'string' || typeof current.$ref === 'string') {
    if (baseline.$ref !== current.$ref) {
      issues.push(`${location}: reference changed`)
    }
    return issues
  }

  const baselineUnion = baseline.oneOf ?? baseline.anyOf
  const currentUnion = current.oneOf ?? current.anyOf
  if (Array.isArray(baselineUnion) || Array.isArray(currentUnion)) {
    const baselineBranches = Array.isArray(baselineUnion) ? baselineUnion : [baseline]
    const currentBranches = Array.isArray(currentUnion) ? currentUnion : [current]
    for (let index = 0; index < baselineBranches.length; index += 1) {
      const branchIssues = currentBranches.map(branch => (
        collectSchemaIssues(
          baselineDocument,
          currentDocument,
          baselineBranches[index],
          branch,
          location,
          depth + 1,
          nextActiveRefs,
        )
      ))
      if (!branchIssues.some(list => list.length === 0)) {
        issues.push(`${location}: union branch ${index} removed or incompatible`)
      }
    }
    return issues
  }

  const baselineType = inferType(baseline)
  const currentType = inferType(current)
  if (baselineType !== currentType) {
    issues.push(`${location}: type changed from ${String(baselineType)} to ${String(currentType)}`)
  }

  if (baseline.format !== undefined && baseline.format !== current.format) {
    issues.push(`${location}: format changed from ${baseline.format} to ${String(current.format)}`)
  }

  if (Boolean(baseline.nullable) !== Boolean(current.nullable)) {
    issues.push(
      `${location}: nullable changed from ${Boolean(baseline.nullable)} to ${Boolean(current.nullable)}`,
    )
  }

  if (Array.isArray(baseline.enum)) {
    if (!Array.isArray(current.enum)) {
      issues.push(`${location}: enum removed`)
    }
    else {
      for (const value of baseline.enum) {
        if (!current.enum.includes(value)) {
          issues.push(`${location}: enum value removed: ${String(value)}`)
        }
      }
    }
  }

  if (isRecord(baseline.properties) || isRecord(current.properties)) {
    const baselineProperties = isRecord(baseline.properties) ? baseline.properties : {}
    const currentProperties = isRecord(current.properties) ? current.properties : {}
    const baselineRequired = new Set(Array.isArray(baseline.required) ? baseline.required : [])
    const currentRequired = new Set(Array.isArray(current.required) ? current.required : [])

    for (const name of Object.keys(baselineProperties)) {
      if (!(name in currentProperties)) {
        issues.push(`${location}.${name}: property removed`)
        continue
      }
      if (baselineRequired.has(name) && !currentRequired.has(name)) {
        issues.push(`${location}.${name}: required property became optional`)
      }
      issues.push(
        ...collectSchemaIssues(
          baselineDocument,
          currentDocument,
          baselineProperties[name],
          currentProperties[name],
          `${location}.${name}`,
          depth + 1,
          nextActiveRefs,
        ),
      )
    }

    for (const name of Object.keys(currentProperties)) {
      if (!(name in baselineProperties)) {
        if (currentRequired.has(name)) {
          issues.push(`${location}.${name}: new required property`)
        }
        continue
      }
      if (!baselineRequired.has(name) && currentRequired.has(name)) {
        issues.push(`${location}.${name}: optional property became required`)
      }
    }

    if (baseline.additionalProperties === false && current.additionalProperties !== false) {
      issues.push(`${location}: additionalProperties relaxed`)
    }
  }

  if (baseline.items !== undefined || current.items !== undefined) {
    if (baseline.items === undefined || current.items === undefined) {
      issues.push(`${location}: array items changed`)
    }
    else {
      issues.push(
        ...collectSchemaIssues(
          baselineDocument,
          currentDocument,
          baseline.items,
          current.items,
          `${location}[]`,
          depth + 1,
          nextActiveRefs,
        ),
      )
    }
  }

  return issues
}

function parameterKey(parameter) {
  return `${String(parameter.in)}:${String(parameter.name)}`
}

function compareParameters(baselineDocument, currentDocument, baselineOperation, currentOperation, location, issues) {
  const baselineParameters = (Array.isArray(baselineOperation.parameters) ? baselineOperation.parameters : [])
    .map(parameter => dereference(baselineDocument, parameter))
  const currentParameters = (Array.isArray(currentOperation.parameters) ? currentOperation.parameters : [])
    .map(parameter => dereference(currentDocument, parameter))
  const currentByKey = new Map(currentParameters.map(parameter => [parameterKey(parameter), parameter]))
  const baselineKeys = new Set()

  for (const baselineParameter of baselineParameters) {
    const key = parameterKey(baselineParameter)
    baselineKeys.add(key)
    const currentParameter = currentByKey.get(key)
    if (currentParameter === undefined) {
      issues.push(`${location}: parameter removed: ${key}`)
      continue
    }
    if (Boolean(baselineParameter.required) !== Boolean(currentParameter.required)) {
      issues.push(`${location}: parameter required changed: ${key}`)
    }
    if (baselineParameter.schema !== undefined || currentParameter.schema !== undefined) {
      issues.push(
        ...collectSchemaIssues(
          baselineDocument,
          currentDocument,
          baselineParameter.schema ?? {},
          currentParameter.schema ?? {},
          `${location} parameter ${key}`,
        ),
      )
    }
  }

  for (const currentParameter of currentParameters) {
    const key = parameterKey(currentParameter)
    if (!baselineKeys.has(key) && currentParameter.required === true) {
      issues.push(`${location}: new required parameter: ${key}`)
    }
  }
}

function compareContent(baselineDocument, currentDocument, baselineContent, currentContent, location, issues) {
  if (!isRecord(baselineContent)) {
    return
  }
  const current = isRecord(currentContent) ? currentContent : {}
  for (const mediaType of Object.keys(baselineContent)) {
    if (!(mediaType in current)) {
      issues.push(`${location}: media type removed: ${mediaType}`)
      continue
    }
    const baselineSchema = baselineContent[mediaType]?.schema
    const currentSchema = current[mediaType]?.schema
    if (baselineSchema === undefined && currentSchema === undefined) {
      continue
    }
    issues.push(
      ...collectSchemaIssues(
        baselineDocument,
        currentDocument,
        baselineSchema ?? {},
        currentSchema ?? {},
        `${location} ${mediaType}`,
      ),
    )
  }
}

/**
 * 比较 iOS 固定契约与当前 Server 契约，返回所有破坏性变更描述。
 *
 * 不抛异常；无法解析的引用会被收敛为兼容性问题，供 CLI 与测试直接消费。
 */
export function checkOpenApiCompatibility(baselineDocument, currentDocument) {
  const issues = []
  if (!isRecord(baselineDocument) || !isRecord(currentDocument)) {
    return ['OpenAPI document must be an object']
  }

  const baselineVersion = parseStableVersion(baselineDocument.info?.version)
  const currentVersion = parseStableVersion(currentDocument.info?.version)
  if (baselineVersion === null || currentVersion === null) {
    issues.push('contract version must be a stable SemVer')
  }
  else {
    if (baselineVersion[0] !== currentVersion[0]) {
      issues.push(
        `major version changed from ${baselineVersion[0]} to ${currentVersion[0]}`,
      )
    }
    if (compareVersions(currentVersion, baselineVersion) < 0) {
      issues.push(
        `server contract version ${currentDocument.info.version} is older than iOS contract ${baselineDocument.info.version}`,
      )
    }
  }

  const baselinePaths = isRecord(baselineDocument.paths) ? baselineDocument.paths : {}
  const currentPaths = isRecord(currentDocument.paths) ? currentDocument.paths : {}

  for (const [pathKey, baselinePathItemRaw] of Object.entries(baselinePaths)) {
    let baselinePathItem
    let currentPathItem
    try {
      baselinePathItem = dereference(baselineDocument, baselinePathItemRaw)
      currentPathItem = pathKey in currentPaths
        ? dereference(currentDocument, currentPaths[pathKey])
        : undefined
    }
    catch {
      issues.push(`${pathKey}: unresolved path reference`)
      continue
    }
    if (!isRecord(currentPathItem)) {
      issues.push(`${pathKey}: path removed`)
      continue
    }

    for (const method of httpMethods) {
      const baselineOperation = baselinePathItem[method]
      if (!isRecord(baselineOperation)) {
        continue
      }
      const location = `${method.toUpperCase()} ${pathKey}`
      const currentOperation = currentPathItem[method]
      if (!isRecord(currentOperation)) {
        issues.push(`${location}: operation removed`)
        continue
      }
      if (baselineOperation.operationId !== currentOperation.operationId) {
        issues.push(`${location}: operationId changed`)
      }

      compareParameters(
        baselineDocument,
        currentDocument,
        baselinePathItem,
        currentPathItem,
        location,
        issues,
      )
      compareParameters(
        baselineDocument,
        currentDocument,
        baselineOperation,
        currentOperation,
        location,
        issues,
      )

      const baselineRequestBody = baselineOperation.requestBody === undefined
        ? undefined
        : dereference(baselineDocument, baselineOperation.requestBody)
      const currentRequestBody = currentOperation.requestBody === undefined
        ? undefined
        : dereference(currentDocument, currentOperation.requestBody)

      if (isRecord(baselineRequestBody)) {
        if (!isRecord(currentRequestBody)) {
          issues.push(`${location}: request body removed`)
        }
        else {
          if (!baselineRequestBody.required && currentRequestBody.required) {
            issues.push(`${location}: request body became required`)
          }
          compareContent(
            baselineDocument,
            currentDocument,
            baselineRequestBody.content,
            currentRequestBody.content,
            `${location} requestBody`,
            issues,
          )
        }
      }
      else if (isRecord(currentRequestBody) && currentRequestBody.required) {
        issues.push(`${location}: new required request body`)
      }

      const baselineResponses = isRecord(baselineOperation.responses)
        ? baselineOperation.responses
        : {}
      const currentResponses = isRecord(currentOperation.responses)
        ? currentOperation.responses
        : {}
      for (const [status, baselineResponseRaw] of Object.entries(baselineResponses)) {
        if (!(status in currentResponses)) {
          issues.push(`${location}: response status removed: ${status}`)
          continue
        }
        if (typeof baselineResponseRaw?.$ref === 'string') {
          try {
            const baselineResponse = dereference(baselineDocument, baselineResponseRaw)
            const currentResponse = dereference(currentDocument, currentResponses[status])
            compareContent(
              baselineDocument,
              currentDocument,
              baselineResponse.content,
              currentResponse.content,
              `${location} response ${status}`,
              issues,
            )
          }
          catch {
            issues.push(`${location} response ${status}: unresolved response reference`)
          }
          continue
        }
        compareContent(
          baselineDocument,
          currentDocument,
          baselineResponseRaw.content,
          currentResponses[status]?.content,
          `${location} response ${status}`,
          issues,
        )
      }
    }
  }

  return issues
}

async function readJsonFile(filePath, label) {
  let text
  try {
    text = await readFile(filePath, 'utf8')
  }
  catch {
    throw new Error(`${label} 不存在或无法读取：${path.relative(repositoryRoot, filePath)}`)
  }
  try {
    return JSON.parse(text)
  }
  catch {
    throw new Error(`${label} 不是合法 JSON`)
  }
}

async function main() {
  const baselineDocument = await readJsonFile(baselinePath, 'iOS 固定契约')
  const currentDocument = await readJsonFile(currentPath, '当前 Server 契约')
  const issues = checkOpenApiCompatibility(baselineDocument, currentDocument)
  if (issues.length > 0) {
    console.error(`iOS 契约兼容性检查失败（${issues.length} 项）：`)
    for (const issue of issues) {
      console.error(`- ${issue}`)
    }
    process.exit(1)
  }
  console.log(
    `iOS 契约兼容性检查通过：${String(baselineDocument.info?.version)} -> ${String(currentDocument.info?.version)}`,
  )
}

const invokedPath = process.argv[1] === undefined ? undefined : path.resolve(process.argv[1])
const modulePath = fileURLToPath(import.meta.url)
if (invokedPath === modulePath) {
  main().catch((error) => {
    console.error(error instanceof Error ? error.message : 'iOS 契约兼容性检查失败')
    process.exit(1)
  })
}
