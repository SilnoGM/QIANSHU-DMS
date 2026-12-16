BEGIN;

-- 看机预约：新增选填备注与最多 3 张照片附件。
-- 每条照片保留上传源图与合成了「该物料可试机 / 该物料不可试机」标签的展示图：
-- 媒体资产 READY 后不可改写，切换开关时从源图重新合成并替换展示图引用。
ALTER TABLE "machine_viewing_appointments"
  ADD COLUMN "remark" VARCHAR(100);

ALTER TABLE "machine_viewing_appointments"
  ADD CONSTRAINT "machine_viewing_appointments_remark_shape_check"
  CHECK ("remark" IS NULL OR ("remark" = btrim("remark") AND length("remark") BETWEEN 1 AND 100));

CREATE TABLE "machine_viewing_photos" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "appointment_id" UUID NOT NULL,
  "source_media_asset_id" UUID NOT NULL,
  "rendered_media_asset_id" UUID NOT NULL,
  "can_test_run" BOOLEAN NOT NULL DEFAULT false,
  "sort_order" INTEGER NOT NULL,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

  CONSTRAINT "machine_viewing_photos_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "machine_viewing_photos_sort_order_check" CHECK ("sort_order" BETWEEN 0 AND 2),
  CONSTRAINT "machine_viewing_photos_appointment_id_fkey"
    FOREIGN KEY ("appointment_id") REFERENCES "machine_viewing_appointments"("id")
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT "machine_viewing_photos_source_media_asset_id_fkey"
    FOREIGN KEY ("source_media_asset_id") REFERENCES "media_assets"("id")
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT "machine_viewing_photos_rendered_media_asset_id_fkey"
    FOREIGN KEY ("rendered_media_asset_id") REFERENCES "media_assets"("id")
    ON DELETE RESTRICT ON UPDATE RESTRICT
);

CREATE UNIQUE INDEX "machine_viewing_photos_source_asset_key"
  ON "machine_viewing_photos"("source_media_asset_id");

CREATE UNIQUE INDEX "machine_viewing_photos_rendered_asset_key"
  ON "machine_viewing_photos"("rendered_media_asset_id");

CREATE INDEX "machine_viewing_photos_appointment_sort_idx"
  ON "machine_viewing_photos"("appointment_id", "sort_order");

-- 专用上传用途进入白名单，避免临时上传被其它业务域消费。
ALTER TABLE "media_assets" DROP CONSTRAINT "media_assets_upload_purpose_check";
ALTER TABLE "media_assets" ADD CONSTRAINT "media_assets_upload_purpose_check"
  CHECK (upload_purpose IS NULL OR upload_purpose IN (
    'PAYMENT_RECIPIENT_QR',
    'PURCHASE_PAYMENT_VOUCHER',
    'PACKAGING_PAYMENT_VOUCHER',
    'OCEAN_FREIGHT_SOURCE_XLSX',
    'SLH_BILL_SOURCE_XLSX',
    'INVOICE_REQUEST_DOCUMENT',
    'FUND_WITHDRAWAL_PAYMENT_PROOF',
    'USER_AVATAR',
    'ADVERTISING_RECHARGE_QR',
    'ADVERTISING_RECHARGE_PAYMENT_PROOF',
    'TECHNICIAN_PROFILE_IMAGE',
    'COMMUNITY_POST_IMAGE',
    'MACHINE_VIEWING_PHOTO_SOURCE',
    'MACHINE_VIEWING_PHOTO'
  ));

-- 复用通用媒体引用函数，加入看机预约照片的源图 / 展示图引用分支与引用闭包。
CREATE OR REPLACE FUNCTION "enforce_ready_media_asset_reference"()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  reference_asset_id UUID;
  current_status "media_asset_status";
