import type { Prisma } from '../../generated/prisma/client'
import {
  MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
  NOTIFICATION_MEDIA_ALLOWED_KINDS,
  type NotificationMediaInput,
  type NotificationMediaKind,
} from './notification-media'

export const NOTIFICATION_EVENT_TYPES = [
  'PURCHASE_REVIEW_PENDING',
  'INVOICE_REQUEST_REVIEW_PENDING',
  'SLH_RECONCILIATION_COMPLETED',
  'SLH_RECONCILIATION_ISSUE_HELD',
  'SHIPMENT_ARRIVED',
  'FUND_WITHDRAWAL_REVIEW_PENDING',
  'PACKAGING_COST_PAYMENT_PENDING',
  'PURCHASE_PAYABLE_PENDING',
  'SALES_RECEIPT_REVIEW_PENDING',
  'SALES_RECEIPT_VOUCHER_SENT',
  'SALES_RECEIPT_APPROVED',
  'SALES_RECEIPT_REJECTED',
  'PURCHASE_REVIEW_APPROVED',
  'PURCHASE_REVIEW_REJECTED',
  'PURCHASE_ORDER_CANCELLED',
  'STORAGE_CLAIM_REQUEST_PENDING',
  'STORAGE_CLAIM_REQUEST_APPROVED',
  'STORAGE_CLAIM_REQUEST_REJECTED',
  'SHIPMENT_RELEASED_TO_STORAGE',
  'FUND_WITHDRAWAL_APPROVED',
  'FUND_WITHDRAWAL_REJECTED',
  'PACKAGING_COST_PAID',
  'INVOICE_REQUEST_RETURNED',
  'INVOICE_REQUEST_NOTIFIED',
  'INVOICE_REQUEST_ISSUED',
  'INVOICE_REQUEST_SETTLED',
  'INVOICE_REQUEST_CANCELLED',
  'MACHINE_VIEWING_APPOINTMENT_CREATED',
  'MACHINE_VIEWING_APPOINTMENT_RESCHEDULED',
  'MACHINE_VIEWING_APPOINTMENT_FEEDBACK',
  'PROXY_NODE_EXPIRING',
  'ADVERTISING_RECHARGE_PENDING',
  'ADVERTISING_RECHARGE_PAYMENT_CODE_REQUIRED',
  'ADVERTISING_RECHARGE_PAID',
  'ADVERTISING_RECHARGE_REJECTED',
  'ADVERTISING_RECHARGE_VOIDED',
  'SALES_ORDER_SUBMITTED',
  'SALES_ORDER_COMPLETED',
  'PURCHASE_ORDER_COMPLETED',
  'SHIPMENT_SIGNED',
  'SALES_ORDER_TERMINATED',
  'FUND_ACCOUNT_ADJUSTED',
  'PROXY_NODE_EXPIRED',
  'FUND_ACCOUNT_REVERSED',
  'AD_ACCOUNT_BALANCE_LOW',
  'PURCHASE_PAYABLE_PAID',
  'SALES_RECEIPT_CANCELLED',
  'PROXY_NODE_RENEWAL_PENDING',
  'PROXY_NODE_RENEWAL_PAYMENT_CODE_REQUIRED',
  'PROXY_NODE_RENEWAL_COMPLETED',
  'OPERATING_MISC_EXPENSE_POSTED',
  'OPERATING_MISC_EXPENSE_VOIDED',
] as const

export type NotificationEventType = (typeof NOTIFICATION_EVENT_TYPES)[number]

export type NotificationChannel = 'IN_APP' | 'WECOM'

export type NotificationPriority = 'NORMAL' | 'HIGH'

export const NOTIFICATION_DOMAINS = [
  'sales',
  'purchase',
  'shipment',
  'finance',
  'invoice',
  'reconciliation',
  'operations',
  'system',
] as const

export type NotificationDomain = (typeof NOTIFICATION_DOMAINS)[number]

export const NOTIFICATION_DOMAIN_LABELS: Readonly<Record<NotificationDomain, string>> = Object.freeze({
  sales: '销售',
  purchase: '采购',
  shipment: '货件运输',
  finance: '财务',
  invoice: '发票',
  reconciliation: '对账',
  operations: '运营',
  system: '系统',
})

/** 站内通知的业务域筛选由事件类型派生，不单独落库。 */
export const NOTIFICATION_EVENT_DOMAIN: Readonly<Record<NotificationEventType, NotificationDomain>> = Object.freeze({
  PURCHASE_REVIEW_PENDING: 'purchase',
  INVOICE_REQUEST_REVIEW_PENDING: 'invoice',
  SLH_RECONCILIATION_COMPLETED: 'reconciliation',
  SLH_RECONCILIATION_ISSUE_HELD: 'reconciliation',
  SHIPMENT_ARRIVED: 'shipment',
  FUND_WITHDRAWAL_REVIEW_PENDING: 'finance',
  PACKAGING_COST_PAYMENT_PENDING: 'finance',
  PURCHASE_PAYABLE_PENDING: 'finance',
  SALES_RECEIPT_REVIEW_PENDING: 'sales',
  SALES_RECEIPT_VOUCHER_SENT: 'sales',
  SALES_RECEIPT_APPROVED: 'sales',
  SALES_RECEIPT_REJECTED: 'sales',
  PURCHASE_REVIEW_APPROVED: 'purchase',
  PURCHASE_REVIEW_REJECTED: 'purchase',
  PURCHASE_ORDER_CANCELLED: 'purchase',
  STORAGE_CLAIM_REQUEST_PENDING: 'shipment',
  STORAGE_CLAIM_REQUEST_APPROVED: 'shipment',
  STORAGE_CLAIM_REQUEST_REJECTED: 'shipment',
  SHIPMENT_RELEASED_TO_STORAGE: 'shipment',
  FUND_WITHDRAWAL_APPROVED: 'finance',
  FUND_WITHDRAWAL_REJECTED: 'finance',
  PACKAGING_COST_PAID: 'finance',
  INVOICE_REQUEST_RETURNED: 'invoice',
  INVOICE_REQUEST_NOTIFIED: 'invoice',
  INVOICE_REQUEST_ISSUED: 'invoice',
  INVOICE_REQUEST_SETTLED: 'invoice',
  INVOICE_REQUEST_CANCELLED: 'invoice',
  MACHINE_VIEWING_APPOINTMENT_CREATED: 'operations',
  MACHINE_VIEWING_APPOINTMENT_RESCHEDULED: 'operations',
  MACHINE_VIEWING_APPOINTMENT_FEEDBACK: 'operations',
  PROXY_NODE_EXPIRING: 'operations',
  ADVERTISING_RECHARGE_PENDING: 'operations',
  ADVERTISING_RECHARGE_PAYMENT_CODE_REQUIRED: 'operations',
  ADVERTISING_RECHARGE_PAID: 'operations',
  ADVERTISING_RECHARGE_REJECTED: 'operations',
  ADVERTISING_RECHARGE_VOIDED: 'operations',
  SALES_ORDER_SUBMITTED: 'sales',
  SALES_ORDER_COMPLETED: 'sales',
  PURCHASE_ORDER_COMPLETED: 'purchase',
  SHIPMENT_SIGNED: 'shipment',
  SALES_ORDER_TERMINATED: 'sales',
  FUND_ACCOUNT_ADJUSTED: 'finance',
  PROXY_NODE_EXPIRED: 'operations',
  FUND_ACCOUNT_REVERSED: 'finance',
  AD_ACCOUNT_BALANCE_LOW: 'operations',
  PURCHASE_PAYABLE_PAID: 'purchase',
  SALES_RECEIPT_CANCELLED: 'sales',
  PROXY_NODE_RENEWAL_PENDING: 'operations',
  PROXY_NODE_RENEWAL_PAYMENT_CODE_REQUIRED: 'operations',
  PROXY_NODE_RENEWAL_COMPLETED: 'operations',
  OPERATING_MISC_EXPENSE_POSTED: 'operations',
  OPERATING_MISC_EXPENSE_VOIDED: 'operations',
})

