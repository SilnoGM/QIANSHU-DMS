import type { Prisma } from '../../generated/prisma/client'

/**
 * 当前系统真正实现的媒体领域引用表。
 *
 * 该常量同时被 contract test 与数据库 Trigger 测试校验。未来增加订单、采购或仓库媒体关联表时，
 * 必须在同一交付中扩展这里和数据库 Trigger，不能让新引用绕过回收保护。
 */
export const MEDIA_ASSET_REFERENCE_TABLES = Object.freeze([
  'product_media',
  'sales_order_documents',
  'purchase_order_documents',
  'sales_receipt_requests',
  'purchase_order_image_drafts',
  'packaging_cost_requests',
  'payment_recipient_accounts',
  'purchase_order_payments',
  'container_batches',
  'slh_bills',
  'invoice_requests',
  'fund_withdrawal_requests',
  'user_profiles',
  'technician_contacts',
  'machine_viewing_photos',
  'community_post_images',
  'advertising_recharge_requests',
  'proxy_node_renewal_requests',
  'operating_misc_expenses',
  'notification_media',
  'notification_event_channel_message_media',
  'notification_rendered_message_media',
] as const)

type MediaReferenceReader = Pick<
  Prisma.TransactionClient,
  'productMedia' | 'salesOrderDocument' | 'purchaseOrderDocument' | 'salesReceiptRequest' | 'purchaseOrderImageDraft' | 'packagingCostRequest' | 'paymentRecipientAccount' | 'purchaseOrderPayment' | 'containerBatch' | 'slhBill' | 'invoiceRequest' | 'fundWithdrawalRequest' | 'userProfile' | 'technicianContact' | 'machineViewingPhoto' | 'communityPostImage' | 'advertisingRechargeRequest' | 'proxyNodeRenewalRequest' | 'operatingMiscExpense' | 'notificationMedia' | 'notificationEventChannelMessageMedia' | 'notificationRenderedMessageMedia'
>

/**
 * 媒体基础设施只通过显式领域表判断引用，不使用多态 owner 或动态注册表。
 */