BEGIN
  IF TG_TABLE_NAME = 'media_assets' THEN
    reference_asset_id := NEW."id";
  ELSIF TG_TABLE_NAME = 'container_batches' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD.source_file_id; ELSE reference_asset_id := NEW.source_file_id; END IF;
  ELSIF TG_TABLE_NAME = 'slh_bills' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD.source_file_id; ELSE reference_asset_id := NEW.source_file_id; END IF;
  ELSIF TG_TABLE_NAME = 'payment_recipient_accounts' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD.qr_media_asset_id; ELSE reference_asset_id := NEW.qr_media_asset_id; END IF;
  ELSIF TG_TABLE_NAME = 'purchase_order_payments' THEN
    reference_asset_id := NEW.recipient_qr_media_asset_id;
  ELSIF TG_TABLE_NAME = 'sales_receipt_requests' THEN
    reference_asset_id := NEW."voucher_media_asset_id";
  ELSIF TG_TABLE_NAME = 'invoice_requests' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD."document_media_asset_id"; ELSE reference_asset_id := NEW."document_media_asset_id"; END IF;
  ELSIF TG_TABLE_NAME = 'fund_withdrawal_requests' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD."payment_proof_media_asset_id"; ELSE reference_asset_id := NEW."payment_proof_media_asset_id"; END IF;
  ELSIF TG_TABLE_NAME = 'user_profiles' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD."avatar_media_asset_id"; ELSE reference_asset_id := NEW."avatar_media_asset_id"; END IF;
  ELSIF TG_TABLE_NAME = 'technician_contacts' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD."profile_image_media_asset_id"; ELSE reference_asset_id := NEW."profile_image_media_asset_id"; END IF;
  ELSIF TG_TABLE_NAME = 'machine_viewing_photos' THEN
    IF TG_OP = 'DELETE' THEN
      IF TG_NARGS > 0 AND TG_ARGV[0] = 'source' THEN
        reference_asset_id := OLD."source_media_asset_id";
      ELSE
        reference_asset_id := OLD."rendered_media_asset_id";
      END IF;
    ELSE
      IF TG_NARGS > 0 AND TG_ARGV[0] = 'source' THEN
        reference_asset_id := NEW."source_media_asset_id";
      ELSE
        reference_asset_id := NEW."rendered_media_asset_id";
      END IF;
    END IF;
  ELSIF TG_TABLE_NAME = 'advertising_recharge_requests' THEN
    IF TG_OP = 'DELETE' THEN
      reference_asset_id := COALESCE(OLD."payment_qr_media_asset_id", OLD."payment_proof_media_asset_id");
    ELSE
      reference_asset_id := COALESCE(NEW."payment_qr_media_asset_id", NEW."payment_proof_media_asset_id");
    END IF;
  ELSIF TG_TABLE_NAME = 'notification_media' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD."media_asset_id"; ELSE reference_asset_id := NEW."media_asset_id"; END IF;
  ELSIF TG_TABLE_NAME = 'notification_rendered_message_media' THEN
    IF TG_OP = 'DELETE' THEN reference_asset_id := OLD."media_asset_id"; ELSE reference_asset_id := NEW."media_asset_id"; END IF;
  ELSIF TG_OP = 'DELETE' THEN
    reference_asset_id := OLD."media_asset_id";
  ELSE
    reference_asset_id := NEW."media_asset_id";
  END IF;

  SELECT asset."status"
  INTO current_status
  FROM "media_assets" AS asset
  WHERE asset."id" = reference_asset_id;

  IF NOT FOUND THEN
    RETURN COALESCE(NEW, OLD);
  END IF;

  IF current_status = 'READY'
    AND NOT EXISTS (
      SELECT 1
      FROM "product_media" AS reference
      WHERE reference."media_asset_id" = reference_asset_id
        AND reference."detached_at" IS NULL
    )
    AND NOT EXISTS (
      SELECT 1
      FROM "sales_order_documents" AS reference
      WHERE reference."media_asset_id" = reference_asset_id
        AND reference."detached_at" IS NULL
    )
    AND NOT EXISTS (
      SELECT 1
      FROM "purchase_order_documents" AS reference
      WHERE reference."media_asset_id" = reference_asset_id
        AND reference."detached_at" IS NULL
    )
    AND NOT EXISTS (
      SELECT 1 FROM "sales_receipt_requests" AS reference
      WHERE reference."voucher_media_asset_id" = reference_asset_id
    )
    AND NOT EXISTS (SELECT 1 FROM purchase_order_image_drafts reference WHERE reference.media_asset_id = reference_asset_id AND reference.invalidated_at IS NULL AND reference.archived_at IS NULL)
    AND NOT EXISTS (SELECT 1 FROM packaging_cost_requests reference WHERE reference.packaging_image_media_asset_id = reference_asset_id OR reference.quotation_image_media_asset_id = reference_asset_id OR reference.payment_voucher_media_asset_id = reference_asset_id OR reference.recipient_qr_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM payment_recipient_accounts reference WHERE reference.qr_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM purchase_order_payments reference WHERE reference.recipient_qr_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM container_batches reference WHERE reference.source_file_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM slh_bills reference WHERE reference.source_file_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM invoice_requests reference WHERE reference.document_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM fund_withdrawal_requests reference WHERE reference.payment_proof_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM user_profiles reference WHERE reference.avatar_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM technician_contacts reference WHERE reference.profile_image_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM advertising_recharge_requests reference WHERE reference.payment_qr_media_asset_id = reference_asset_id OR reference.payment_proof_media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM notification_media reference WHERE reference.media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM notification_rendered_message_media reference WHERE reference.media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM community_post_images reference WHERE reference.media_asset_id = reference_asset_id)
    AND NOT EXISTS (SELECT 1 FROM machine_viewing_photos reference WHERE reference.source_media_asset_id = reference_asset_id OR reference.rendered_media_asset_id = reference_asset_id)
  THEN
    RAISE EXCEPTION USING
      ERRCODE = '23514',
      MESSAGE = 'READY media asset requires an active domain reference',
      CONSTRAINT = 'media_assets_ready_reference_check';
  END IF;

  IF current_status <> 'READY' AND EXISTS (
    SELECT 1 FROM sales_receipt_requests WHERE voucher_media_asset_id = reference_asset_id
  ) THEN
    RAISE EXCEPTION 'Receipt evidence must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'sales_receipt_requests_voucher_ready_check';
  END IF;
  IF current_status <> 'READY' AND EXISTS (SELECT 1 FROM purchase_order_image_drafts WHERE media_asset_id = reference_asset_id AND invalidated_at IS NULL AND archived_at IS NULL) THEN
    RAISE EXCEPTION 'Current purchase image draft must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'purchase_order_image_drafts_ready_check';
  END IF;
  IF current_status <> 'READY' AND EXISTS (SELECT 1 FROM packaging_cost_requests WHERE packaging_image_media_asset_id = reference_asset_id OR quotation_image_media_asset_id = reference_asset_id OR payment_voucher_media_asset_id = reference_asset_id OR recipient_qr_media_asset_id = reference_asset_id) THEN
    RAISE EXCEPTION 'Packaging evidence must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'packaging_cost_requests_image_ready_check';
  END IF;
  IF EXISTS (SELECT 1 FROM payment_recipient_accounts WHERE qr_media_asset_id = reference_asset_id)
    OR EXISTS (SELECT 1 FROM purchase_order_payments WHERE recipient_qr_media_asset_id = reference_asset_id)
    OR EXISTS (SELECT 1 FROM packaging_cost_requests WHERE recipient_qr_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'PAYMENT_RECIPIENT_QR'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp') AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Recipient code must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'payment_recipient_image_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM container_batches WHERE source_file_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'DOCUMENT' AND upload_purpose = 'OCEAN_FREIGHT_SOURCE_XLSX'
      AND mime_type = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 52428800;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Ocean freight source must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'ocean_freight_source_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM slh_bills WHERE source_file_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'DOCUMENT' AND upload_purpose = 'SLH_BILL_SOURCE_XLSX'
      AND mime_type = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 52428800;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'SLH bill source must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'slh_bill_source_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM invoice_requests WHERE document_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'INVOICE_REQUEST_DOCUMENT'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Invoice document must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'invoice_requests_document_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM fund_withdrawal_requests WHERE payment_proof_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'FUND_WITHDRAWAL_PAYMENT_PROOF'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Fund withdrawal payment proof must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'fund_withdrawal_requests_proof_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM user_profiles WHERE avatar_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'USER_AVATAR'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'User avatar must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'user_profiles_avatar_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM technician_contacts WHERE profile_image_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'TECHNICIAN_PROFILE_IMAGE'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Technician profile image must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'technician_contacts_profile_image_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM community_post_images WHERE media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'COMMUNITY_POST_IMAGE'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 5242880;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Community post image must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'community_post_images_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM machine_viewing_photos WHERE source_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'MACHINE_VIEWING_PHOTO_SOURCE'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Machine viewing photo source must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'machine_viewing_photos_source_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM machine_viewing_photos WHERE rendered_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'MACHINE_VIEWING_PHOTO'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Machine viewing photo render must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'machine_viewing_photos_rendered_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM advertising_recharge_requests WHERE payment_qr_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'ADVERTISING_RECHARGE_QR'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Advertising recharge QR must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'advertising_recharge_requests_qr_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM advertising_recharge_requests WHERE payment_proof_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'ADVERTISING_RECHARGE_PAYMENT_PROOF'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Advertising recharge payment proof must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'advertising_recharge_requests_proof_ready_check';
    END IF;
  END IF;
  RETURN COALESCE(NEW, OLD);
END;
$$;

CREATE CONSTRAINT TRIGGER "machine_viewing_photos_source_reference_trigger"
AFTER INSERT OR UPDATE OR DELETE ON "machine_viewing_photos"
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION "enforce_ready_media_asset_reference"('source');

CREATE CONSTRAINT TRIGGER "machine_viewing_photos_rendered_reference_trigger"
AFTER INSERT OR UPDATE OR DELETE ON "machine_viewing_photos"
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION "enforce_ready_media_asset_reference"();

-- 自校验：列、表、唯一键、约束、用途白名单、函数分支与引用触发器缺失即整单回滚。
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'machine_viewing_appointments'
      AND column_name = 'remark'
  ) THEN
    RAISE EXCEPTION 'machine viewing remark column missing' USING ERRCODE = '23514';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = current_schema()
      AND table_name = 'machine_viewing_photos'
  ) THEN
    RAISE EXCEPTION 'machine viewing photos table missing' USING ERRCODE = '23514';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = current_schema()
      AND tablename = 'machine_viewing_photos'
      AND indexname = 'machine_viewing_photos_source_asset_key'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = current_schema()
      AND tablename = 'machine_viewing_photos'
      AND indexname = 'machine_viewing_photos_rendered_asset_key'
  ) THEN
    RAISE EXCEPTION 'machine viewing photo asset unique indexes missing' USING ERRCODE = '23514';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint AS constraint_entry
    JOIN pg_class AS table_entry ON table_entry.oid = constraint_entry.conrelid
    JOIN pg_namespace AS namespace_entry ON namespace_entry.oid = table_entry.relnamespace
    WHERE namespace_entry.nspname = current_schema()
      AND table_entry.relname = 'media_assets'
      AND constraint_entry.conname = 'media_assets_upload_purpose_check'
      AND pg_get_constraintdef(constraint_entry.oid) LIKE '%MACHINE_VIEWING_PHOTO_SOURCE%'
      AND pg_get_constraintdef(constraint_entry.oid) LIKE '%MACHINE_VIEWING_PHOTO%'
  ) THEN
    RAISE EXCEPTION 'machine viewing photo upload purposes missing' USING ERRCODE = '23514';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname = 'machine_viewing_photos_source_reference_trigger' AND NOT tgisinternal
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname = 'machine_viewing_photos_rendered_reference_trigger' AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'machine viewing photo reference triggers missing' USING ERRCODE = '23514';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE proname = 'enforce_ready_media_asset_reference'
      AND pg_get_functiondef(oid) LIKE '%machine_viewing_photos reference%'
      AND pg_get_functiondef(oid) LIKE '%TG_ARGV%'
  ) THEN
    RAISE EXCEPTION 'media reference function missing machine viewing photo branch' USING ERRCODE = '23514';
  END IF;
END $$;

COMMIT;
