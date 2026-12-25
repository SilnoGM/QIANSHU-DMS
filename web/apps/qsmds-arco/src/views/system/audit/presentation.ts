import type { AuditEventDto } from '@/api/generated/types.gen'

export interface AuditMetadataEntry {
  key: string
  value: string
}

export interface AuditOutcomeTagPresentation {
  class?: string
  variant: 'destructive' | 'outline'
}

const SUCCESS_TAG_CLASS = [
  'border-green-600/30 bg-green-600/10 text-green-700',
  'dark:border-green-400/30 dark:bg-green-400/10 dark:text-green-400',
].join(' ')

const EVENT_LABELS: Readonly<Record<AuditEventDto['eventType'], string>> = {
  AUTH_LOGIN_SUCCEEDED: '登录成功',
  AUTH_LOGIN_FAILED: '登录失败',
  AUTH_LOGOUT: '退出登录',
  AUTH_LOGOUT_ALL: '退出全部登录',
  MP_IDENTITY_BOUND: '微信绑定已创建',
  MP_IDENTITY_UNBOUND: '微信绑定已解除',
  USER_CREATED: '用户已创建',
  USER_UPDATED: '用户已更新',
  USER_ENABLED: '用户已启用',
  USER_DISABLED: '用户已禁用',
  USER_PASSWORD_CHANGED: '用户密码已修改',
  USER_PASSWORD_RESET: '用户密码已重置',
  USER_ROLES_CHANGED: '用户角色已变更',
  ROLE_CREATED: '角色已创建',
  ROLE_UPDATED: '角色已更新',
  ROLE_PERMISSIONS_CHANGED: '角色权限已变更',
  REGION_CREATED: '地区已创建',
  REGION_UPDATED: '地区已更新',
  REGION_ENABLED: '地区已启用',
  REGION_DISABLED: '地区已停用',
  CURRENCY_CREATED: '货币已创建',
  CURRENCY_UPDATED: '货币已更新',
  CURRENCY_ENABLED: '货币已启用',
  CURRENCY_DISABLED: '货币已停用',
  EXCHANGE_RATE_CREATED: '汇率已创建',
  EXCHANGE_RATE_UPDATED: '汇率已更新',
  NUMBERING_RULE_CREATED: '编号规则已创建',
  NUMBERING_RULE_UPDATED: '编号规则已更新',
  NUMBERING_RULE_VERSION_PUBLISHED: '编号规则版本已发布',
  NUMBERING_RULE_ENABLED: '编号规则已启用',
  NUMBERING_RULE_DISABLED: '编号规则已停用',
  SHIPPING_MARK_BINDING_CREATED: '供应商唛头规则已绑定',
  SHIPPING_MARK_BINDING_UPDATED: '供应商唛头规则已改绑',
  SUPPLIER_PAYMENT_PROFILE_SAVED: '供应商收款资料已保存',
  PACKAGING_PAYMENT_PROFILE_SAVED: '包装厂商收款资料已保存',
  DICTIONARY_TYPE_CREATED: '字典类型已创建',
  DICTIONARY_TYPE_UPDATED: '字典类型已更新',
  DICTIONARY_TYPE_ENABLED: '字典类型已启用',
  DICTIONARY_TYPE_DISABLED: '字典类型已停用',
  DICTIONARY_ITEM_CREATED: '字典项已创建',
  DICTIONARY_ITEM_UPDATED: '字典项已更新',
  DICTIONARY_ITEM_ENABLED: '字典项已启用',
  DICTIONARY_ITEM_DISABLED: '字典项已停用',
  SYSTEM_BOOTSTRAP: '系统管理员已初始化',
  SYSTEM_ADMIN_RECOVERED: '系统管理员已恢复',
  AUTH_RETENTION_PURGED: '认证保留数据已清理',
  PRODUCT_CREATED: '产品已创建',
  PRODUCT_UPDATED: '产品已更新',
  PRODUCT_ALIAS_UPDATED: '产品别名已更新',
  PRODUCT_ALIAS_CLEARED: '产品别名已清除',
  PRODUCT_DEFAULT_ALIAS_UPDATED: '产品默认别名已更新',
  PRODUCT_DEFAULT_ALIAS_CLEARED: '产品默认别名已清除',
  PRODUCT_CATEGORY_CREATED: '产品分类已创建',
  PRODUCT_CATEGORY_RENAMED: '产品分类已重命名',
  PRODUCT_CATEGORY_DELETED: '产品分类已删除',
  PRODUCT_HEAD_CREATED: '产品头已创建',
  PRODUCT_HEAD_RENAMED: '产品头已重命名',
  PRODUCT_HEAD_DELETED: '产品头已删除',
  PRODUCT_CATEGORY_REORDERED: '产品分类排序已调整',
  PRODUCT_HEAD_REORDERED: '产品头排序已调整',
  PRODUCT_REORDERED: '产品排序已调整',
  FUND_ACCOUNT_CREATED: '资金账户已创建',
  FUND_ACCOUNT_SHARE_RATE_UPDATED: '资金账户分成比例已更新',
  FUND_POSTING_TYPE_CREATED: '资金业务类型已创建',
  FUND_POSTING_TYPE_UPDATED: '资金业务类型已更新',
  FUND_POSTING_TYPE_ENABLED: '资金业务类型已启用',
  FUND_POSTING_TYPE_DISABLED: '资金业务类型已停用',
  FUND_POSTING_RULE_PUBLISHED: '资金动账规则已发布',
  FUND_BUSINESS_SOURCE_CREATED: '资金业务来源已创建',
  FUND_BUSINESS_SOURCE_UPDATED: '资金业务来源已更新',
  FUND_BUSINESS_SOURCE_ENABLED: '资金业务来源已启用',
  FUND_BUSINESS_SOURCE_DISABLED: '资金业务来源已停用',
  FUND_MANUAL_ADJUSTMENT_POSTED: '管理员手动调账已记账',
  FUND_BUSINESS_POSTED: '资金业务已记账',
  FUND_POSTING_REVERSED: '资金动账已冲账',
  FUND_WITHDRAWAL_SUBMITTED: '提款申请已提交',
  FUND_WITHDRAWAL_APPROVED: '提款申请已通过并扣款',
  FUND_WITHDRAWAL_REJECTED: '提款申请已拒绝',
  ADVERTISING_RECHARGE_SUBMITTED: '广告充值申请已提交',
  ADVERTISING_RECHARGE_PAID: '广告充值已付款并分摊入账',
  ADVERTISING_RECHARGE_REJECTED: '广告充值申请已驳回',
  ADVERTISING_RECHARGE_WITHDRAWN: '广告充值申请已撤回',
  ADVERTISING_RECHARGE_VOIDED: '广告充值申请已作废并冲正',
  PROXY_NODE_RENEWAL_SUBMITTED: '静态续费申请已提交',
  PROXY_NODE_RENEWAL_PAYMENT_CODE_SUPPLEMENTED: '静态续费收款码已补充',
  PROXY_NODE_RENEWAL_COMPLETED: '静态续费已完成并入账',
  PROXY_NODE_RENEWAL_REJECTED: '静态续费申请已驳回',
  PROXY_NODE_RENEWAL_WITHDRAWN: '静态续费申请已撤回',
  PROXY_NODE_RENEWAL_VOIDED: '静态续费申请已作废并冲正',
  OPERATING_MISC_EXPENSE_POSTED: '运营杂费已入账',
  OPERATING_MISC_EXPENSE_VOIDED: '运营杂费已作废并冲正',
  INVOICE_AUTO_REVIEW_SETTING_UPDATED: '开票审核自动托管设置已变更',
  INVOICE_REQUEST_AUTO_REVIEW_FAILED: '开票自动审核失败',
  PROXY_NODE_SYNCED: '静态节点已同步',
  PROXY_NODE_ASSIGNED: '静态节点已绑定',
  PROXY_NODE_RELEASED: '静态节点已解绑',
  PROXY_NODE_CREATED: '静态节点已新增',
  PROXY_NODE_UPDATED: '静态节点已修改',
  PROXY_NODE_DELETED: '静态节点已删除',
  SALES_RECEIPT_SUBMITTED: '销售收款申请已提交',
  SALES_RECEIPT_VOUCHER_SENT: '表外水单已发送到财务群',
  SALES_RECEIPT_VOUCHER_SKIPPED: '销售收款已过流程（未发水单）',
  SALES_RECEIPT_VOUCHER_REOPENED: '销售收款已退回待发群',
  SALES_RECEIPT_CONFIRMED: '销售收款已确认到账',
  SALES_RECEIPT_APPROVED: '销售收款审核已通过',
  SALES_RECEIPT_REJECTED: '销售收款申请已驳回',
  SALES_RECEIPT_CANCELLED: '销售收款申请已取消',
  SALES_ORDER_CREATED: '销售订单已创建',
  SALES_ORDER_ORDER_STATUS_CHANGED: '销售订单状态已变更',
  SALES_ORDER_TERMINATED: '销售订单已终止',
  SALES_ORDER_TERMINATION_REVERSED: '销售订单终止已撤销',
  SALES_ORDER_FULFILLMENT_STATUS_CHANGED: '销售订单履约状态已变更',
  SALES_ORDER_PAYMENT_TERMS_UPDATED: '销售订单付款约定已修改',
  SALES_ORDER_PAYMENT_RECORDED: '销售订单收款已记录',
  SALES_ORDER_PAYMENT_VOIDED: '销售订单收款已作废',
  SALES_ORDER_DOCUMENT_ATTACHED: '销售订单凭证已关联',
  SALES_ORDER_DOCUMENT_DETACHED: '销售订单凭证已解除',
  SALES_ORDER_PRODUCT_APPENDED: '销售订单产品已追加',
  SALES_ORDER_PRODUCTS_CHANGED: '销售订单产品已修改',
  SALES_ORDER_CUSTOMER_UPDATED: '销售订单客户信息已修改',
  SALES_ORDER_SALES_INFO_UPDATED: '销售订单出单信息已修改',
  PACKAGING_COST_SUBMITTED: '打木架费用已提报',
  PACKAGING_COST_PAID: '打木架费用已付款',
  PACKAGING_COST_AMOUNT_UPDATED: '打木架费用金额已修改',
  CONTAINER_BATCH_CREATED: '柜次已创建',
  CONTAINER_BATCH_UPDATED: '柜次已修改',
  CONTAINER_LOADING_ITEM_UPDATED: '装柜明细已修改',
  CONTAINER_LOADING_ITEM_CREATED: '装柜明细已创建',
  SLH_BILL_IMPORTED: '顺联航账单已导入',
  SLH_RECONCILIATION_BATCH_CREATED: '顺联航对账批次已创建',
  SLH_RECONCILIATION_BATCH_COMPLETED: '顺联航对账批次已结束',
  SLH_RECONCILIATION_BATCH_COMPLETION_REJECTED: '顺联航对账完成被退回（代收超收，相关行已退回未核对）',
  SLH_BILL_LINES_RECONCILED: '顺联航账单明细已核对',
  PURCHASE_ORDER_CREATED: '采购订单已创建',
  PURCHASE_ORDER_REVIEW_MARKS_PREPARED: '采购审核唛头已派发',
  PURCHASE_ORDER_IMAGE_GENERATED: '采购单图片已生成',
  PURCHASE_AUTO_REVIEW_SETTING_UPDATED: '采购审核自动托管设置已变更',
  PURCHASE_ORDER_AUTO_REVIEW_FAILED: '采购自动审核失败',
  PURCHASE_SHIPMENT_NUMBER_ASSIGNED: '采购货件编号已派发',
  PURCHASE_SHIPMENT_WAREHOUSE_RECEIVED: '采购货件已入仓',
  PURCHASE_SHIPMENT_CONTAINER_LOADED: '采购货件已装柜',
  PURCHASE_SHIPMENT_CONTAINER_UNLOADED: '采购货件已解除装柜',
  PURCHASE_SHIPMENT_DELIVERED: '采购货件已签收',
  PURCHASE_SHIPMENT_WAREHOUSE_MOVED: '采购货件已移仓',
  SHIPMENT_OWNERSHIP_RELEASED: '货件已释放进寄仓',
  SHIPMENT_STORAGE_RECORDED: '寄仓记录已生成',
  SHIPMENT_STORAGE_LOCATION_CHANGED: '寄仓位置已变更',
  SHIPMENT_STORAGE_CLAIM_REQUESTED: '调货申请已提交',
  SHIPMENT_STORAGE_CLAIM_REQUEST_WITHDRAWN: '调货申请已撤回',
  SHIPMENT_STORAGE_CLAIM_REQUEST_REJECTED: '调货申请已拒绝',
  SHIPMENT_STORAGE_CLAIMED: '寄仓货件已认领',
  SHIPMENT_STORAGE_VOIDED: '寄仓货件已作废',
  SHIPMENT_COST_TRANSFERRED: '寄仓成本已转移',
  PURCHASE_ORDER_ORDER_STATUS_CHANGED: '采购订单状态已变更',
  PURCHASE_ORDER_REJECTED: '采购订单审核已驳回',
  PURCHASE_ORDER_AMOUNT_REVISED: '采购订单金额已修订',
  PURCHASE_ORDER_FULFILLMENT_STATUS_CHANGED: '采购订单履约状态已变更',
  PURCHASE_ORDER_PAYMENT_RECORDED: '采购订单付款已记录',
  PURCHASE_ORDER_PAYMENT_VOIDED: '采购订单付款已作废',
  PURCHASE_ORDER_DOCUMENT_ATTACHED: '采购订单凭证已关联',
  PURCHASE_ORDER_DOCUMENT_DETACHED: '采购订单凭证已解除',
  INVOICE_REQUEST_CREATED: '开票申请已提交',
  INVOICE_REQUEST_RESUBMITTED: '开票申请已重新提交',
  INVOICE_REQUEST_RETURNED: '开票申请已退回重填',
  INVOICE_REQUEST_NOTIFIED: '开票申请已审核并通知',
  INVOICE_REQUEST_DOCUMENT_UPLOADED: '发票照片已上传',
  INVOICE_REQUEST_SETTLED: '开票成本已结算入账',
  INVOICE_REQUEST_CANCELLED: '开票申请已取消',
  INVOICE_REQUEST_SALES_ORDER_UPDATED: '开票申请关联销售单已变更',
  PURCHASE_SHIPMENT_LOAD_GROUP_CREATED: '装柜合并组已创建',
  PURCHASE_SHIPMENT_LOAD_GROUP_RELEASED: '装柜合并组已释放',
  MACHINE_VIEWING_APPOINTMENT_CREATED: '看机预约已登记',
  MACHINE_VIEWING_APPOINTMENT_UPDATED: '看机预约已修改',
  MACHINE_VIEWING_APPOINTMENT_STATUS_CHANGED: '看机预约状态已变更',
  MACHINE_VIEWING_APPOINTMENT_RESCHEDULED: '看机预约已改期',
  NOTIFICATION_TEMPLATE_UPDATED: '通知模板已更新',
  NOTIFICATION_POLICY_UPDATED: '通知策略已更新',
  NOTIFICATION_CANCELLED: '通知已取消',
  ASSISTANT_CHANNEL_UPDATED: '小助理渠道已更新',
  ASSISTANT_CHANNEL_ENABLED: '小助理渠道已启用',
  ASSISTANT_CHANNEL_DISABLED: '小助理渠道已停用',
  ASSISTANT_ACCOUNT_LOGIN_STARTED: '小助理账号开始登录',
  ASSISTANT_ACCOUNT_LOGGED_IN: '小助理账号已登录',
  ASSISTANT_ACCOUNT_LOGGED_OUT: '小助理账号已退出',
  ASSISTANT_ACCOUNT_RECONNECTED: '小助理账号已重连',
  ASSISTANT_BINDING_CREATED: '员工绑定已创建',
  ASSISTANT_BINDING_VERIFIED: '员工绑定已验证',
  ASSISTANT_BINDING_REVOKED: '员工绑定已停用',
  ASSISTANT_BINDING_INVALIDATED: '员工绑定已失效',
  ASSISTANT_DELIVERY_RESENT: '小助理投递已重试',
  ASSISTANT_TARGET_MESSAGE_SENT: '群目标 @消息已发送',
  PURCHASE_ORDER_CORRECTION_APPLIED: '误建采购链已纠正',
  PACKAGING_COST_CANCELLED: '打木架费用已取消',
  AD_ACCOUNT_SYNCED: '猎豹广告户已同步',
  AD_ACCOUNT_ASSIGNED: '猎豹广告户已绑定',
  AD_ACCOUNT_RELEASED: '猎豹广告户已解绑',
  ADVERTISING_RECHARGE_PAYMENT_CODE_SUPPLEMENTED: '广告充值付款码已补充',
  WECOM_CHANNEL_UPDATED: '企业微信渠道已更新',
  WECOM_APP_CREATED: '企业微信应用已创建',
  WECOM_APP_UPDATED: '企业微信应用已更新',
  WECOM_APP_DISABLED: '企业微信应用已停用',
  WECOM_APP_SECRET_UPDATED: '企业微信应用 Secret 已更新',
  WECOM_EVENT_ROUTE_UPDATED: '企业微信事件路由已更新',
  WECOM_MEMBERSHIP_UPDATED: '企业微信应用成员已更新',
  WECOM_MEMBERSHIP_VERIFIED: '企业微信应用成员已验证',
  WECOM_TARGET_CREATED: '企业微信群目标已创建',
  WECOM_TARGET_UPDATED: '企业微信群目标已更新',
  WECOM_TARGET_TESTED: '企业微信群目标已测试',
  SALES_PERFORMANCE_TARGET_UPDATED: '业绩目标已更新',
  ANNOUNCEMENT_CREATED: '公告已创建',
  ANNOUNCEMENT_UPDATED: '公告已更新',
  ANNOUNCEMENT_DELETED: '公告已删除',
  COMMUNITY_POST_CREATED: '社群帖子已发布',
  COMMUNITY_POST_DELETED: '社群帖子已删除',
  COMMUNITY_POST_HIDDEN: '社群帖子已隐藏',
  COMMUNITY_POST_RESTORED: '社群帖子已恢复',
  COMMUNITY_POST_UPDATED: '社群帖子已编辑',
  COMMUNITY_POST_FEATURED: '社群帖子已设精选',
  COMMUNITY_POST_UNFEATURED: '社群帖子已取消精选',
  COMMUNITY_COMMENT_CREATED: '社群评论已发布',
  COMMUNITY_COMMENT_DELETED: '社群评论已删除',
  COMMUNITY_COMMENT_PINNED: '社群评论已置顶',
  COMMUNITY_COMMENT_UNPINNED: '社群评论已取消置顶',
  EXTERNAL_LINK_CREATED: '常用外链已创建',
  EXTERNAL_LINK_UPDATED: '常用外链已更新',
  EXTERNAL_LINK_DELETED: '常用外链已删除',
  TECHNICIAN_CREATED: '师傅资料已创建',
  TECHNICIAN_UPDATED: '师傅资料已更新',
  TECHNICIAN_DELETED: '师傅资料已删除',
  SEA_EXPRESS_DISPATCHED: '海快出货已登记',
  SEA_EXPRESS_VOIDED: '海快出货已作废',
  SEA_EXPRESS_BILL_IMPORTED: '海快账单已导入',
  SEA_EXPRESS_ROW_UPDATED: '海快记录已更新',
  SEA_EXPRESS_ROW_LINKED: '海快记录已关联货件',
  SEA_EXPRESS_SETTLED: '海快已结算',
  SEA_EXPRESS_SETTLEMENT_REVERSED: '海快结算已撤销',
  SLH_RECONCILIATION_SETTLEMENT_REVERTED: '对账核对已撤销',
  SLH_RECONCILIATION_LOADING_ITEM_FIXED: '对账装柜信息已修正',
  SLH_RECONCILIATION_SALES_AMOUNT_ADJUSTED: '对账销售金额已修正',
  SLH_RECONCILIATION_ISSUE_HELD: '对账问题已挂起',
  SLH_RECONCILIATION_ISSUE_RESOLVED: '对账问题已关闭',
}