export const NOTIFICATION_EVENT_LABELS: Readonly<Record<NotificationEventType, string>> = Object.freeze({
  PURCHASE_REVIEW_PENDING: '采购审核',
  INVOICE_REQUEST_REVIEW_PENDING: '开票申请',
  SLH_RECONCILIATION_COMPLETED: '对账完成',
  SLH_RECONCILIATION_ISSUE_HELD: '对账差异挂起',
  SHIPMENT_ARRIVED: '货件到仓',
  FUND_WITHDRAWAL_REVIEW_PENDING: '提现审核',
  PACKAGING_COST_PAYMENT_PENDING: '包装待付款',
  PURCHASE_PAYABLE_PENDING: '采购待付款',
  SALES_RECEIPT_REVIEW_PENDING: '收款审核',
  SALES_RECEIPT_VOUCHER_SENT: '表外水单发送',
  SALES_RECEIPT_APPROVED: '收款通过',
  SALES_RECEIPT_REJECTED: '收款驳回',
  PURCHASE_REVIEW_APPROVED: '采购审核通过',
  PURCHASE_REVIEW_REJECTED: '采购审核驳回',
  PURCHASE_ORDER_CANCELLED: '采购取消',
  STORAGE_CLAIM_REQUEST_PENDING: '调货申请',
  STORAGE_CLAIM_REQUEST_APPROVED: '调货通过',
  STORAGE_CLAIM_REQUEST_REJECTED: '调货驳回',
  SHIPMENT_RELEASED_TO_STORAGE: '货件转寄仓',
  FUND_WITHDRAWAL_APPROVED: '提现通过',
  FUND_WITHDRAWAL_REJECTED: '提现驳回',
  PACKAGING_COST_PAID: '包装已付款',
  INVOICE_REQUEST_RETURNED: '开票退回',
  INVOICE_REQUEST_NOTIFIED: '已通知开票',
  INVOICE_REQUEST_ISSUED: '发票已开具',
  INVOICE_REQUEST_SETTLED: '开票已结算',
  INVOICE_REQUEST_CANCELLED: '开票取消',
  MACHINE_VIEWING_APPOINTMENT_CREATED: '看机预约',
  MACHINE_VIEWING_APPOINTMENT_RESCHEDULED: '看机预约改期',
  MACHINE_VIEWING_APPOINTMENT_FEEDBACK: '看机预约反馈',
  PROXY_NODE_EXPIRING: '节点即将到期',
  ADVERTISING_RECHARGE_PENDING: '广告户充值',
  ADVERTISING_RECHARGE_PAYMENT_CODE_REQUIRED: '广告户充值补充付款码',
  ADVERTISING_RECHARGE_PAID: '广告充值已付款',
  ADVERTISING_RECHARGE_REJECTED: '广告充值驳回',
  ADVERTISING_RECHARGE_VOIDED: '广告充值作废',
  SALES_ORDER_SUBMITTED: '销售订单提交',
  SALES_ORDER_COMPLETED: '销售订单完成',
  PURCHASE_ORDER_COMPLETED: '采购订单完成',
  SHIPMENT_SIGNED: '货件签收',
  SALES_ORDER_TERMINATED: '销售订单终止',
  FUND_ACCOUNT_ADJUSTED: '资金账户调整',
  PROXY_NODE_EXPIRED: '节点已过期',
  FUND_ACCOUNT_REVERSED: '资金冲账',
  AD_ACCOUNT_BALANCE_LOW: '广告户余额预警',
  PURCHASE_PAYABLE_PAID: '采购已付款',
  SALES_RECEIPT_CANCELLED: '收款取消',
  PROXY_NODE_RENEWAL_PENDING: '静态节点续费申请',
  PROXY_NODE_RENEWAL_PAYMENT_CODE_REQUIRED: '静态节点续费补收款码',
  PROXY_NODE_RENEWAL_COMPLETED: '静态节点续费完成',
  OPERATING_MISC_EXPENSE_POSTED: '运营杂费入账',
  OPERATING_MISC_EXPENSE_VOIDED: '运营杂费作废',
})

/** 已有业务发布点的事件；未登记的事件允许提前配置但不会触发。 */
export const IMPLEMENTED_NOTIFICATION_EVENT_TYPES: readonly NotificationEventType[] = Object.freeze([
  'PURCHASE_REVIEW_PENDING',
  'INVOICE_REQUEST_REVIEW_PENDING',
  'SLH_RECONCILIATION_COMPLETED',
  'SLH_RECONCILIATION_ISSUE_HELD',
  'SHIPMENT_ARRIVED',
  'FUND_WITHDRAWAL_REVIEW_PENDING',
  'PACKAGING_COST_PAYMENT_PENDING',
  'PURCHASE_PAYABLE_PENDING',
  'SALES_RECEIPT_REVIEW_PENDING',
  'SALES_RECEIPT_VOUCHER_SENT',
  'SALES_RECEIPT_APPROVED',
  'SALES_RECEIPT_REJECTED',
  'PURCHASE_REVIEW_APPROVED',
  'PURCHASE_REVIEW_REJECTED',
  'PURCHASE_ORDER_CANCELLED',
  'STORAGE_CLAIM_REQUEST_PENDING',
  'STORAGE_CLAIM_REQUEST_APPROVED',
  'STORAGE_CLAIM_REQUEST_REJECTED',
  'SHIPMENT_RELEASED_TO_STORAGE',
  'FUND_WITHDRAWAL_APPROVED',
  'FUND_WITHDRAWAL_REJECTED',
  'PACKAGING_COST_PAID',
  'INVOICE_REQUEST_RETURNED',
  'INVOICE_REQUEST_NOTIFIED',
  'INVOICE_REQUEST_ISSUED',
  'INVOICE_REQUEST_SETTLED',
  'INVOICE_REQUEST_CANCELLED',
  'MACHINE_VIEWING_APPOINTMENT_CREATED',
  'MACHINE_VIEWING_APPOINTMENT_RESCHEDULED',
  'MACHINE_VIEWING_APPOINTMENT_FEEDBACK',
  'PROXY_NODE_EXPIRING',
  'ADVERTISING_RECHARGE_PENDING',
  'ADVERTISING_RECHARGE_PAYMENT_CODE_REQUIRED',
  'ADVERTISING_RECHARGE_PAID',
  'ADVERTISING_RECHARGE_REJECTED',
  'ADVERTISING_RECHARGE_VOIDED',
  'SALES_ORDER_COMPLETED',
  'PURCHASE_ORDER_COMPLETED',
  'SHIPMENT_SIGNED',
  'SALES_ORDER_SUBMITTED',
  'SALES_ORDER_TERMINATED',
  'FUND_ACCOUNT_ADJUSTED',
  'PROXY_NODE_EXPIRED',
  'FUND_ACCOUNT_REVERSED',
  'AD_ACCOUNT_BALANCE_LOW',
  'PURCHASE_PAYABLE_PAID',
  'SALES_RECEIPT_CANCELLED',
  'PROXY_NODE_RENEWAL_PENDING',
  'PROXY_NODE_RENEWAL_PAYMENT_CODE_REQUIRED',
  'PROXY_NODE_RENEWAL_COMPLETED',
  'OPERATING_MISC_EXPENSE_POSTED',
  'OPERATING_MISC_EXPENSE_VOIDED',
])

/**
 * `COMMAND_TARGET` 模式下业务发布时如何解析收件人。
 *
 * 动态目标没有固定值，管理端用它说明“发布时会把通知发给谁”；
 * 新增有触发源的事件时必须同步补这里，避免配置页只显示笼统的“动态传入”。
 */
export const NOTIFICATION_EVENT_DYNAMIC_TARGET_LABELS: Readonly<Record<NotificationEventType, string>> = Object.freeze({
  PURCHASE_REVIEW_PENDING: '拥有采购审核权限的人',
  INVOICE_REQUEST_REVIEW_PENDING: '拥有开票审核权限的人',
  SLH_RECONCILIATION_COMPLETED: '拥有对账权限的人',
  SLH_RECONCILIATION_ISSUE_HELD: '订单出单人',
  SHIPMENT_ARRIVED: '拥有采购单查看权限的人',
  FUND_WITHDRAWAL_REVIEW_PENDING: '提现申请人',
  PACKAGING_COST_PAYMENT_PENDING: '拥有打木架付款权限的人',
  PURCHASE_PAYABLE_PENDING: '拥有采购付款权限的人',
  SALES_RECEIPT_REVIEW_PENDING: '拥有收款审核权限的人',
  SALES_RECEIPT_VOUCHER_SENT: '拥有收款审核权限的人',
  SALES_RECEIPT_APPROVED: '收款提交人',
  SALES_RECEIPT_REJECTED: '收款提交人',
  PURCHASE_REVIEW_APPROVED: '采购单创建人',
  PURCHASE_REVIEW_REJECTED: '采购单创建人',
  PURCHASE_ORDER_CANCELLED: '采购单创建人',
  STORAGE_CLAIM_REQUEST_PENDING: '拥有仓储认领权限的人',
  STORAGE_CLAIM_REQUEST_APPROVED: '认领申请人',
  STORAGE_CLAIM_REQUEST_REJECTED: '认领申请人',
  SHIPMENT_RELEASED_TO_STORAGE: '采购人员角色',
  FUND_WITHDRAWAL_APPROVED: '提现申请人',
  FUND_WITHDRAWAL_REJECTED: '提现申请人',
  PACKAGING_COST_PAID: '打木架费用提报人',
  INVOICE_REQUEST_RETURNED: '开票申请人',
  INVOICE_REQUEST_NOTIFIED: '开票申请人',
  INVOICE_REQUEST_ISSUED: '开票申请人',
  INVOICE_REQUEST_SETTLED: '开票申请人',
  INVOICE_REQUEST_CANCELLED: '开票申请人',
  MACHINE_VIEWING_APPOINTMENT_CREATED: '采购人员角色',
  MACHINE_VIEWING_APPOINTMENT_RESCHEDULED: '采购人员角色',
  MACHINE_VIEWING_APPOINTMENT_FEEDBACK: '预约提交人',
  PROXY_NODE_EXPIRING: '节点负责人；未绑定时发给拥有代理节点管理权限的人',
  ADVERTISING_RECHARGE_PENDING: '拥有广告充值付款权限的人',
  ADVERTISING_RECHARGE_PAYMENT_CODE_REQUIRED: '系统管理员角色',
  ADVERTISING_RECHARGE_PAID: '充值申请人',
  ADVERTISING_RECHARGE_REJECTED: '充值申请人',
  ADVERTISING_RECHARGE_VOIDED: '充值申请人',
  SALES_ORDER_SUBMITTED: '销售单创建人',
  SALES_ORDER_COMPLETED: '销售单出单人',
  PURCHASE_ORDER_COMPLETED: '采购单创建人',
  SHIPMENT_SIGNED: '销售单出单人',
  SALES_ORDER_TERMINATED: '采购人员角色',
  FUND_ACCOUNT_ADJUSTED: '调账归属用户',
  PROXY_NODE_EXPIRED: '节点负责人；未绑定时发给拥有代理节点管理权限的人',
  FUND_ACCOUNT_REVERSED: '原流水归属用户',
  AD_ACCOUNT_BALANCE_LOW: '广告户绑定负责人；未绑定时发给拥有广告户管理权限的人',
  PURCHASE_PAYABLE_PAID: '采购单创建人',
  SALES_RECEIPT_CANCELLED: '拥有收款审核权限的人',
  PROXY_NODE_RENEWAL_PENDING: '拥有静态续费付款权限的人',
  PROXY_NODE_RENEWAL_PAYMENT_CODE_REQUIRED: '系统管理员角色',
  PROXY_NODE_RENEWAL_COMPLETED: '续费申请人',
  OPERATING_MISC_EXPENSE_POSTED: '结算对象用户；公司全担时无个人收件人',
  OPERATING_MISC_EXPENSE_VOIDED: '原结算对象用户与录入人',
})

