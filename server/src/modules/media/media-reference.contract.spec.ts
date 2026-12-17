import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

import { MEDIA_ASSET_REFERENCE_TABLES } from './media-reference.repository'

const serverRoot = resolve(__dirname, '../../..')

function modelBlocks(schema: string): readonly string[] {
  return [...schema.matchAll(/model\s+\w+\s+\{[\s\S]*?\n\}/gu)]
    .map(match => match[0])
}

describe('media reference extension contract', () => {
  it('keeps every implemented active-reference model explicit in repository and Trigger', () => {
    const schema = readFileSync(resolve(serverRoot, 'prisma/schema.prisma'), 'utf8')
    const productMediaMigration = readFileSync(resolve(
      serverRoot,
      'prisma/migrations/20260813120000_media_asset_product_media_schema/migration.sql',
    ), 'utf8')
    const salesOrderMigration = readFileSync(resolve(
      serverRoot,
      'prisma/migrations/20260820120000_sales_order_domain/migration.sql',
    ), 'utf8')
    const purchaseOrderMigration = readFileSync(resolve(
      serverRoot,
      'prisma/migrations/20260827120000_purchase_order_domain/migration.sql',
    ), 'utf8')
    const purchaseOrderMediaReferenceMigration = readFileSync(resolve(
      serverRoot,
      'prisma/migrations/20260827130000_purchase_order_media_reference_extension/migration.sql',
    ), 'utf8')
    const notificationContentMediaMigration = readFileSync(resolve(
      serverRoot,
      'prisma/migrations/20261125140000_notification_content_media_and_cache/migration.sql',
    ), 'utf8')
    const notificationRenderedMessageMediaMigration = readFileSync(resolve(
      serverRoot,
      'prisma/migrations/20261126100000_notification_rendered_message_media/migration.sql',
    ), 'utf8')
    const technicianProfileImageMigration = readFileSync(resolve(
      serverRoot,
      'prisma/migrations/20261213110000_technician_profile_image/migration.sql',
    ), 'utf8')
    const communityPostImageMigration = readFileSync(resolve(
      serverRoot,
      'prisma/migrations/20261213160000_community_post_rich_content/migration.sql',
    ), 'utf8')
    const machineViewingPhotoMigration = readFileSync(resolve(
      serverRoot,
      'prisma/migrations/20261216120000_machine_viewing_remark_and_photos/migration.sql',
    ), 'utf8')
    const proxyNodeRenewalMigration = readFileSync(resolve(
      serverRoot,
      'prisma/migrations/20261217101000_proxy_node_renewal_schema/migration.sql',
    ), 'utf8')
    const operatingMiscExpenseMigration = readFileSync(resolve(
      serverRoot,
      'prisma/migrations/20261217111000_operating_misc_expense_schema/migration.sql',
    ), 'utf8')
    const migration = [
      technicianProfileImageMigration,
      communityPostImageMigration,
      machineViewingPhotoMigration,
      proxyNodeRenewalMigration,
      operatingMiscExpenseMigration,
      readFileSync(resolve(serverRoot, 'prisma/migrations/20261116120000_notification_media_attachments/migration.sql'), 'utf8'),
      notificationContentMediaMigration,
      notificationRenderedMessageMediaMigration,
      readFileSync(resolve(serverRoot, 'prisma/migrations/20261102160000_advertising_recharge/migration.sql'), 'utf8'),
      readFileSync(resolve(serverRoot, 'prisma/migrations/20261020140000_user_profile_avatar_media/migration.sql'), 'utf8'),
      readFileSync(resolve(serverRoot, 'prisma/migrations/20261017130000_fund_withdrawal_requests/migration.sql'), 'utf8'),
      readFileSync(resolve(serverRoot, 'prisma/migrations/20261014094000_invoice_request_media_reference/migration.sql'), 'utf8'),
      readFileSync(resolve(serverRoot, 'prisma/migrations/20260926130000_slh_bill_management/migration.sql'), 'utf8'),
      readFileSync(resolve(serverRoot, 'prisma/migrations/20260919091000_ocean_freight_access_media/migration.sql'), 'utf8'),
      readFileSync(resolve(serverRoot, 'prisma/migrations/20260917040739_supplier_payment_profiles/migration.sql'), 'utf8'),
      readFileSync(resolve(serverRoot, 'prisma/migrations/20260916030539_packaging_cost_requests/migration.sql'), 'utf8'),
      readFileSync(resolve(serverRoot, 'prisma/migrations/20260915040452_purchase_order_image_draft/migration.sql'), 'utf8'),
      readFileSync(resolve(serverRoot, 'prisma/migrations/20260908120100_sales_receipt_review_posting/migration.sql'), 'utf8'),
      productMediaMigration,
      salesOrderMigration,
      purchaseOrderMigration,
      purchaseOrderMediaReferenceMigration,
    ].join('\n')
    const referenceTables = modelBlocks(schema)
      // 通知附件没有 detachedAt 语义：它是保留期内的读取引用，因此在过滤里按表名显式列出。
      .filter(block => (/\bmediaAssetId\b/u.test(block) && (/\bdetachedAt\b/u.test(block) || /\binvalidatedAt\b/u.test(block))) || /\bvoucherMediaAssetId\b/u.test(block) || /\bpackagingImageMediaAssetId\b/u.test(block) || /\bqrMediaAssetId\b/u.test(block) || /\brecipientQrMediaAssetId\b/u.test(block) || /\bsourceFileId\b/u.test(block) || /\bdocumentMediaAssetId\b/u.test(block) || /\bpaymentProofMediaAssetId\b/u.test(block) || /\bavatarMediaAssetId\b/u.test(block) || /\bprofileImageMediaAssetId\b/u.test(block) || /@@map\("notification_media"\)/u.test(block) || /@@map\("notification_event_channel_message_media"\)/u.test(block) || /@@map\("notification_rendered_message_media"\)/u.test(block) || /@@map\("community_post_images"\)/u.test(block) || /@@map\("machine_viewing_photos"\)/u.test(block))
      .map((block) => block.match(/@@map\("([^"]+)"\)/u)?.[1])
      .filter((value): value is string => value !== undefined)
      .sort()

    expect(referenceTables).toEqual([...MEDIA_ASSET_REFERENCE_TABLES].sort())
    for (const table of MEDIA_ASSET_REFERENCE_TABLES) {
      if (table === 'container_batches' || table === 'slh_bills') {
        expect(migration).toContain(`FROM ${table} reference WHERE reference.source_file_id = reference_asset_id`)
        continue
      }
      if (table === 'payment_recipient_accounts') {
        expect(migration).toContain('FROM payment_recipient_accounts reference WHERE reference.qr_media_asset_id = reference_asset_id')
        continue
      }
      if (table === 'purchase_order_payments') {
        expect(migration).toContain('FROM purchase_order_payments reference WHERE reference.recipient_qr_media_asset_id = reference_asset_id')
        continue
      }
      if (table === 'packaging_cost_requests') {
        expect(migration).toContain('reference.packaging_image_media_asset_id = reference_asset_id OR reference.quotation_image_media_asset_id = reference_asset_id')
        continue
      }
      if (table === 'purchase_order_image_drafts') {
        expect(migration).toContain('reference.invalidated_at IS NULL AND reference.archived_at IS NULL')
        continue
      }
      if (table === 'invoice_requests') {
        expect(migration).toContain('FROM invoice_requests reference WHERE reference.document_media_asset_id = reference_asset_id')
        continue
      }
      if (table === 'fund_withdrawal_requests') {
        expect(migration).toContain('FROM fund_withdrawal_requests reference WHERE reference.payment_proof_media_asset_id = reference_asset_id')
        continue
      }
      if (table === 'user_profiles') {
        expect(migration).toContain('FROM user_profiles reference WHERE reference.avatar_media_asset_id = reference_asset_id')
        continue
      }
      if (table === 'technician_contacts') {
        expect(migration).toContain('FROM technician_contacts reference WHERE reference.profile_image_media_asset_id = reference_asset_id')
        expect(migration).toContain('CREATE CONSTRAINT TRIGGER "technician_contacts_profile_image_reference_trigger"')
        continue
      }
      if (table === 'advertising_recharge_requests') {
        expect(migration).toContain('FROM advertising_recharge_requests reference WHERE reference.payment_qr_media_asset_id = reference_asset_id OR reference.payment_proof_media_asset_id = reference_asset_id')
        continue
      }
      if (table === 'proxy_node_renewal_requests') {
        expect(migration).toContain('FROM proxy_node_renewal_requests reference WHERE reference.payment_qr_media_asset_id = reference_asset_id OR reference.payment_proof_media_asset_id = reference_asset_id')
        expect(migration).toContain('CREATE CONSTRAINT TRIGGER "proxy_node_renewal_requests_qr_reference_trigger"')
        expect(migration).toContain('CREATE CONSTRAINT TRIGGER "proxy_node_renewal_requests_proof_reference_trigger"')
        continue
      }
      if (table === 'operating_misc_expenses') {
        expect(migration).toContain('FROM operating_misc_expenses reference WHERE reference.payment_proof_media_asset_id = reference_asset_id')
        expect(migration).toContain('CREATE CONSTRAINT TRIGGER "operating_misc_expenses_proof_reference_trigger"')
        continue
      }
      if (table === 'community_post_images') {
        expect(migration).toContain('FROM community_post_images reference WHERE reference.media_asset_id = reference_asset_id')
        expect(migration).toContain('CREATE CONSTRAINT TRIGGER "community_post_images_media_reference_trigger"')
        continue
      }
      if (table === 'machine_viewing_photos') {
        expect(migration).toContain('FROM machine_viewing_photos reference WHERE reference.source_media_asset_id = reference_asset_id OR reference.rendered_media_asset_id = reference_asset_id')
        expect(migration).toContain('CREATE CONSTRAINT TRIGGER "machine_viewing_photos_source_reference_trigger"')
        expect(migration).toContain('CREATE CONSTRAINT TRIGGER "machine_viewing_photos_rendered_reference_trigger"')
        continue
      }
      if (table === 'notification_media') {
        expect(migration).toContain('FROM notification_media reference WHERE reference.media_asset_id = reference_asset_id')
        continue
      }
      if (table === 'notification_event_channel_message_media') {
        expect(migration).toContain('CREATE CONSTRAINT TRIGGER "notification_event_channel_message_media_ready_trigger"')
        expect(migration).toContain('enforce_notification_content_media_ready')
        continue
      }
      if (table === 'notification_rendered_message_media') {
        expect(migration).toContain('CREATE CONSTRAINT TRIGGER "notification_rendered_message_media_ready_reference_trigger"')
        expect(migration).toContain('FROM notification_rendered_message_media reference WHERE reference.media_asset_id = reference_asset_id')
        continue
      }
      expect(migration).toContain(`FROM "${table}" AS reference`)
      if (table === 'sales_receipt_requests') continue
      expect(migration).toMatch(
        new RegExp(`FROM "${table}" AS reference[\\s\\S]*?reference\\."detached_at" IS NULL`, 'u'),
      )
    }
  })
})
