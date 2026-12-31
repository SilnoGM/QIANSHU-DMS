/**
 * 从 iOS 固定契约派生 Networking 生成器使用的操作子集。
 *
 * Swift OpenAPI Generator 的 SPM 构建插件只接受 target 目录内的 OpenAPI 文件，
 * 且会先解析整份文档；这里只派生 iOS 当前需要的域（mobile-auth 鉴权 + profile
 * 个人资料与头像 + community 社群，以及首页四区块的 7 个操作），既保持生成输入
 * 始终来自固定快照，也避免一次性生成全部业务接口造成编译负担。
 *
 * 首页不能按 `sales-orders` tag 整体引入：该 tag 含 44 个销售单操作（付款、终止、
 * 文档、对账等），会显著放大生成代码并暴露客户端不需要的写接口。因此额外支持
 * operationId 白名单，只引入首页实际消费的接口。
 */
export const NETWORKING_CONTRACT_TAGS = ['mobile-auth', 'profile', 'community']

/**
 * 首页四区块与产品库所需的精确操作；按 operationId 引入，避免带入整个
 * sales-orders / products tag 的写接口。产品库只读：列表、详情、分类树、媒体内容、
 * 个人别名读写与供应商字典目录。
 */
export const NETWORKING_CONTRACT_OPERATIONS = [
  'announcements_active',
  'sales_performance_targets_current',
  'sales_performance_targets_self_update',
  'sales_performance_targets_notice',
  'sales_performance_targets_notice_acknowledge',
  'sales_performance_leaderboard',
  'sales_orders_calendar',
  'products_list',
  'products_get_by_id',
  'products_taxonomy_tree',
  'products_get_media_content',
  'product_aliases_list_mine',
  'product_aliases_upsert_mine',
  'product_aliases_clear_mine',
  'dictionary_catalog_get_by_code',
  'machine_viewings_list',
  'machine_viewings_status_counts',
  'machine_viewings_create',
  'machine_viewings_update',
  'machine_viewings_transition_status',
  'machine_viewings_manual_notification_text',
  'machine_viewings_mark_manually_notified',
  'machine_viewings_upload_photo',
  'machine_viewings_photo_content',
  'currency_catalog_list',
  'region_selection_options_list',
  'region_selection_search',
  'sales_orders_list',
  'sales_orders_status_counts',
  'sales_orders_issuer_options',
  'sales_orders_get_by_id',
  'sales_orders_create',
  'sales_orders_product_options',
  'sales_orders_get_product_option_main_image',
  'sales_orders_get_edit_context',
  'sales_orders_update_info',
  'sales_orders_get_product_edit_context',
  'sales_orders_get_product_edit_options',
  'sales_orders_get_product_edit_option_main_image',
  'sales_orders_update_products',
  'sales_orders_list_receipt_requests',
  'sales_orders_get_product_preview_main_image',
  'sales_orders_get_document_content',
  'sales_orders_get_receipt_voucher',
  'sales_orders_upload_temporary_document',
  'sales_orders_submit_delivery_receipt',
  'sales_orders_submit_receipt_request',
  'sales_orders_cancel_receipt_request',
  'sales_orders_update_order_status',
  'sales_order_termination_context',
  'sales_order_terminate',
  'sales_order_termination_reversal_context',
  'sales_order_termination_reverse',
  'sales_orders_get_closeout',
  'sales_orders_get_fund_changes',
  'sales_orders_void_payment',
  'sales_orders_factory_shipment_context',
  'sales_orders_factory_shipment',
  'sales_orders_warehouse_receipt_context',
  'sales_orders_warehouse_receipt',
  'sales_orders_pending_purchase_products',
  'purchase_orders_list',
  'purchase_orders_status_counts',
  'purchase_orders_get_by_id',
  'purchase_orders_get_product_preview_main_image',
  'purchase_orders_get_document_content',
  'purchase_orders_factory_shipment',
  'purchase_orders_warehouse_receipt',
  'purchase_orders_update_order_status',
  'purchase_orders_review_context',
  'purchase_orders_review',
  'purchase_orders_reject',
  'purchase_orders_prepare_review_shipping_marks',
  'purchase_orders_generate_image_draft',
  'purchase_orders_get_image_draft',
  'purchase_orders_get_image_draft_content',
  'purchase_orders_auto_review_setting_read',
  'purchase_orders_auto_review_setting_update',
  'purchase_orders_revise_amount',
  'purchase_payables_order_detail',
  'purchase_shipments_list',
  'purchase_shipments_status_counts',
  'purchase_shipments_detail',
  'packaging_costs_shipment_context',
  'packaging_costs_list',
  'packaging_costs_get_image',
  'packaging_costs_create',
  'packaging_costs_upload_image',
  'packaging_costs_update_amount',
  'packaging_payment_profiles_get',
  'payment_recipient_images_get_content',
  'operations_ocean_containers_list',
  'operations_ocean_containers_all_list',
  'operations_ocean_container_items_list',
  'operations_ocean_container_all_items_list',
  'operations_ocean_container_items_get',
  'operations_ocean_container_all_items_get',
  'operations_ocean_container_items_change',
  'operations_ocean_container_items_undo_change',
  'shipment_storage_list',
  'shipment_storage_status_counts',
  'shipment_storage_detail',
  'shipment_storage_get_product_main_image',
  'shipment_storage_claim_request_create',
  'shipment_storage_claim_request_withdraw',
  'invoice_requests_list',
  'invoice_requests_status_counts',
  'invoice_requests_get',
  'invoice_requests_get_document',
  'invoice_requests_create',
  'invoice_requests_resubmit',
  'invoice_requests_link_sales_order',
  'exchange_rates_list',
  'fund_accounts_get_self',
  'fund_transactions_list_self',
  'fund_withdrawals_list_self',
  'fund_withdrawals_get_self',
  'fund_withdrawals_get_payment_proof_self',
  'fund_withdrawals_create',
  'sea_express_dispatch',
  'purchase_order_correction_context',
  'purchase_order_correction_apply',
  'purchase_orders_shipping_mark_resolution',
  'purchase_orders_product_options',
  'purchase_orders_source_sales_order_lines',
  'purchase_orders_create',
  'payment_recipient_images_upload',
  'proxy_nodes_list_mine',
  'proxy_node_renewals_list_self',
  'proxy_node_renewals_get_self',
  'proxy_node_renewals_get_qr_self',
  'proxy_node_renewals_get_payment_proof_self',
  'proxy_node_renewals_list_eligible_nodes',
  'proxy_node_renewals_create',
  'proxy_node_renewals_withdraw',
  'ad_accounts_list_mine',
  'advertising_recharges_list_self',
  'advertising_recharges_get_self',
  'advertising_recharges_get_qr_self',
  'advertising_recharges_get_payment_proof_self',
  'advertising_recharges_create',
  'advertising_recharges_upload_qr',
  'advertising_recharges_withdraw',
]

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
 * 返回只包含指定 tag 或 operationId 白名单及其传递依赖组件的 OpenAPI 文档。
 *
 * 输出对象键顺序固定，便于 check-contract 做字节级一致性校验。
 */
