/**
 * 从 iOS 固定契约派生 Networking 生成器使用的域子集。
 *
 * Swift OpenAPI Generator 的 SPM 构建插件只接受 target 目录内的 OpenAPI 文件，
 * 且会先解析整份文档；当前完整契约包含少量 OpenAPI 3.1 风格的 `type: null`，
 * 会被 OpenAPIKit 拒绝。这里只派生 iOS 当前需要的域（mobile-auth 鉴权 + profile
 * 个人资料与头像 + community 社群），既保持生成输入始终来自固定快照，也避免一次性
 * 生成全部业务接口造成编译负担。
 */
export const NETWORKING_CONTRACT_TAGS = ['mobile-auth', 'profile', 'community']

function isRecord(value) {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function collectReferences(value, references) {
  if (!isRecord(value) && !Array.isArray(value)) {
    return
  }
  if (Array.isArray(value)) {
    for (const item of value) {
      collectReferences(item, references)
    }
    return
  }
  if (typeof value.$ref === 'string') {
    references.push(value.$ref)
  }
  for (const item of Object.values(value)) {
    collectReferences(item, references)
  }
}

function decodePointerSegment(segment) {
  return segment.replaceAll('~1', '/').replaceAll('~0', '~')
}

function readReference(document, reference) {
  if (typeof reference !== 'string' || !reference.startsWith('#/')) {
    throw new Error(`Unsupported OpenAPI reference: ${String(reference)}`)
  }
  const segments = reference.slice(2).split('/').map(decodePointerSegment)
  if (segments.length !== 3 || segments[0] !== 'components') {
    throw new Error(`Unsupported OpenAPI component reference: ${reference}`)
  }
  const [, kind, name] = segments
  const source = document.components?.[kind]
  if (!isRecord(source) || !(name in source)) {
    throw new Error(`Unresolved OpenAPI component reference: ${reference}`)
  }
  return { kind, name, value: source[name] }
}

/**
 * 返回只包含指定 tag 操作及其传递依赖组件的 OpenAPI 文档。
 *
 * 输出对象键顺序固定，便于 check-contract 做字节级一致性校验。
 */
export function deriveNetworkingContract(document) {
  if (!isRecord(document) || !isRecord(document.paths)) {
    throw new Error('OpenAPI document paths are missing')
  }

  const paths = {}
  for (const [pathKey, pathItem] of Object.entries(document.paths)) {
    if (!isRecord(pathItem)) {
      continue
    }
    const selected = {}
    for (const [method, operation] of Object.entries(pathItem)) {
      if (
        isRecord(operation)
        && Array.isArray(operation.tags)
        && operation.tags.some(tag => NETWORKING_CONTRACT_TAGS.includes(tag))
      ) {
        selected[method] = operation
      }
      else if (method === 'parameters' || method === 'summary' || method === 'description' || method === 'servers') {
        selected[method] = operation
      }
    }
    if (Object.keys(selected).some(key => !['parameters', 'summary', 'description', 'servers'].includes(key))) {
      paths[pathKey] = selected
    }
  }
  if (Object.keys(paths).length === 0) {
    throw new Error(`No operations tagged ${NETWORKING_CONTRACT_TAGS.join('/')} found`)
  }

  const components = {}
  if (isRecord(document.components?.securitySchemes)) {
    components.securitySchemes = document.components.securitySchemes
  }

  const pending = []
  const visited = new Set()
  collectReferences(paths, pending)
  while (pending.length > 0) {
    const reference = pending.pop()
    if (visited.has(reference)) {
      continue
    }
    visited.add(reference)
    const { kind, name, value } = readReference(document, reference)
    components[kind] ??= {}
    if (name in components[kind]) {
      continue
    }
    components[kind][name] = value
    collectReferences(value, pending)
  }

  const derived = {
    openapi: document.openapi,
    info: document.info,
    ...(document.servers === undefined ? {} : { servers: document.servers }),
    paths,
    components,
  }
  return derived
}

export function serializeNetworkingContract(document) {
  return `${JSON.stringify(deriveNetworkingContract(document), null, 2)}\n`
}