export function notificationEventDynamicTargetLabel(eventType: string): string | null {
  return (NOTIFICATION_EVENT_DYNAMIC_TARGET_LABELS as Readonly<Record<string, string>>)[eventType] ?? null
}

/**
 * 事件向内容承诺的变量集合，用于校验占位符兼容性。
 * 尚无触发源的事件不登记，避免阻断管理员提前配置；接入事件时同步补变量。
 */
export const NOTIFICATION_EVENT_VARIABLES: Readonly<Partial<Record<NotificationEventType, readonly string[]>>> = Object.freeze({
  PURCHASE_REVIEW_PENDING: [
    'orderNo',
    'orderId',
    'vendorName',
    'totalAmount',
    'currencyCode',
    'lineCount',
    'partCount',
    'customerName',
  ],
  INVOICE_REQUEST_REVIEW_PENDING: [
    'invoiceNo',
    'invoiceRequestId',
    'buyerName',
    'buyerTaxId',
    'invoiceLines',
    'salesAmount',
    'taxAmount',
    'totalAmount',
    'invoiceRemark',
    'recipientName',
    'recipientPhone',
    'recipientAddress',
    'invoiceReviewUrl',
    'lineCount',
  ],
  SHIPMENT_ARRIVED: [
    'orderNo',
    'orderId',
    'partNumbers',
    'receivedPartCount',
    'receivedAt',
    'customerName',
    'vendorName',
    'orderStatus',
    'fulfillmentStatus',
    'shippingMark',
  ],
  SLH_RECONCILIATION_COMPLETED: [
    'batchNo',
    'slhBillNo',
    'memberCount',
    'reconciledMemberCount',
    'settlementTotalCny',
    'fundPostingCount',
    'completedAt',
  ],
  SLH_RECONCILIATION_ISSUE_HELD: [
    'batchNo',
    'slhBillNo',
    'lineNumber',
    'orderNo',
    'kindLabel',
    'description',
    'heldAt',
  ],
  FUND_WITHDRAWAL_REVIEW_PENDING: ['withdrawalNo', 'applicantName', 'amount', 'currencyCode', 'occurredAt', 'reviewUrl'],
  PACKAGING_COST_PAYMENT_PENDING: ['requestCount', 'totalAmountCny'],
  PURCHASE_PAYABLE_PENDING: ['orderCount', 'totalDueAmountCny'],
  SALES_RECEIPT_REVIEW_PENDING: ['collectionNo', 'submitterName', 'orderNo', 'customerName', 'amount', 'currencyCode', 'paymentType', 'paymentMethod', 'receivedAt', 'remark'],
  SALES_RECEIPT_VOUCHER_SENT: ['collectionNo', 'submitterName', 'orderNo', 'customerName', 'amount', 'currencyCode', 'paymentType', 'paymentMethod', 'receivedAt', 'remark'],
  SALES_RECEIPT_APPROVED: ['collectionNo', 'submitterName', 'orderNo', 'amount', 'currencyCode', 'paymentType', 'paymentMethod', 'receivedAt', 'remark'],
  SALES_RECEIPT_REJECTED: ['collectionNo', 'submitterName', 'orderNo', 'amount', 'currencyCode', 'paymentType', 'reason', 'paymentMethod', 'receivedAt', 'remark'],
  PURCHASE_REVIEW_APPROVED: ['orderNo', 'vendorName', 'totalAmount', 'currencyCode', 'orderStatus', 'paymentStatus', 'shippingMark', 'orderDate', 'productLines', 'partMarks', 'depositAmount', 'balanceAmount', 'orderRemark'],
  PURCHASE_REVIEW_REJECTED: ['orderNo', 'vendorName', 'reason', 'orderStatus', 'paymentStatus', 'shippingMark', 'orderDate'],
  PURCHASE_ORDER_CANCELLED: ['orderNo', 'vendorName', 'reason', 'orderStatus', 'paymentStatus', 'shippingMark', 'orderDate'],
  STORAGE_CLAIM_REQUEST_PENDING: ['shipmentNo', 'salesOrderNo', 'storageRecordId', 'originCustomerName', 'shippingMark', 'warehouseLabel', 'containerChanges'],
  STORAGE_CLAIM_REQUEST_APPROVED: ['shipmentNo', 'salesOrderNo', 'storageRecordId', 'originCustomerName', 'shippingMark', 'warehouseLabel', 'containerChanges'],
  STORAGE_CLAIM_REQUEST_REJECTED: ['shipmentNo', 'salesOrderNo', 'storageRecordId', 'reason', 'originCustomerName', 'shippingMark', 'warehouseLabel'],
  SHIPMENT_RELEASED_TO_STORAGE: ['shipmentNos', 'releaseCount', 'locationScope', 'originSalesOrderNo', 'reason', 'originCustomerName', 'shippingMark', 'warehouseLabel'],
  FUND_WITHDRAWAL_APPROVED: ['withdrawalNo', 'applicantName', 'amount', 'currencyCode', 'occurredAt'],
  FUND_WITHDRAWAL_REJECTED: ['withdrawalNo', 'applicantName', 'amount', 'reason', 'currencyCode', 'occurredAt'],
  PACKAGING_COST_PAID: ['shipmentNo', 'amount', 'currencyCode'],
  INVOICE_REQUEST_RETURNED: ['invoiceNo', 'invoiceRequestId', 'buyerName', 'reason'],
  INVOICE_REQUEST_NOTIFIED: ['invoiceNo', 'invoiceRequestId', 'buyerName'],
  INVOICE_REQUEST_ISSUED: ['invoiceNo', 'invoiceRequestId', 'buyerName', 'occurredAt'],
  INVOICE_REQUEST_SETTLED: ['invoiceNo', 'invoiceRequestId', 'settleAmountCny', 'occurredAt'],
  INVOICE_REQUEST_CANCELLED: ['invoiceNo', 'invoiceRequestId', 'reason', 'occurredAt'],
  MACHINE_VIEWING_APPOINTMENT_CREATED: ['appointmentNo', 'appointmentDate', 'period', 'hour', 'site', 'machineType', 'customerName', 'customerPhone', 'contactPerson', 'status', 'remark'],
  MACHINE_VIEWING_APPOINTMENT_RESCHEDULED: ['appointmentNo', 'previousAppointmentTime', 'appointmentTime', 'site', 'machineType', 'customerName', 'contactPerson'],
  MACHINE_VIEWING_APPOINTMENT_FEEDBACK: ['appointmentNo', 'appointmentTime', 'site', 'machineType', 'customerName', 'customerPhone', 'contactPerson', 'feedback'],
  PROXY_NODE_EXPIRING: ['nodeLabel', 'host', 'expiresAt', 'daysRemaining', 'assignedUserName'],
  ADVERTISING_RECHARGE_PENDING: ['rechargeNo', 'applicantName', 'accountType', 'adAccountName', 'rechargeAmount', 'rechargeCurrency', 'adAccountNo', 'status', 'rechargeUrl'],
  ADVERTISING_RECHARGE_PAYMENT_CODE_REQUIRED: ['rechargeNo', 'applicantName', 'accountType', 'adAccountName', 'rechargeAmount', 'rechargeCurrency', 'adAccountNo', 'status', 'rechargeUrl'],
  ADVERTISING_RECHARGE_PAID: ['rechargeNo', 'paymentAmountCny', 'occurredAt', 'adAccountNo', 'status', 'paidAt'],
  ADVERTISING_RECHARGE_REJECTED: ['rechargeNo', 'reason', 'occurredAt', 'adAccountNo', 'status', 'paidAt'],
  ADVERTISING_RECHARGE_VOIDED: ['rechargeNo', 'reason', 'paymentAmountCny', 'occurredAt', 'adAccountNo', 'status', 'paidAt'],
  SALES_ORDER_SUBMITTED: ['orderNo', 'orderId', 'customerName', 'customerFbName', 'customerLineName', 'orderDate', 'agreedTotalAmount', 'currencyCode', 'lineCount', 'salesProducts', 'issuerName'],
  SALES_ORDER_COMPLETED: ['orderNo', 'customerName', 'occurredAt', 'agreedTotalAmount', 'currencyCode', 'customerPhone', 'orderStatus', 'paymentStatus', 'fulfillmentStatus'],
  PURCHASE_ORDER_COMPLETED: ['orderNo', 'vendorName', 'occurredAt', 'orderStatus', 'paymentStatus', 'shippingMark', 'orderDate'],
  SHIPMENT_SIGNED: ['orderNo', 'customerName', 'occurredAt', 'agreedTotalAmount', 'currencyCode', 'customerPhone', 'orderStatus', 'paymentStatus', 'fulfillmentStatus'],
  SALES_ORDER_TERMINATED: ['orderNo', 'customerName', 'reason', 'occurredAt', 'agreedTotalAmount', 'currencyCode', 'customerPhone', 'orderStatus', 'paymentStatus', 'fulfillmentStatus'],
  FUND_ACCOUNT_ADJUSTED: ['amount', 'currencyCode', 'reason', 'occurredAt'],
  PROXY_NODE_EXPIRED: ['nodeLabel', 'host', 'expiresAt', 'assignedUserName'],
  FUND_ACCOUNT_REVERSED: ['amount', 'currencyCode', 'reason', 'occurredAt'],
  AD_ACCOUNT_BALANCE_LOW: ['adAccountName', 'adAccountNo', 'availableBalance', 'balanceThreshold', 'sevenDayAverage', 'expectedDays', 'companyName'],
  PURCHASE_PAYABLE_PAID: ['orderNo', 'orderId', 'vendorName', 'paymentType', 'amount', 'currencyCode', 'paidAt', 'paymentStatus'],
  SALES_RECEIPT_CANCELLED: ['collectionNo', 'submitterName', 'cancelledByName', 'orderNo', 'customerName', 'amount', 'currencyCode', 'paymentType', 'paymentMethod', 'receivedAt', 'remark', 'fromStatus', 'reason'],
  PROXY_NODE_RENEWAL_PENDING: ['renewalNo', 'applicantName', 'nodeHost', 'nodePort', 'countryName', 'nodeSource', 'status', 'renewalUrl'],
  PROXY_NODE_RENEWAL_PAYMENT_CODE_REQUIRED: ['renewalNo', 'applicantName', 'nodeHost', 'nodePort', 'countryName', 'nodeSource', 'status', 'renewalUrl'],
  PROXY_NODE_RENEWAL_COMPLETED: ['renewalNo', 'applicantName', 'nodeHost', 'nodePort', 'countryName', 'nodeSource', 'renewalCostCny', 'paidAt', 'occurredAt', 'status', 'renewalUrl'],
  OPERATING_MISC_EXPENSE_POSTED: ['expenseNo', 'categoryName', 'settlementModeName', 'amount', 'totalAmountCny', 'expenseRemark', 'occurredAt', 'detailUrl'],
  OPERATING_MISC_EXPENSE_VOIDED: ['expenseNo', 'categoryName', 'settlementModeName', 'amount', 'totalAmountCny', 'expenseRemark', 'reason', 'occurredAt', 'detailUrl'],
})