export function auditMetadataEntries(
  metadata: AuditEventDto['metadata'],
): AuditMetadataEntry[] {
  return Object.entries(metadata)
    .sort(([left], [right]) => left.localeCompare(right))
    .map(([key, value]) => ({
      key,
      value: value === null ? 'null' : String(value),
    }))
}

export function formatAuditEvent(eventType: string): string {
  // 公开契约内的事件必须具备中文名称；未知历史值仍保留原文，便于管理员排查数据漂移。
  return Object.hasOwn(EVENT_LABELS, eventType)
    ? EVENT_LABELS[eventType as AuditEventDto['eventType']]
    : eventType
}

export function formatAuditOutcome(outcome: string): string {
  if (outcome === 'SUCCESS') {
    return '成功'
  }
  if (outcome === 'FAILURE') {
    return '失败'
  }
  return outcome
}

export function formatAuditChannel(channel: string): string {
  if (channel === 'WEB') {
    return 'Web'
  }
  if (channel === 'MP') {
    return '小程序'
  }
  if (channel === 'MOBILE') {
    return 'iOS App'
  }
  return channel
}

/**
 * 展示名帮助管理员快速识别操作者，稳定的用户 ID 仍由页面相邻列完整保留。
 * USER 理论上总能通过受 Restrict 保护的外键找到用户；若数据异常则显式提示，
 * SYSTEM 与 ANONYMOUS 本来就没有用户展示名，因此使用中性占位符。
 */
export function formatAuditActorDisplayName(
  actorType: string,
  displayName: string | null,
): string {
  const normalizedDisplayName = displayName?.trim()
  if (normalizedDisplayName) {
    return normalizedDisplayName
  }
  return actorType === 'USER' ? '未知用户' : '—'
}

/** 桌面表格与移动卡片共享同一状态语义，避免两套视图出现颜色漂移。 */
export function auditOutcomeTagPresentation(
  outcome: string,
): AuditOutcomeTagPresentation {
  if (outcome === 'SUCCESS') {
    return {
      class: SUCCESS_TAG_CLASS,
      variant: 'outline',
    }
  }
  return { variant: 'destructive' }
}

export function formatAuditTime(value: string): string {
  const timestamp = new Date(value)
  if (Number.isNaN(timestamp.getTime())) {
    return value
  }
  return new Intl.DateTimeFormat('zh-CN', {
    dateStyle: 'medium',
    timeStyle: 'medium',
    // 审计时间也按业务统一时区展示，不跟随操作者浏览器时区。
    timeZone: 'Asia/Shanghai',
  }).format(timestamp)
}
