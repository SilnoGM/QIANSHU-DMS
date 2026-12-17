/**
 * 静态节点续费域只通过这些受控来源与 consumer 调用资金事务端口，客户端不得选择。
 * 业务类型复用既有的 NETWORK_IP_VPN_FEE（COST / DEBIT，按用户当前分成比例拆两腿），
 * 这里只新增来源与消费码，不改已发布规则与比例。
 */
export const PROXY_NODE_RENEWAL_FUND_SOURCE = 'PROXY_NODE_RENEWAL'
export const PROXY_NODE_RENEWAL_POSTING_TYPE = 'NETWORK_IP_VPN_FEE'
export const PROXY_NODE_RENEWAL_PAY_CONSUMER = 'PROXY_NODE_RENEWAL.PAY'
export const PROXY_NODE_RENEWAL_VOID_CONSUMER = 'PROXY_NODE_RENEWAL.VOID'
export const PROXY_NODE_RENEWAL_SUMMARY = '静态节点续费'