/**
 * 已验收过附件能力的事件清单，服务管理端提示、IMAGE 内容项来源选择与来源键校验。
 *
 * 是否真的发送附件仍由事件渠道的 IMAGE 内容项决定；来源键必须在这里声明，
 * 业务乱传的键会在发布时被拦下并留痕。
 */
export interface NotificationEventMediaSource {
  /** 稳定的业务语义键，禁止直接使用数据库字段名。 */
  readonly key: string
  readonly label: string
}

export interface NotificationEventMediaCapability {
  readonly maxCount: number
  readonly kinds: readonly NotificationMediaKind[]
  readonly sources: readonly NotificationEventMediaSource[]
}

const SALES_RECEIPT_VOUCHER_SOURCE: readonly NotificationEventMediaSource[] = Object.freeze([
  Object.freeze({ key: 'salesReceipt.voucher', label: '收款凭证' }),
])
const INVOICE_DOCUMENT_SOURCE: readonly NotificationEventMediaSource[] = Object.freeze([
  Object.freeze({ key: 'invoice.document', label: '发票照片' }),
])
const ADVERTISING_SOURCES: readonly NotificationEventMediaSource[] = Object.freeze([
  Object.freeze({ key: 'advertising.qr', label: '收款二维码' }),
  Object.freeze({ key: 'advertising.proof', label: '付款截图' }),
])
const MACHINE_VIEWING_PHOTO_SOURCE: readonly NotificationEventMediaSource[] = Object.freeze([
  Object.freeze({ key: 'machineViewing.materialPhoto', label: '看机物料照片' }),
])
const PROXY_NODE_RENEWAL_SOURCES: readonly NotificationEventMediaSource[] = Object.freeze([
  Object.freeze({ key: 'proxyNodeRenewal.qr', label: '收款码' }),
  Object.freeze({ key: 'proxyNodeRenewal.proof', label: '付款截图' }),
])

export const NOTIFICATION_EVENT_MEDIA: Readonly<Partial<Record<NotificationEventType, NotificationEventMediaCapability>>> = Object.freeze({
  SALES_RECEIPT_REVIEW_PENDING: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: SALES_RECEIPT_VOUCHER_SOURCE,
  }),
  SALES_RECEIPT_VOUCHER_SENT: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: SALES_RECEIPT_VOUCHER_SOURCE,
  }),
  SALES_RECEIPT_APPROVED: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: SALES_RECEIPT_VOUCHER_SOURCE,
  }),
  SALES_RECEIPT_REJECTED: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: SALES_RECEIPT_VOUCHER_SOURCE,
  }),
  PURCHASE_REVIEW_APPROVED: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: Object.freeze([
      Object.freeze({ key: 'purchase.orderImage', label: '采购单图片' }),
    ]),
  }),
  FUND_WITHDRAWAL_APPROVED: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: Object.freeze([
      Object.freeze({ key: 'fundWithdrawal.paymentProof', label: '付款截图' }),
    ]),
  }),
  INVOICE_REQUEST_ISSUED: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: INVOICE_DOCUMENT_SOURCE,
  }),
  INVOICE_REQUEST_SETTLED: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: INVOICE_DOCUMENT_SOURCE,
  }),
  PACKAGING_COST_PAID: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: Object.freeze([
      Object.freeze({ key: 'packaging.paymentVoucher', label: '付款截图' }),
      Object.freeze({ key: 'packaging.packagingImage', label: '包装图片' }),
      Object.freeze({ key: 'packaging.quotationImage', label: '报价图片' }),
    ]),
  }),
  ADVERTISING_RECHARGE_PENDING: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: Object.freeze([
      Object.freeze({ key: 'advertising.qr', label: '收款二维码' }),
    ]),
  }),
  ADVERTISING_RECHARGE_PAID: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: ADVERTISING_SOURCES,
  }),
  ADVERTISING_RECHARGE_REJECTED: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: ADVERTISING_SOURCES,
  }),
  ADVERTISING_RECHARGE_VOIDED: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: ADVERTISING_SOURCES,
  }),
  SALES_ORDER_SUBMITTED: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: Object.freeze([
      Object.freeze({ key: 'salesOrder.issuanceVoucher', label: '出单凭证' }),
    ]),
  }),
  SHIPMENT_SIGNED: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: Object.freeze([
      Object.freeze({ key: 'salesOrder.deliveryReceipt', label: '签收单' }),
    ]),
  }),
  PURCHASE_ORDER_COMPLETED: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: Object.freeze([
      Object.freeze({ key: 'purchase.paymentVoucher', label: '付款凭证' }),
      Object.freeze({ key: 'purchase.deliveryReceipt', label: '签收单' }),
    ]),
  }),
  PURCHASE_PAYABLE_PAID: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: Object.freeze([
      Object.freeze({ key: 'purchase.paymentVoucher', label: '付款凭证' }),
    ]),
  }),
  MACHINE_VIEWING_APPOINTMENT_CREATED: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: MACHINE_VIEWING_PHOTO_SOURCE,
  }),
  PROXY_NODE_RENEWAL_PENDING: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: Object.freeze([
      Object.freeze({ key: 'proxyNodeRenewal.qr', label: '收款码' }),
    ]),
  }),
  PROXY_NODE_RENEWAL_COMPLETED: Object.freeze({
    maxCount: MAX_NOTIFICATION_MEDIA_ATTACHMENTS,
    kinds: NOTIFICATION_MEDIA_ALLOWED_KINDS,
    sources: PROXY_NODE_RENEWAL_SOURCES,
  }),
})

export function notificationEventVariables(eventType: string): readonly string[] | null {
  if (!Object.prototype.hasOwnProperty.call(NOTIFICATION_EVENT_VARIABLES, eventType)) {
    return null
  }
  return NOTIFICATION_EVENT_VARIABLES[eventType as NotificationEventType] ?? null
}

export function notificationEventMediaCapability(eventType: string): NotificationEventMediaCapability | null {
  if (!Object.prototype.hasOwnProperty.call(NOTIFICATION_EVENT_MEDIA, eventType)) {
    return null
  }
  return NOTIFICATION_EVENT_MEDIA[eventType as NotificationEventType] ?? null
}