export function deriveNetworkingContract(document) {
  if (!isRecord(document) || !isRecord(document.paths)) {
    throw new Error('OpenAPI document paths are missing')
  }

  const paths = {}
  const selectedOperationIds = new Set()
  for (const [pathKey, pathItem] of Object.entries(document.paths)) {
    if (!isRecord(pathItem)) {
      continue
    }
    const selected = {}
    for (const [method, operation] of Object.entries(pathItem)) {
      if (
        isRecord(operation)
        && (
          (Array.isArray(operation.tags)
            && operation.tags.some(tag => NETWORKING_CONTRACT_TAGS.includes(tag)))
          || (typeof operation.operationId === 'string'
            && NETWORKING_CONTRACT_OPERATIONS.includes(operation.operationId))
        )
      ) {
        selected[method] = operation
        if (typeof operation.operationId === 'string') {
          selectedOperationIds.add(operation.operationId)
        }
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
    throw new Error(
      `No operations tagged ${NETWORKING_CONTRACT_TAGS.join('/')} or matching ${NETWORKING_CONTRACT_OPERATIONS.join('/')} found`,
    )
  }

  // 契约更新后若首页接口被改名或删除，派生会静默少生成对应客户端；这里显式失败，
  // 让契约固定流程在 CI 阶段就暴露问题，而不是等到 Swift 编译报错。
  const missingOperations = NETWORKING_CONTRACT_OPERATIONS
    .filter(operationId => !selectedOperationIds.has(operationId))
  if (missingOperations.length > 0) {
    throw new Error(`Configured operations not found in OpenAPI document: ${missingOperations.join(', ')}`)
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

  // 固定契约里部分 UUID 字段被错误声明为 `type: object, format: uuid`，但服务端实际
  // 返回字符串；生成客户端会因此把响应解码成对象容器，遇到非空值时报传输错误。
  // 这里只修正 iOS 派生子集里的类型笔误，不修改固定快照与服务端契约。
  normalizeUuidObjectSchemas(components)

  const derived = {
    openapi: document.openapi,
    info: document.info,
    ...(document.servers === undefined ? {} : { servers: document.servers }),
    paths,
    components,
  }
  return derived
}

function normalizeUuidObjectSchemas(value) {
  if (Array.isArray(value)) {
    for (const item of value) {
      normalizeUuidObjectSchemas(item)
    }
    return
  }
  if (!isRecord(value)) {
    return
  }
  if (value.type === 'object' && value.format === 'uuid') {
    value.type = 'string'
  }
  for (const child of Object.values(value)) {
    normalizeUuidObjectSchemas(child)
  }
}

export function serializeNetworkingContract(document) {
  return `${JSON.stringify(deriveNetworkingContract(document), null, 2)}\n`
}