export class MediaAssetReferenceRepository {
  async hasActiveReferences(
    reader: MediaReferenceReader,
    assetId: string,
  ): Promise<boolean> {
    const productReference = await reader.productMedia.findFirst({
      where: {
        detachedAt: null,
        mediaAssetId: assetId,
      },
      select: { id: true },
    })
    if (productReference !== null) return true

    const salesOrderReference = await reader.salesOrderDocument.findFirst({
      where: {
        detachedAt: null,
        mediaAssetId: assetId,
      },
      select: { id: true },
    })
    if (salesOrderReference !== null) return true

    const purchaseOrderReference = await reader.purchaseOrderDocument.findFirst({
      where: {
        detachedAt: null,
        mediaAssetId: assetId,
      },
      select: { id: true },
    })
    if (purchaseOrderReference !== null) return true

    // 驳回也必须保留原始收款证据，不能按审核状态排除引用。
    const receiptReference = await reader.salesReceiptRequest.findFirst({
      where: { voucherMediaAssetId: assetId },
      select: { id: true },
    })
    if (receiptReference !== null) return true
    const imageDraftReference = await reader.purchaseOrderImageDraft.findFirst({
      where: { mediaAssetId: assetId, invalidatedAt: null, archivedAt: null },
      select: { id: true },
    })
    if (imageDraftReference !== null) return true
    const packagingReference = await reader.packagingCostRequest.findFirst({
      where: { OR: [{ packagingImageMediaAssetId: assetId }, { quotationImageMediaAssetId: assetId }, { paymentVoucherMediaAssetId: assetId }, { recipientQrMediaAssetId: assetId }] },
      select: { id: true },
    })
    if (packagingReference !== null) return true
    // 停用的收款配置仍保留；换码之后，历史付款快照单独持有当时的二维码。
    const recipientReference = await reader.paymentRecipientAccount.findFirst({ where: { qrMediaAssetId: assetId }, select: { id: true } })
    if (recipientReference !== null) return true
    if (await reader.purchaseOrderPayment.findFirst({ where: { recipientQrMediaAssetId: assetId }, select: { id: true } }) !== null) return true
    // 柜次的来源文件是核对依据，即使还没有明细也不能被回收。
    if (await reader.containerBatch.findFirst({ where: { sourceFileId: assetId }, select: { id: true } }) !== null) return true
    // 发票照片是结算成本与票面核对唯一的证据，单据不可删，照片同样不可回收（含取消后保留的单据）。
    if (await reader.invoiceRequest.findFirst({ where: { documentMediaAssetId: assetId }, select: { id: true } }) !== null) return true
    // 提款付款截图是财务付款事实的证据，申请单不可删，截图同样不可回收。
    if (await reader.fundWithdrawalRequest.findFirst({ where: { paymentProofMediaAssetId: assetId }, select: { id: true } }) !== null) return true
    // 本人头像被资料引用期间不能被回收；换头像后由 Profile 事务主动置为 TRASHED。
    if (await reader.userProfile.findFirst({ where: { avatarMediaAssetId: assetId }, select: { userId: true } }) !== null) return true
    // 师傅名片/GoogleMap 截图被名录引用期间不能被回收。
    if (await reader.technicianContact.findFirst({ where: { profileImageMediaAssetId: assetId }, select: { id: true } }) !== null) return true
    // 广告充值的收款二维码与付款截图是申请与付款事实的证据，申请单不可删除，图片同样不可回收。
    if (await reader.advertisingRechargeRequest.findFirst({
      where: { OR: [{ paymentQrMediaAssetId: assetId }, { paymentProofMediaAssetId: assetId }] },
      select: { id: true },
    }) !== null) return true
    // 通知附件在保留期内仍需可被上游拉取；被替换的业务图片不能因「业务已解绑」提前回收。
    if (await reader.notificationMedia.findFirst({ where: { mediaAssetId: assetId }, select: { id: true } }) !== null) return true
    // mpnews 封面/正文图片属于事件渠道内容配置，配置存在期间必须保留资产。
    if (await reader.notificationEventChannelMessageMedia.findFirst({ where: { mediaAssetId: assetId }, select: { id: true } }) !== null) return true
    // 发布时动态解析进正文的业务图片必须随通知快照保留，重试与记录回看都依赖它。
    if (await reader.notificationRenderedMessageMedia.findFirst({ where: { mediaAssetId: assetId }, select: { id: true } }) !== null) return true
    // 社群正文图片随帖子保留；删除帖子或移除图片时由业务事务主动回收。
    if (await reader.communityPostImage.findFirst({ where: { mediaAssetId: assetId }, select: { id: true } }) !== null) return true
    // 账单原件是外部凭证的唯一留痕；账单本身不可删，原件同样不可回收。
    if (await reader.slhBill.findFirst({ where: { sourceFileId: assetId }, select: { id: true } }) !== null) return true
    // 看机预约照片的源图与合成展示图都要随照片引用保留；切换开关替换展示图时由业务事务主动回收。
    if (await reader.machineViewingPhoto.findFirst({
      where: { OR: [{ sourceMediaAssetId: assetId }, { renderedMediaAssetId: assetId }] },
      select: { id: true },
    }) !== null) return true
    // 静态续费的收款码与付款截图是申请与付款事实的证据，申请单不可删除，图片同样不可回收。
    if (await reader.proxyNodeRenewalRequest.findFirst({
      where: { OR: [{ paymentQrMediaAssetId: assetId }, { paymentProofMediaAssetId: assetId }] },
      select: { id: true },
    }) !== null) return true
    // 运营杂费的付款截图是入账与付款事实的证据，记录不可删除，截图同样不可回收。
    return await reader.operatingMiscExpense.findFirst({
      where: { paymentProofMediaAssetId: assetId },
      select: { id: true },
    }) !== null
  }
}