export interface NotificationVariableDefinition {
  readonly name: string
  readonly label: string
  readonly description: string
  readonly example: string
  readonly sensitive: boolean
  readonly maxLength: number
  readonly required: boolean
}

/**
 * 变量说明的唯一真相，供管理端展示可用变量；变量名同时参与事件契约校验。
 * 新增或修改变量时必须同步更新这里，并保证事件变量列表中的名字都有定义。
 */
export const NOTIFICATION_VARIABLE_DEFINITIONS: Readonly<Record<string, NotificationVariableDefinition>> = Object.freeze({
  orderNo: {
    name: 'orderNo',
    label: '采购单号',
    description: '采购单编号，来自编号规则签发结果。',
    example: 'CG/20261109-0001',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  orderId: {
    name: 'orderId',
    label: '采购单 ID',
    description: '采购单 UUID，用于站内详情跳转链接。',
    example: '5f0c2d8e-8d0f-4f0e-9a7a-0f1b2c3d4e5f',
    sensitive: false,
    maxLength: 64,
    required: false,
  },
  vendorName: {
    name: 'vendorName',
    label: '供货方',
    description: '采购单供货方名称，可能是自定义名称或字典显示值。',
    example: '千树设备有限公司',
    sensitive: false,
    maxLength: 128,
    required: true,
  },
  totalAmount: {
    name: 'totalAmount',
    label: '金额',
    description: '采购总额或开票金额，已按业务口径格式化。',
    example: '1,234.56',
    sensitive: true,
    maxLength: 32,
    required: true,
  },
  currencyCode: {
    name: 'currencyCode',
    label: '币种',
    description: '金额对应的币种代码。',
    example: 'CNY',
    sensitive: false,
    maxLength: 16,
    required: true,
  },
  lineCount: {
    name: 'lineCount',
    label: '明细行数',
    description: '单据的明细行数（采购单、开票申请或销售单）。',
    example: '3',
    sensitive: false,
    maxLength: 16,
    required: true,
  },
  partCount: {
    name: 'partCount',
    label: '货件数',
    description: '采购单包含的货件数量。',
    example: '2',
    sensitive: false,
    maxLength: 16,
    required: true,
  },
  customerName: {
    name: 'customerName',
    label: '客户名称',
    description: '关联销售单的客户名称；未关联或查询失败时为空。',
    example: '张三',
    sensitive: true,
    maxLength: 128,
    required: false,
  },
  invoiceNo: {
    name: 'invoiceNo',
    label: '开票申请号',
    description: '开票申请编号。',
    example: 'KP/20261109-0001',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  invoiceRequestId: {
    name: 'invoiceRequestId',
    label: '开票申请 ID',
    description: '开票申请 UUID，用于站内详情跳转链接。',
    example: '8a4b1c2d-3e4f-4a5b-8c6d-7e8f9012a3b4',
    sensitive: false,
    maxLength: 64,
    required: false,
  },
  buyerName: {
    name: 'buyerName',
    label: '购买方',
    description: '开票申请的购买方名称。',
    example: '千树设备有限公司',
    sensitive: true,
    maxLength: 128,
    required: true,
  },
  buyerTaxId: {
    name: 'buyerTaxId',
    label: '统一编号',
    description: '开票申请的统一编号（统编）。',
    example: '52397397',
    sensitive: true,
    maxLength: 16,
    required: true,
  },
  invoiceLines: {
    name: 'invoiceLines',
    label: '开票明细',
    description: '按开票明细行拼装的多行文本块，含品名、数量、单价、金额；多行时每块带 [明细行N] 小标题并以空行分隔。',
    example: '品名：撕碎機\n数量：1\n单价：100000\n金额：100000',
    sensitive: false,
    maxLength: 1_500,
    required: true,
  },
  salesAmount: {
    name: 'salesAmount',
    label: '销售额合计',
    description: '开票申请的销售额合计（整数台币）。',
    example: '100000',
    sensitive: true,
    maxLength: 32,
    required: true,
  },
  taxAmount: {
    name: 'taxAmount',
    label: '营业税应税',
    description: '开票申请的营业税应税金额（整数台币）。',
    example: '5000',
    sensitive: true,
    maxLength: 32,
    required: true,
  },
  invoiceRemark: {
    name: 'invoiceRemark',
    label: '发票备注',
    description: '开票申请的发票备注；未填写时为空字符串。',
    example: '定金',
    sensitive: true,
    maxLength: 500,
    required: false,
  },
  recipientName: {
    name: 'recipientName',
    label: '寄送姓名',
    description: '发票寄送收件人姓名。',
    example: '涂盈君',
    sensitive: true,
    maxLength: 128,
    required: true,
  },
  recipientPhone: {
    name: 'recipientPhone',
    label: '寄送电话',
    description: '发票寄送收件人电话，可能包含分机号。',
    example: '04-27016198 #27',
    sensitive: true,
    maxLength: 128,
    required: true,
  },
  recipientAddress: {
    name: 'recipientAddress',
    label: '寄送地址',
    description: '发票寄送收件地址。',
    example: '407台中市西屯區黎明路三段348號10F',
    sensitive: true,
    maxLength: 500,
    required: true,
  },
  invoiceReviewUrl: {
    name: 'invoiceReviewUrl',
    label: '审核页链接',
    description: '财务侧开票审核独立页地址；站内哈希路由，已包含申请单 ID。',
    example: 'https://dms.example.com/#/qs-finance/invoices/approval/8a4b1c2d-3e4f-4a5b-8c6d-7e8f9012a3b4',
    sensitive: false,
    maxLength: 512,
    required: true,
  },
  partNumbers: {
    name: 'partNumbers',
    label: '到仓货件',
    description: '本次到仓的货件号，按数字升序格式化为 01、02。',
    example: '01、02',
    sensitive: false,
    maxLength: 128,
    required: true,
  },
  receivedPartCount: {
    name: 'receivedPartCount',
    label: '到仓件数',
    description: '本次到仓的货件数量。',
    example: '2',
    sensitive: false,
    maxLength: 16,
    required: true,
  },
  receivedAt: {
    name: 'receivedAt',
    label: '到仓时间',
    description: '按 Asia/Shanghai 时区格式化的到仓时间。',
    example: '2026-11-09 14:30',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  batchNo: {
    name: 'batchNo',
    label: '对账批次号',
    description: '顺联航对账批次编号。',
    example: 'DZ/20261109-0001',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  slhBillNo: {
    name: 'slhBillNo',
    label: '账单号',
    description: '顺联航账单编号。',
    example: 'SLH-202611-0001',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  memberCount: {
    name: 'memberCount',
    label: '明细行数',
    description: '对账批次的成员明细行数。',
    example: '12',
    sensitive: false,
    maxLength: 16,
    required: true,
  },
  reconciledMemberCount: {
    name: 'reconciledMemberCount',
    label: '已核对行数',
    description: '已完成核对的成员行数，完成时等于明细行数。',
    example: '12',
    sensitive: false,
    maxLength: 16,
    required: true,
  },
  settlementTotalCny: {
    name: 'settlementTotalCny',
    label: '结算金额',
    description: '结算金额合计，单位 CNY。',
    example: '12,345.67',
    sensitive: true,
    maxLength: 32,
    required: true,
  },
  fundPostingCount: {
    name: 'fundPostingCount',
    label: '资金批次数',
    description: '对账完成后生成的资金入账批次数。',
    example: '3',
    sensitive: false,
    maxLength: 16,
    required: true,
  },
  collectionNo: {
    name: 'collectionNo',
    label: '收款申请号',
    description: '销售收款申请编号。',
    example: 'SK/20261110-0001',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  paymentType: {
    name: 'paymentType',
    label: '收款类型',
    description: '收款申请对应的款项类型。',
    example: '定金',
    sensitive: false,
    maxLength: 32,
    required: true,
  },
  reason: {
    name: 'reason',
    label: '原因',
    description: '驳回、退回、取消或释放时填写的原因。',
    example: '信息不完整，请补充凭证',
    sensitive: true,
    maxLength: 500,
    required: true,
  },
  amount: {
    name: 'amount',
    label: '金额',
    description: '业务单据金额，已按业务口径格式化。',
    example: '1,234.56',
    sensitive: true,
    maxLength: 32,
    required: true,
  },
  withdrawalNo: {
    name: 'withdrawalNo',
    label: '提现单号',
    description: '提现申请编号。',
    example: 'TX/20261110-0001',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  reviewUrl: {
    name: 'reviewUrl',
    label: '审批链接',
    description: '财务处理提款申请的 DMS 页面地址；站内哈希路由，已包含申请 ID。',
    example: 'https://dms.example.com/#/qs-finance/fund-accounts/withdrawal-approvals/5f0c2d8e-8d0f-4f0e-9a7a-0f1b2c3d4e5f',
    sensitive: false,
    maxLength: 512,
    required: true,
  },
  rechargeUrl: {
    name: 'rechargeUrl',
    label: '充值申请链接',
    description: '财务侧广告充值详情页地址；站内哈希路由，已包含申请 ID，可直接补付款码或付款。',
    example: 'https://dms.example.com/#/qs-finance/realtime-payments/advertising-recharges/5f0c2d8e-8d0f-4f0e-9a7a-0f1b2c3d4e5f',
    sensitive: false,
    maxLength: 512,
    required: true,
  },
  applicantName: {
    name: 'applicantName',
    label: '申请人',
    description: '发起申请的员工姓名。',
    example: '张三',
    sensitive: true,
    maxLength: 128,
    required: true,
  },
  renewalUrl: {
    name: 'renewalUrl',
    label: '续费申请链接',
    description: '财务侧静态续费详情页地址；站内哈希路由，已包含申请 ID，可直接补收款码或付款。',
    example: 'https://dms.example.com/#/qs-finance/realtime-payments/proxy-node-renewals/5f0c2d8e-8d0f-4f0e-9a7a-0f1b2c3d4e5f',
    sensitive: false,
    maxLength: 512,
    required: true,
  },
  nodeHost: {
    name: 'nodeHost',
    label: '节点地址',
    description: '静态节点连接地址（不含端口与凭据）。',
    example: '203.0.113.10',
    sensitive: false,
    maxLength: 255,
    required: true,
  },
  nodePort: {
    name: 'nodePort',
    label: '节点端口',
    description: '静态节点连接端口。',
    example: '45001',
    sensitive: false,
    maxLength: 16,
    required: true,
  },
  countryName: {
    name: 'countryName',
    label: '节点地区',
    description: '静态节点展示用地区名。',
    example: '中国台湾',
    sensitive: false,
    maxLength: 64,
    required: false,
  },
  nodeSource: {
    name: 'nodeSource',
    label: '节点来源',
    description: '静态节点来源：IPFoxy 或手动维护。',
    example: 'IPFoxy',
    sensitive: false,
    maxLength: 32,
    required: true,
  },
  renewalNo: {
    name: 'renewalNo',
    label: '续费申请号',
    description: '静态节点续费申请编号。',
    example: 'SP/20261217-0001',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  renewalCostCny: {
    name: 'renewalCostCny',
    label: '续费花费金额',
    description: '财务回填的实际续费花费金额（人民币）。',
    example: '120.00',
    sensitive: true,
    maxLength: 32,
    required: true,
  },
  submitterName: {
    name: 'submitterName',
    label: '提交人',
    description: '表外收款申请的实际提交人姓名；可能由财务或管理员代提交。',
    example: '王五',
    sensitive: false,
    maxLength: 128,
    required: true,
  },
  cancelledByName: {
    name: 'cancelledByName',
    label: '取消人',
    description: '取消表外收款申请的员工姓名。',
    example: '赵六',
    sensitive: false,
    maxLength: 128,
    required: true,
  },
  fromStatus: {
    name: 'fromStatus',
    label: '取消前状态',
    description: '申请被取消前所处的环节：待发群或待确认。',
    example: '待确认',
    sensitive: false,
    maxLength: 16,
    required: true,
  },
  issuerName: {
    name: 'issuerName',
    label: '业务员',
    description: '销售单出单员工的展示名。',
    example: '李四',
    sensitive: false,
    maxLength: 128,
    required: false,
  },
  customerFbName: {
    name: 'customerFbName',
    label: '客户FB名称',
    description: '销售单客户 Facebook 名称；未填写时为空字符串。',
    example: 'Wang Xiao Ming',
    sensitive: false,
    maxLength: 128,
    required: false,
  },
  customerLineName: {
    name: 'customerLineName',
    label: '客户LINE名称',
    description: '销售单客户 LINE 名称；未填写时为空字符串。',
    example: 'wangxm',
    sensitive: false,
    maxLength: 128,
    required: false,
  },
  salesProducts: {
    name: 'salesProducts',
    label: '销售产品',
    description: '销售单产品名块，只取产品原名（不读个人别名与产品默认别名）：目录行按产品聚合数量，大于 1 时附 ×数量，自定义行独立，用 + 连接，不含补差价。',
    example: '木桌×2+椅子',
    sensitive: false,
    // 与 shipping-mark-label 的别名块预算一致；业务侧已按 438 整项截断。
    maxLength: 438,
    required: false,
  },
  requestCount: {
    name: 'requestCount',
    label: '待付款笔数',
    description: '当日待付款的提报或申请数量。',
    example: '6',
    sensitive: false,
    maxLength: 16,
    required: true,
  },
  totalAmountCny: {
    name: 'totalAmountCny',
    label: '合计金额',
    description: '当日待付款金额合计，单位 CNY。',
    example: '12,345.67',
    sensitive: true,
    maxLength: 32,
    required: true,
  },
  orderCount: {
    name: 'orderCount',
    label: '待付款单数',
    description: '当日存在未付清款项的采购单数量。',
    example: '4',
    sensitive: false,
    maxLength: 16,
    required: true,
  },
  totalDueAmountCny: {
    name: 'totalDueAmountCny',
    label: '待付金额',
    description: '当日采购单未付金额合计，单位 CNY。',
    example: '56,789.00',
    sensitive: true,
    maxLength: 32,
    required: true,
  },
  appointmentNo: {
    name: 'appointmentNo',
    label: '看机预约号',
    description: '看机预约编号。',
    example: 'MV/20261110-0001',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  appointmentDate: {
    name: 'appointmentDate',
    label: '预约日期',
    description: '看机预约日期，按 Asia/Shanghai 格式化为 MM/DD。',
    example: '11/30',
    sensitive: false,
    maxLength: 32,
    required: true,
  },
  previousAppointmentTime: {
    name: 'previousAppointmentTime',
    label: '原预约时间',
    description: '改期前的预约时间，格式为「MM/DD + 时段 + 小时」，小时使用繁体「點」。',
    example: '11/30 上午 11點',
    sensitive: false,
    maxLength: 64,
    required: false,
  },
  appointmentTime: {
    name: 'appointmentTime',
    label: '预约时间点',
    description: '看机预约的日期、时段与小时，格式为「MM/DD + 时段 + 小时」，小时使用繁体「點」；改期事件中表示新时间。',
    example: '11/30 上午 11點',
    sensitive: false,
    maxLength: 64,
    required: false,
  },
  period: {
    name: 'period',
    label: '预约时段',
    description: '上午或下午。',
    example: '上午',
    sensitive: false,
    maxLength: 16,
    required: true,
  },
  hour: {
    name: 'hour',
    label: '预约小时',
    description: '预约的具体小时，已格式化为繁体「11點」；未知时为空。',
    example: '11點',
    sensitive: false,
    maxLength: 8,
    required: false,
  },
  site: {
    name: 'site',
    label: '看机地点',
    description: '看机预约的地点。',
    example: '新北林口',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  machineType: {
    name: 'machineType',
    label: '看机机型',
    description: '客户预约查看的机型。',
    example: '微耕机',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  contactPerson: {
    name: 'contactPerson',
    label: '业务对接人',
    description: '负责跟进该预约的内部员工。',
    example: '李四',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  feedback: {
    name: 'feedback',
    label: '反馈内容',
    description: '客户看机后的反馈正文。',
    example: '客户到场试机，倾向年底下单。',
    sensitive: false,
    maxLength: 500,
    required: true,
  },
  nodeLabel: {
    name: 'nodeLabel',
    label: '节点名称',
    description: '静态节点的可读名称或地址。',
    example: 'TW-01',
    sensitive: false,
    maxLength: 128,
    required: true,
  },
  host: {
    name: 'host',
    label: '节点地址',
    description: '静态节点主机地址。',
    example: '203.0.113.10',
    sensitive: false,
    maxLength: 255,
    required: true,
  },
  expiresAt: {
    name: 'expiresAt',
    label: '到期时间',
    description: '静态节点到期时间，按 Asia/Shanghai 格式化。',
    example: '2026-11-17 09:00',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  daysRemaining: {
    name: 'daysRemaining',
    label: '剩余天数',
    description: '距离到期还有多少天。',
    example: '1',
    sensitive: false,
    maxLength: 8,
    required: true,
  },
  assignedUserName: {
    name: 'assignedUserName',
    label: '绑定员工',
    description: '静态节点当前绑定的员工姓名。',
    example: '王五',
    sensitive: false,
    maxLength: 128,
    required: false,
  },
  rechargeNo: {
    name: 'rechargeNo',
    label: '充值申请号',
    description: '广告账户充值申请编号。',
    example: 'AD/20261110-0001',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  accountType: {
    name: 'accountType',
    label: '账户类型',
    description: '广告账户是个人户还是非个人户。',
    example: '个人户',
    sensitive: false,
    maxLength: 32,
    required: true,
  },
  adAccountName: {
    name: 'adAccountName',
    label: '广告账户名称',
    description: '广告账户的显示名称。',
    example: '千树广告户',
    sensitive: true,
    maxLength: 128,
    required: true,
  },
  rechargeAmount: {
    name: 'rechargeAmount',
    label: '充值金额',
    description: '申请的广告充值金额。',
    example: '1,000.00',
    sensitive: true,
    maxLength: 32,
    required: true,
  },
  rechargeCurrency: {
    name: 'rechargeCurrency',
    label: '充值币种',
    description: '广告充值金额的币种。',
    example: 'USD',
    sensitive: false,
    maxLength: 16,
    required: true,
  },
  paymentAmountCny: {
    name: 'paymentAmountCny',
    label: '实付金额',
    description: '财务实际支付的人民币金额。',
    example: '7,200.00',
    sensitive: true,
    maxLength: 32,
    required: true,
  },
  expenseNo: {
    name: 'expenseNo',
    label: '运营杂费单号',
    description: '运营杂费编号，来自编号规则签发结果。',
    example: 'MISC/20261217-0001',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  categoryName: {
    name: 'categoryName',
    label: '杂费类别',
    description: '运营杂费的类别显示名称，如广告开户、房租物业。',
    example: '广告开户',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  settlementModeName: {
    name: 'settlementModeName',
    label: '结算方式',
    description: '运营杂费的结算方式显示名称：用户与公司按比例、公司全担或用户全担。',
    example: '用户与公司按比例',
    sensitive: false,
    maxLength: 32,
    required: true,
  },
  expenseRemark: {
    name: 'expenseRemark',
    label: '运营杂费备注',
    description: '运营杂费备注；未填写时为空字符串。',
    example: '12 月办公室宽带费用',
    sensitive: true,
    maxLength: 500,
    required: false,
  },
  detailUrl: {
    name: 'detailUrl',
    label: '详情链接',
    description: '财务侧运营杂费详情页地址；站内哈希路由，已包含记录 ID。',
    example: 'https://dms.example.com/#/qs-finance/realtime-payments/operating-misc-expenses/5f0c2d8e-8d0f-4f0e-9a7a-0f1b2c3d4e5f',
    sensitive: false,
    maxLength: 512,
    required: true,
  },
  occurredAt: {
    name: 'occurredAt',
    label: '发生时间',
    description: '业务动作发生时间，按 Asia/Shanghai 格式化。',
    example: '2026-11-10 14:30',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  shipmentNo: {
    name: 'shipmentNo',
    label: '货件号',
    description: '采购货件编号。',
    example: 'SJ/20261110-0001',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  salesOrderNo: {
    name: 'salesOrderNo',
    label: '销售单号',
    description: '货件当前归属的销售订单编号。',
    example: 'SO/20261110-0001',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  storageRecordId: {
    name: 'storageRecordId',
    label: '寄仓记录 ID',
    description: '寄仓记录 UUID，用于站内跳转。',
    example: '5f0c2d8e-8d0f-4f0e-9a7a-0f1b2c3d4e5f',
    sensitive: false,
    maxLength: 64,
    required: true,
  },
  containerChanges: {
    name: 'containerChanges',
    label: '装柜修改信息',
    description: '调货申请涉及的装柜收件人和代收货款修改说明，按柜次与唛头分组的整段文本；没有修改时为空字符串。',
    example: '‼️【收件人信息修改】\n柜次：0814柜\n唛头：H-081426\n\n客户姓名改为：曾旭昇\n客户电话改为：0922000000\n收件地址改为：台湾花蓮縣光復鄉東富村東富路18巷20號\n\n‼️【代收款修改】\n柜次：0814柜\n唛头：H-081426\n\n原代收：NT$ 135000\n新代收改为：NT$ 120000',
    sensitive: true,
    maxLength: 1_500,
    required: false,
  },
  shipmentNos: {
    name: 'shipmentNos',
    label: '货件号列表',
    description: '本次释放到寄仓池的货件编号，以顿号连接。',
    example: 'SJ-01、SJ-02',
    sensitive: false,
    maxLength: 512,
    required: true,
  },
  releaseCount: {
    name: 'releaseCount',
    label: '释放件数',
    description: '本次释放到寄仓池的货件数量。',
    example: '2',
    sensitive: false,
    maxLength: 16,
    required: true,
  },
  locationScope: {
    name: 'locationScope',
    label: '仓库范围',
    description: '内地仓或海外仓。',
    example: '内地',
    sensitive: false,
    maxLength: 32,
    required: true,
  },
  originSalesOrderNo: {
    name: 'originSalesOrderNo',
    label: '原销售单号',
    description: '货件原归属的销售订单编号。',
    example: 'SO/20261110-0001',
    sensitive: false,
    maxLength: 64,
    required: false,
  },
  settleAmountCny: {
    name: 'settleAmountCny',
    label: '结算金额',
    description: '开票结算入账的人民币金额。',
    example: '2,345.67',
    sensitive: true,
    maxLength: 32,
    required: true,
  },
  paymentMethod: {
    name: 'paymentMethod',
    label: '收款方式',
    description: '收款申请记录的收款方式显示名，例如银行转账、现金。',
    example: '银行转账',
    sensitive: false,
    maxLength: 128,
    required: false,
  },
  remark: {
    name: 'remark',
    label: '备注',
    description: '业务单据的备注或摘要。',
    example: '客户要求分两笔到账',
    sensitive: true,
    maxLength: 500,
    required: false,
  },
  customerPhone: {
    name: 'customerPhone',
    label: '客户电话',
    description: '客户联系电话；无值时为空字符串。',
    example: '0912345678',
    sensitive: true,
    maxLength: 64,
    required: false,
  },
  agreedTotalAmount: {
    name: 'agreedTotalAmount',
    label: '约定总额',
    description: '销售订单的约定总金额，已按业务口径格式化。',
    example: '12,345.00',
    sensitive: true,
    maxLength: 32,
    required: false,
  },
  orderStatus: {
    name: 'orderStatus',
    label: '订单状态',
    description: '订单状态的显示文案；不会下发枚举原值。',
    example: '已确认',
    sensitive: false,
    maxLength: 32,
    required: false,
  },
  paymentStatus: {
    name: 'paymentStatus',
    label: '付款状态',
    description: '订单付款状态的显示文案；不会下发枚举原值。',
    example: '部分付款',
    sensitive: false,
    maxLength: 32,
    required: false,
  },
  fulfillmentStatus: {
    name: 'fulfillmentStatus',
    label: '履约状态',
    description: '订单履约状态的显示文案；不会下发枚举原值。',
    example: '海运中',
    sensitive: false,
    maxLength: 32,
    required: false,
  },
  shippingMark: {
    name: 'shippingMark',
    label: '唛头',
    description: '采购单或货件的唛头文本。',
    example: 'QT-20261112-01',
    sensitive: false,
    maxLength: 2_000,
    required: false,
  },
  productLines: {
    name: 'productLines',
    label: '采购产品明细',
    description: '按采购行拼装的多行明细块，含产品名、数量、单价、小计和行备注。',
    example: '产品名：木桌*1\n金额小计：100.00*1=100.00',
    sensitive: false,
    maxLength: 1_500,
    required: false,
  },
  partMarks: {
    name: 'partMarks',
    label: '货件与唛头',
    description: '按货件拼装的多行文本块，含货件产品与唛头，块间空一行。',
    example: '货件-01：木桌\n唛头：【TEST/0001】木桌（李华-赖文寿）',
    sensitive: false,
    maxLength: 1_500,
    required: false,
  },
  depositAmount: {
    name: 'depositAmount',
    label: '约定订金',
    description: '采购单约定订金，两位小数。',
    example: '30.00',
    sensitive: true,
    maxLength: 32,
    required: false,
  },
  balanceAmount: {
    name: 'balanceAmount',
    label: '约定尾款',
    description: '采购单约定尾款，两位小数。',
    example: '130.00',
    sensitive: true,
    maxLength: 32,
    required: false,
  },
  orderRemark: {
    name: 'orderRemark',
    label: '采购备注段',
    description: '含贴标提示与自定义采购备注的整段文本，前置两个换行以便模板直接拼接。',
    example: '\n\n采购备注：请将上述货件唛头贴到对应的包装箱 / 货物上',
    sensitive: false,
    maxLength: 1_500,
    required: false,
  },
  orderDate: {
    name: 'orderDate',
    label: '下单日期',
    description: '单据的下单日期（采购单/销售单），按 Asia/Shanghai 格式化。',
    example: '2026-11-12',
    sensitive: false,
    maxLength: 32,
    required: false,
  },
  completedAt: {
    name: 'completedAt',
    label: '完成时间',
    description: '业务动作完成时间，按 Asia/Shanghai 格式化。',
    example: '2026-11-12 14:30',
    sensitive: false,
    maxLength: 64,
    required: false,
  },
  adAccountNo: {
    name: 'adAccountNo',
    label: '广告账户编号',
    description: '广告账户的业务编号。',
    example: '1550628950152083',
    sensitive: false,
    maxLength: 128,
    required: false,
  },
  status: {
    name: 'status',
    label: '业务状态',
    description: '当前业务状态的显示文案；不会下发枚举原值。',
    example: '待付款',
    sensitive: false,
    maxLength: 32,
    required: false,
  },
  paidAt: {
    name: 'paidAt',
    label: '付款时间',
    description: '财务实际付款时间，按 Asia/Shanghai 格式化。',
    example: '2026-11-12 14:30',
    sensitive: false,
    maxLength: 64,
    required: false,
  },
  originCustomerName: {
    name: 'originCustomerName',
    label: '原单客户',
    description: '货件原归属销售单的客户名称。',
    example: '张三',
    sensitive: true,
    maxLength: 128,
    required: false,
  },
  warehouseLabel: {
    name: 'warehouseLabel',
    label: '仓库',
    description: '寄仓记录的仓库显示名称。',
    example: '新北林口仓',
    sensitive: false,
    maxLength: 128,
    required: false,
  },
  availableBalance: {
    name: 'availableBalance',
    label: '可用余额',
    description: '广告账户可用余额（USD），按花费上限减已花费金额与封户取款金额计算。',
    example: '78.42',
    sensitive: true,
    maxLength: 32,
    required: true,
  },
  balanceThreshold: {
    name: 'balanceThreshold',
    label: '预警阈值',
    description: '触发广告户余额预警的可用余额阈值（USD）。',
    example: '30.00',
    sensitive: false,
    maxLength: 32,
    required: true,
  },
  sevenDayAverage: {
    name: 'sevenDayAverage',
    label: '7 天日均消耗',
    description: '广告账户最近 7 个完整自然日的日均消耗（USD）。',
    example: '2.94',
    sensitive: true,
    maxLength: 32,
    required: true,
  },
  expectedDays: {
    name: 'expectedDays',
    label: '预计可用天数',
    description: '按可用余额与日均消耗估算的剩余可用天数；无法估算时为「—」。',
    example: '26',
    sensitive: false,
    maxLength: 16,
    required: true,
  },
  companyName: {
    name: 'companyName',
    label: '开户主体',
    description: '广告账户所属的开户主体（营业执照名称）。',
    example: '聊城千树文化传媒有限公司',
    sensitive: false,
    maxLength: 255,
    required: true,
  },
})

/**
 * 同名变量在不同业务域可能表示不同单据。变量名保持不变以兼容已有模板，
 * 只在管理端展示时按事件域覆盖文案；模板渲染仍以模板自身的白名单为准。
 */
const NOTIFICATION_DOMAIN_VARIABLE_OVERRIDES: Readonly<Partial<Record<NotificationDomain, Readonly<Record<string, Partial<NotificationVariableDefinition>>>>>> = Object.freeze({
  sales: Object.freeze({
    orderNo: Object.freeze({
      label: '销售单号',
      description: '销售订单编号，来自编号规则签发结果。',
      example: 'SO/20261112-0001',
    }),
    orderId: Object.freeze({
      label: '销售订单 ID',
      description: '销售订单 UUID，用于站内详情跳转链接。',
      example: '5f0c2d8e-8d0f-4f0e-9a7a-0f1b2c3d4e5f',
    }),
    salesOrderNo: Object.freeze({
      label: '销售单号',
      description: '销售订单编号，来自编号规则签发结果。',
      example: 'SO/20261112-0001',
    }),
    receivedAt: Object.freeze({
      label: '收款时间',
      description: '收款实际到账时间，按 Asia/Shanghai 格式化。',
      example: '2026-11-12 14:30',
    }),
  }),
  purchase: Object.freeze({
    paymentType: Object.freeze({
      label: '付款类型',
      description: '本次采购付款的阶段类型：定金、尾款或其他。',
      example: '定金',
    }),
  }),
  invoice: Object.freeze({
    invoiceNo: Object.freeze({
      label: '开票申请编号',
      description: '开票申请编号，来自编号规则签发结果。',
      example: 'INV/20261218-0180',
    }),
    buyerName: Object.freeze({
      label: '抬头',
      description: '开票申请的抬头名称。',
      example: '實毅營造股份有限公司',
    }),
    totalAmount: Object.freeze({
      label: '总计',
      description: '开票申请的含税总计（整数台币）。',
      example: '105000',
    }),
  }),
  finance: Object.freeze({
    amount: Object.freeze({
      description: '当前事件对应的业务金额：提现、调账或冲账金额。',
    }),
  }),
  operations: Object.freeze({
    remark: Object.freeze({
      label: '备注',
      description: '看机预约备注；未填写时为空字符串。',
      example: '客户想现场试机两台',
      sensitive: false,
      maxLength: 100,
    }),
    totalAmountCny: Object.freeze({
      label: '结算金额',
      description: '运营杂费整笔结算金额（人民币，两位小数）。',
      example: '1,200.00',
    }),
  }),
})

export function notificationEventVariableDefinitions(eventType: string): readonly NotificationVariableDefinition[] | null {
  const names = notificationEventVariables(eventType)
  if (names === null) {
    return null
  }
  const domain = NOTIFICATION_EVENT_DOMAIN[eventType as NotificationEventType]
  return names.flatMap(name => {
    const definition = NOTIFICATION_VARIABLE_DEFINITIONS[name]
    if (definition === undefined) {
      return []
    }
    const override = domain === undefined ? undefined : NOTIFICATION_DOMAIN_VARIABLE_OVERRIDES[domain]?.[name]
    return [override === undefined ? definition : { ...definition, ...override }]
  })
}

export type NotificationTarget =
  | { readonly kind: 'USERS', readonly userIds: readonly string[] }
  | { readonly kind: 'ROLE', readonly roleCodes: readonly string[] }
  | { readonly kind: 'PERMISSION', readonly permissionCode: string }

export interface SystemNotificationPublishCommand {
  readonly eventType: NotificationEventType
  readonly source: { readonly type: string, readonly id: string }
  readonly target: NotificationTarget
  readonly variables: Readonly<Record<string, string | number | null>>
  /**
   * 业务附件（一期仅图片）。这里只接收资产 ID：媒体是否可用、事件渠道内容是否允许、
   * 数量上限都在发布事务内统一裁决，业务模块不感知渠道与投递细节。
   */
  readonly media?: readonly NotificationMediaInput[]
  readonly dedupeKey?: string
  /** 可选兜底；事件渠道配置存在时以配置的 TTL/静默为准。 */
  readonly priority?: NotificationPriority
  readonly expiresAt?: string
  readonly channels?: readonly NotificationChannel[]
  readonly requestedByUserId?: string
}

export interface SystemNotificationPublishOptions {
  readonly transaction?: Prisma.TransactionClient
  readonly now?: Date
}

export type NotificationSkipReason =
  | 'NOT_BOUND'
  | 'NOT_VERIFIED'
  | 'NOT_IN_APP_SCOPE'
  | 'USER_DISABLED'
  | 'USER_MUTED'
  | 'NO_RECIPIENT'
  | 'TARGET_DISABLED'
  | 'CHANNEL_DISABLED'
  | 'CHANNEL_NOT_CONFIGURED'
  | 'APP_DISABLED'
  | 'APP_NOT_CONFIGURED'
  | 'TEXT_TOO_LONG'
  | 'QUIET_HOURS_EXPIRED'
  | 'CONTENT_NOT_CONFIGURED'
  | 'MESSAGE_KIND_NOT_IMPLEMENTED'

export type NotificationPublishWarningCode =
  | 'EVENT_NOT_CONFIGURED'
  | 'CHANNEL_NOT_CONFIGURED'
  | 'TEMPLATE_NOT_FOUND'
  | 'TEMPLATE_VARIABLE_MISSING'
  | 'SENSITIVE_VARIABLE_MASKED'
  | 'NO_RECIPIENT'
  | 'PRIMARY_TARGET_EMPTY'
  | 'USER_MUTED'
  | 'DUPLICATE_IGNORED'
  | 'MEDIA_ATTACHMENT_BLOCKED'
  | 'TEXT_TOO_LONG'
  | 'CONTENT_NOT_CONFIGURED'
  | 'CONTENT_RENDER_FAILED'
  | 'MESSAGE_KIND_NOT_IMPLEMENTED'
  | 'MPNEWS_METADATA_TRUNCATED'
  | 'MPNEWS_INLINE_MEDIA_SKIPPED'
  | 'FILE_MEDIA_SKIPPED'

export interface SystemNotificationPublishChannelResult {
  readonly channel: NotificationChannel
  readonly status: 'CREATED' | 'PENDING' | 'SKIPPED'
  readonly recipientCount: number
  readonly skippedCount: number
  readonly skipReason?: NotificationSkipReason
}

export interface SystemNotificationPublishResult {
  readonly notificationId: string
  readonly duplicated: boolean
  readonly channels: readonly SystemNotificationPublishChannelResult[]
  readonly warnings: readonly { readonly code: NotificationPublishWarningCode, readonly message: string }[]
}

export const MAX_NOTIFICATION_TTL_SECONDS = 7 * 24 * 60 * 60
export const DEFAULT_NOTIFICATION_TTL_SECONDS = 24 * 60 * 60
export const MAX_NOTIFICATION_TEMPLATE_LENGTH = 2_000
export const MAX_NOTIFICATION_VARIABLES = 20
/** 单变量上限；采购明细与货件多行块需要整段下发，正文长度仍受模板 2000 字限制。 */
export const MAX_NOTIFICATION_VARIABLE_LENGTH = 1_500
export const MAX_NOTIFICATION_DEDUPE_KEY_LENGTH = 200
/** 追加收件人与群机器人 @ 名单的单次上限，避免一次通知展开出不可控的人数。 */
export const MAX_NOTIFICATION_EXTRA_RECIPIENTS = 50
/** 非 UUID 输入不能进 SQL：PostgreSQL 会以 22P02 中止整个业务事务。 */
export const NOTIFICATION_USER_ID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/u

export function notificationDomainOf(eventType: string): NotificationDomain | null {
  return Object.prototype.hasOwnProperty.call(NOTIFICATION_EVENT_DOMAIN, eventType)
    ? NOTIFICATION_EVENT_DOMAIN[eventType as NotificationEventType]
    : null
}
