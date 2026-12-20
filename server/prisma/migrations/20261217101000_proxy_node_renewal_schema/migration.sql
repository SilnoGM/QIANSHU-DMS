BEGIN;

-- 静态节点续费申请：运营只选本人绑定节点提交；IPFoxy 节点由管理员补收款码后进入待付款，
-- 手动维护节点直接待付款。财务付款时回填实际续费花费金额并上传付款截图，
-- 按该金额以既有 NETWORK_IP_VPN_FEE 规则（COST / DEBIT，USER_SHARE + COMPANY_REMAINDER）
-- 分摊到申请人个人账户与公司账户，业务状态、资金批次与审计在同一事务内提交。
CREATE TYPE "proxy_node_renewal_status" AS ENUM (
  'PENDING_PAYMENT_CODE',
  'PENDING',
  'COMPLETED',
  'REJECTED',
  'WITHDRAWN',
  'VOIDED'
);

CREATE TABLE "proxy_node_renewal_requests" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "renewal_no" VARCHAR(64) NOT NULL,
  "numbering_issuance_id" UUID NOT NULL,
  "applicant_user_id" UUID NOT NULL,
  "proxy_node_id" UUID NOT NULL,
  "node_source" "proxy_node_source" NOT NULL,
  "provider_proxy_id" VARCHAR(191) NOT NULL,
  "node_host" VARCHAR(255) NOT NULL,
  "node_port" INTEGER NOT NULL,
  "node_protocol" "proxy_protocol" NOT NULL,
  "node_country_code" VARCHAR(2),
  "node_country_name" VARCHAR(64),
  "node_ip_type" "proxy_ip_type" NOT NULL,
  "node_ip_version" VARCHAR(8) NOT NULL,
  "node_expires_at" TIMESTAMPTZ(6) NOT NULL,
  "payment_qr_media_asset_id" UUID,
  "status" "proxy_node_renewal_status" NOT NULL DEFAULT 'PENDING',
  "submitted_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "renewal_cost_cny" DECIMAL(30, 2),
  "payment_proof_media_asset_id" UUID,
  "paid_at" TIMESTAMPTZ(6),
  "paid_by_user_id" UUID,
  "fund_posting_batch_id" UUID,
  "reviewed_at" TIMESTAMPTZ(6),
  "reviewed_by_user_id" UUID,
  "reject_reason" VARCHAR(500),
  "withdrawn_at" TIMESTAMPTZ(6),
  "voided_at" TIMESTAMPTZ(6),
  "voided_by_user_id" UUID,
  "void_reason" VARCHAR(500),
  "fund_reversal_batch_id" UUID,
  "request_key_hash" BYTEA NOT NULL,
  "version" INTEGER NOT NULL DEFAULT 1,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

  CONSTRAINT "proxy_node_renewal_requests_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "proxy_node_renewal_requests_number_format_check"
    CHECK ("renewal_no" ~ '^[A-Z0-9_./-]{1,64}$'),
  CONSTRAINT "proxy_node_renewal_requests_node_shape_check"
    CHECK (
      "node_host" = btrim("node_host")
      AND length("node_host") > 0
      AND "node_port" BETWEEN 1 AND 65535
      AND ("node_country_code" IS NULL OR "node_country_code" ~ '^[A-Z]{2}$')
      AND "node_ip_version" = btrim("node_ip_version")
      AND length("node_ip_version") > 0
    ),
  CONSTRAINT "proxy_node_renewal_requests_cost_check"
    CHECK (
      "renewal_cost_cny" IS NULL
      OR ("renewal_cost_cny" > 0 AND "renewal_cost_cny" = round("renewal_cost_cny", 2))
    ),
  CONSTRAINT "proxy_node_renewal_requests_request_key_hash_check"
    CHECK (octet_length("request_key_hash") = 32),
  CONSTRAINT "proxy_node_renewal_requests_version_positive_check"
    CHECK ("version" >= 1),
  CONSTRAINT "proxy_node_renewal_requests_reject_reason_shape_check"
    CHECK ("reject_reason" IS NULL OR ("reject_reason" = btrim("reject_reason") AND length("reject_reason") > 0)),
  CONSTRAINT "proxy_node_renewal_requests_void_reason_shape_check"
    CHECK ("void_reason" IS NULL OR ("void_reason" = btrim("void_reason") AND length("void_reason") > 0)),
  -- 每个状态只允许一组确定的字段形状；IPFoxy 节点补码后才允许有收款码，手动维护节点始终无收款码。
  CONSTRAINT "proxy_node_renewal_requests_status_shape_check"
    CHECK (
      (
        "status" = 'PENDING_PAYMENT_CODE'
        AND "node_source" = 'IPFOXY'
        AND "payment_qr_media_asset_id" IS NULL
        AND "renewal_cost_cny" IS NULL
        AND "payment_proof_media_asset_id" IS NULL
        AND "paid_at" IS NULL
        AND "paid_by_user_id" IS NULL
        AND "fund_posting_batch_id" IS NULL
        AND "reviewed_at" IS NULL
        AND "reviewed_by_user_id" IS NULL
        AND "reject_reason" IS NULL
        AND "withdrawn_at" IS NULL
        AND "voided_at" IS NULL
        AND "voided_by_user_id" IS NULL
        AND "void_reason" IS NULL
        AND "fund_reversal_batch_id" IS NULL
      )
      OR (
        "status" = 'PENDING'
        AND (
          ("node_source" = 'IPFOXY' AND "payment_qr_media_asset_id" IS NOT NULL)
          OR ("node_source" = 'MANUAL' AND "payment_qr_media_asset_id" IS NULL)
        )
        AND "renewal_cost_cny" IS NULL
        AND "payment_proof_media_asset_id" IS NULL
        AND "paid_at" IS NULL
        AND "paid_by_user_id" IS NULL
        AND "fund_posting_batch_id" IS NULL
        AND "reviewed_at" IS NULL
        AND "reviewed_by_user_id" IS NULL
        AND "reject_reason" IS NULL
        AND "withdrawn_at" IS NULL
        AND "voided_at" IS NULL
        AND "voided_by_user_id" IS NULL
        AND "void_reason" IS NULL
        AND "fund_reversal_batch_id" IS NULL
      )
      OR (
        "status" = 'COMPLETED'
        AND (
          ("node_source" = 'IPFOXY' AND "payment_qr_media_asset_id" IS NOT NULL)
          OR ("node_source" = 'MANUAL' AND "payment_qr_media_asset_id" IS NULL)
        )
        AND "renewal_cost_cny" IS NOT NULL
        AND "payment_proof_media_asset_id" IS NOT NULL
        AND "paid_at" IS NOT NULL
        AND "paid_by_user_id" IS NOT NULL
        AND "fund_posting_batch_id" IS NOT NULL
        AND "reviewed_at" IS NULL
        AND "reviewed_by_user_id" IS NULL
        AND "reject_reason" IS NULL
        AND "withdrawn_at" IS NULL
        AND "voided_at" IS NULL
        AND "voided_by_user_id" IS NULL
        AND "void_reason" IS NULL
        AND "fund_reversal_batch_id" IS NULL
      )
      OR (
        "status" = 'REJECTED'
        AND (
          ("node_source" = 'IPFOXY' AND "payment_qr_media_asset_id" IS NOT NULL)
          OR ("node_source" = 'MANUAL' AND "payment_qr_media_asset_id" IS NULL)
        )
        AND "renewal_cost_cny" IS NULL
        AND "payment_proof_media_asset_id" IS NULL
        AND "paid_at" IS NULL
        AND "paid_by_user_id" IS NULL
        AND "fund_posting_batch_id" IS NULL
        AND "reviewed_at" IS NOT NULL
        AND "reviewed_by_user_id" IS NOT NULL
        AND "reject_reason" IS NOT NULL
        AND "withdrawn_at" IS NULL
        AND "voided_at" IS NULL
        AND "voided_by_user_id" IS NULL
        AND "void_reason" IS NULL
        AND "fund_reversal_batch_id" IS NULL
      )
      OR (
        "status" = 'WITHDRAWN'
        AND ("node_source" = 'IPFOXY' OR "payment_qr_media_asset_id" IS NULL)
        AND "renewal_cost_cny" IS NULL
        AND "payment_proof_media_asset_id" IS NULL
        AND "paid_at" IS NULL
        AND "paid_by_user_id" IS NULL
        AND "fund_posting_batch_id" IS NULL
        AND "reviewed_at" IS NULL
        AND "reviewed_by_user_id" IS NULL
        AND "reject_reason" IS NULL
        AND "withdrawn_at" IS NOT NULL
        AND "voided_at" IS NULL
        AND "voided_by_user_id" IS NULL
        AND "void_reason" IS NULL
        AND "fund_reversal_batch_id" IS NULL
      )
      OR (
        "status" = 'VOIDED'
        AND (
          ("node_source" = 'IPFOXY' AND "payment_qr_media_asset_id" IS NOT NULL)
          OR ("node_source" = 'MANUAL' AND "payment_qr_media_asset_id" IS NULL)
        )
        AND "renewal_cost_cny" IS NOT NULL
        AND "payment_proof_media_asset_id" IS NOT NULL
        AND "paid_at" IS NOT NULL
        AND "paid_by_user_id" IS NOT NULL
        AND "fund_posting_batch_id" IS NOT NULL
        AND "reviewed_at" IS NULL
        AND "reviewed_by_user_id" IS NULL
        AND "reject_reason" IS NULL
        AND "withdrawn_at" IS NULL
        AND "voided_at" IS NOT NULL
        AND "voided_by_user_id" IS NOT NULL
        AND "void_reason" IS NOT NULL
        AND "fund_reversal_batch_id" IS NOT NULL
      )
    )
);

CREATE UNIQUE INDEX "proxy_node_renewal_requests_number_key"
  ON "proxy_node_renewal_requests" ("renewal_no");
CREATE UNIQUE INDEX "proxy_node_renewal_requests_issuance_key"
  ON "proxy_node_renewal_requests" ("numbering_issuance_id");
CREATE UNIQUE INDEX "proxy_node_renewal_requests_qr_key"
  ON "proxy_node_renewal_requests" ("payment_qr_media_asset_id");
CREATE UNIQUE INDEX "proxy_node_renewal_requests_proof_key"
  ON "proxy_node_renewal_requests" ("payment_proof_media_asset_id");
CREATE UNIQUE INDEX "proxy_node_renewal_requests_posting_batch_key"
  ON "proxy_node_renewal_requests" ("fund_posting_batch_id");
CREATE UNIQUE INDEX "proxy_node_renewal_requests_reversal_batch_key"
  ON "proxy_node_renewal_requests" ("fund_reversal_batch_id");
CREATE UNIQUE INDEX "proxy_node_renewal_requests_applicant_request_key"
  ON "proxy_node_renewal_requests" ("applicant_user_id", "request_key_hash");
-- 同一节点同时只允许一条进行中的续费申请（待补收款码或待付款）。
CREATE UNIQUE INDEX "proxy_node_renewal_requests_active_node_key"
  ON "proxy_node_renewal_requests" ("proxy_node_id")
  WHERE "status" IN ('PENDING_PAYMENT_CODE', 'PENDING');
CREATE INDEX "proxy_node_renewal_requests_applicant_submitted_idx"
  ON "proxy_node_renewal_requests" ("applicant_user_id", "submitted_at" DESC, "id" DESC);
CREATE INDEX "proxy_node_renewal_requests_status_submitted_idx"
  ON "proxy_node_renewal_requests" ("status", "submitted_at" DESC, "id" DESC);
CREATE INDEX "proxy_node_renewal_requests_payer_paid_idx"
  ON "proxy_node_renewal_requests" ("paid_by_user_id", "paid_at" DESC, "id" DESC);
CREATE INDEX "proxy_node_renewal_requests_node_status_idx"
  ON "proxy_node_renewal_requests" ("proxy_node_id", "status");

ALTER TABLE "proxy_node_renewal_requests"
  ADD CONSTRAINT "proxy_node_renewal_requests_numbering_issuance_id_fkey"
  FOREIGN KEY ("numbering_issuance_id") REFERENCES "numbering_issuances" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT,
  ADD CONSTRAINT "proxy_node_renewal_requests_applicant_user_id_fkey"
  FOREIGN KEY ("applicant_user_id") REFERENCES "users" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT,
  ADD CONSTRAINT "proxy_node_renewal_requests_proxy_node_id_fkey"
  FOREIGN KEY ("proxy_node_id") REFERENCES "proxy_nodes" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT,
  ADD CONSTRAINT "proxy_node_renewal_requests_reviewed_by_user_id_fkey"
  FOREIGN KEY ("reviewed_by_user_id") REFERENCES "users" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT,
  ADD CONSTRAINT "proxy_node_renewal_requests_paid_by_user_id_fkey"
  FOREIGN KEY ("paid_by_user_id") REFERENCES "users" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT,
  ADD CONSTRAINT "proxy_node_renewal_requests_voided_by_user_id_fkey"
  FOREIGN KEY ("voided_by_user_id") REFERENCES "users" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT,
  ADD CONSTRAINT "proxy_node_renewal_requests_qr_media_asset_id_fkey"
  FOREIGN KEY ("payment_qr_media_asset_id") REFERENCES "media_assets" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT,
  ADD CONSTRAINT "proxy_node_renewal_requests_proof_media_asset_id_fkey"
  FOREIGN KEY ("payment_proof_media_asset_id") REFERENCES "media_assets" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT,
  ADD CONSTRAINT "proxy_node_renewal_requests_fund_posting_batch_id_fkey"
  FOREIGN KEY ("fund_posting_batch_id") REFERENCES "fund_posting_batches" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT,
  ADD CONSTRAINT "proxy_node_renewal_requests_fund_reversal_batch_id_fkey"
  FOREIGN KEY ("fund_reversal_batch_id") REFERENCES "fund_posting_batches" ("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

-- 申请单号：SP/YYYYMMDD-####，按年重置。驳回/撤回/作废的申请也保留单号。
DO $$
DECLARE
  rule_id UUID;
  version_id UUID;
BEGIN
  INSERT INTO "numbering_rules" (
    "rule_code", "purpose", "name", "description"
  )
  VALUES (
    'PROXY_NODE_RENEWAL_NO',
    'BUSINESS',
    '静态节点续费申请编号',
    '用于静态节点续费申请的唯一编号'
  )
  RETURNING "id" INTO rule_id;

  INSERT INTO "numbering_rule_versions" (
    "rule_id", "revision", "status", "reset_policy", "timezone", "config_fingerprint"
  )
  VALUES (
    rule_id,
    1,
    'DRAFT',
    'YEARLY',
    'Asia/Shanghai',
    '3023cc7cf32ac958984fa07bcd422818fbd1542f9946cc499e83e3c67974ed94'
  )
  RETURNING "id" INTO version_id;

  INSERT INTO "numbering_rule_segments" (
    "version_id", "position", "type", "fixed_value", "date_format",
    "separator_value", "sequence_width", "sequence_start_value", "sequence_step"
  )
  VALUES
    (version_id, 0, 'FIXED', 'SP', NULL, NULL, NULL, NULL, NULL),
    (version_id, 1, 'SEPARATOR', NULL, NULL, '/', NULL, NULL, NULL),
    (version_id, 2, 'DATE', NULL, 'YYYYMMDD', NULL, NULL, NULL, NULL),
    (version_id, 3, 'SEPARATOR', NULL, NULL, '-', NULL, NULL, NULL),
    (version_id, 4, 'SEQUENCE', NULL, NULL, NULL, 4, 1, 1);

  UPDATE "numbering_rule_versions"
  SET "status" = 'ACTIVE', "published_at" = clock_timestamp()
  WHERE "id" = version_id;

  UPDATE "numbering_rules"
  SET "status" = 'ENABLED', "version" = 3, "updated_at" = clock_timestamp()
  WHERE "id" = rule_id;
END;
$$;

-- 静态续费只授予既有 NETWORK_IP_VPN_FEE 类型：不改业务类型开关、用户比例或已发布规则。
-- 同码来源已存在时主动失败，避免覆盖管理员已有配置。
INSERT INTO "fund_business_sources" (
  "id", "code", "name", "description", "enabled", "version"
)
VALUES (
  '00000000-0000-4000-8000-000000002478',
  'PROXY_NODE_RENEWAL',
  '静态节点续费',
  '静态节点续费申请财务付款后的专用扣款来源',
  true,
  1
);

INSERT INTO "fund_business_source_posting_types" ("business_source_id", "posting_type_id")
SELECT source."id", posting_type."id"
FROM "fund_business_sources" AS source
CROSS JOIN "fund_posting_types" AS posting_type
WHERE source."code" = 'PROXY_NODE_RENEWAL'
  AND posting_type."code" = 'NETWORK_IP_VPN_FEE';

-- 正面付款按申请人的有效分成比例拆两腿；作废只允许同来源同类型的全额反向。
ALTER TABLE "fund_posting_batches" ADD CONSTRAINT "fund_posting_batches_proxy_node_renewal_shape_check" CHECK (
  "business_source_code_snapshot" IS DISTINCT FROM 'PROXY_NODE_RENEWAL'
  OR (
    "posting_type_code_snapshot" = 'NETWORK_IP_VPN_FEE'
    AND "business_category_snapshot" = 'COST'
    AND "user_id" IS NOT NULL
    AND "actor_user_id" IS NOT NULL
    AND "user_share_rate_snapshot" BETWEEN 0 AND 100
    AND "company_share_rate_snapshot" BETWEEN 0 AND 100
    AND "user_share_rate_snapshot" + "company_share_rate_snapshot" = 100
    AND (
      ("kind" = 'BUSINESS' AND "consumer_code" = 'PROXY_NODE_RENEWAL.PAY' AND "business_amount" > 0)
      OR ("kind" = 'REVERSAL' AND "consumer_code" = 'PROXY_NODE_RENEWAL.VOID' AND "business_amount" < 0)
    )
  )
);

-- 资金来源投影的可跳转目标白名单必须同步新增单据类型，否则付款批次写入会被拒绝。
ALTER TABLE "fund_posting_batch_sources" DROP CONSTRAINT "fund_posting_batch_sources_link_shape_check";
ALTER TABLE "fund_posting_batch_sources" ADD CONSTRAINT "fund_posting_batch_sources_link_shape_check"
  CHECK (
    ("link_kind" IS NULL AND "link_id" IS NULL)
    OR (
      "link_kind" IN (
        'SALES_ORDER',
        'PURCHASE_ORDER',
        'SALES_RECEIPT',
        'INVOICE_REQUEST',
        'SLH_RECONCILIATION',
        'PACKAGING_COST',
        'SHIPMENT_STORAGE',
        'FUND_WITHDRAWAL',
        'ADVERTISING_RECHARGE',
        'PROXY_NODE_RENEWAL'
      )
      AND "link_id" ~ '^[A-Za-z0-9._:-]{1,128}$'
    )
  );

-- 运营提交、本人读取与财务全量读取/付款分别授权。
INSERT INTO "permissions" (
  "id",
  "code",
  "name",
  "description",
  "system_only"
)
VALUES
  (
    '00000000-0000-4000-8000-000000002474',
    'proxy-node-renewals:read-self',
    '静态续费：查看本人申请',
    '查看本人提交的静态节点续费申请、收款码与付款结果。',
    false
  ),
  (
    '00000000-0000-4000-8000-000000002475',
    'proxy-node-renewals:create',
    '静态续费：提交申请',
    '提交静态节点续费申请，并在待付款前撤回本人申请。',
    false
  ),
  (
    '00000000-0000-4000-8000-000000002476',
    'proxy-node-renewals:read',
    '静态续费：查看全部申请',
    '查看全部静态节点续费申请、收款码与付款凭证。',
    false
  ),
  (
    '00000000-0000-4000-8000-000000002477',
    'proxy-node-renewals:pay',
    '静态续费：补码、付款与作废',
    '为静态节点续费申请补充收款码、登记付款金额与付款截图、驳回申请，并对已完成申请整单作废冲正。',
    false
  );

INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE role."id" = '00000000-0000-4000-8000-000000000001'
  AND role."code" = 'system_admin'
  AND permission."id" IN (
    '00000000-0000-4000-8000-000000002474',
    '00000000-0000-4000-8000-000000002475',
    '00000000-0000-4000-8000-000000002476',
    '00000000-0000-4000-8000-000000002477'
  )
  AND permission."code" IN (
    'proxy-node-renewals:read-self',
    'proxy-node-renewals:create',
    'proxy-node-renewals:read',
    'proxy-node-renewals:pay'
  );

INSERT INTO "role_permissions" ("role_id", "permission_id")
SELECT role."id", permission."id"
FROM "roles" AS role
CROSS JOIN "permissions" AS permission
WHERE (
    (
      role."code" = 'operations_staff'
      AND permission."code" IN (
        'proxy-node-renewals:read-self',
        'proxy-node-renewals:create'
      )
    )
    OR (
      role."code" = 'finance_staff'
      AND permission."code" IN (
        'proxy-node-renewals:read',
        'proxy-node-renewals:pay'
      )
    )
  )
  AND NOT EXISTS (
    SELECT 1
    FROM "role_permissions" AS grant_entry
    WHERE grant_entry."role_id" = role."id"
      AND grant_entry."permission_id" = permission."id"
  );

-- 收款码与付款截图进入专用用途白名单，避免临时上传被其它业务域消费。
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
    'MACHINE_VIEWING_PHOTO',
    'PROXY_NODE_RENEWAL_PAYMENT_QR',
    'PROXY_NODE_RENEWAL_PAYMENT_PROOF'
  ));

-- 申请单只允许由编号域派发单号。
CREATE FUNCTION "enforce_proxy_node_renewal_number_identity"()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM "numbering_issuances" AS issuance
    JOIN "numbering_rules" AS rule ON rule."id" = issuance."rule_id"
    WHERE issuance."id" = NEW."numbering_issuance_id"
      AND issuance."generated_number" = NEW."renewal_no"
      AND issuance."consumer_code" = 'PROXY_NODE_RENEWAL.CREATE'
      AND rule."rule_code" = 'PROXY_NODE_RENEWAL_NO'
      AND rule."purpose" = 'BUSINESS'
  ) THEN
    RAISE EXCEPTION 'proxy node renewal number must match its scoped issuance'
      USING ERRCODE = '23514',
            CONSTRAINT = 'proxy_node_renewal_requests_number_identity_check';
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER "proxy_node_renewal_requests_identity_trigger"
BEFORE INSERT ON "proxy_node_renewal_requests"
FOR EACH ROW
EXECUTE FUNCTION "enforce_proxy_node_renewal_number_identity"();

-- 申请单是资金与续费事实的一部分：节点快照、申请人、单号提交后不可改；
-- 允许 PENDING_PAYMENT_CODE → PENDING/WITHDRAWN、PENDING → COMPLETED/REJECTED/WITHDRAWN、
-- COMPLETED → VOIDED 的单向流转；收款码只允许在补码这一条边上回填。
CREATE FUNCTION "enforce_proxy_node_renewal_transition"()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RAISE EXCEPTION 'proxy node renewal requests are immutable'
      USING ERRCODE = '23514',
            CONSTRAINT = 'proxy_node_renewal_requests_immutable_check';
  END IF;

  IF NEW."id" IS DISTINCT FROM OLD."id"
    OR NEW."renewal_no" IS DISTINCT FROM OLD."renewal_no"
    OR NEW."numbering_issuance_id" IS DISTINCT FROM OLD."numbering_issuance_id"
    OR NEW."applicant_user_id" IS DISTINCT FROM OLD."applicant_user_id"
    OR NEW."proxy_node_id" IS DISTINCT FROM OLD."proxy_node_id"
    OR NEW."node_source" IS DISTINCT FROM OLD."node_source"
    OR NEW."provider_proxy_id" IS DISTINCT FROM OLD."provider_proxy_id"
    OR NEW."node_host" IS DISTINCT FROM OLD."node_host"
    OR NEW."node_port" IS DISTINCT FROM OLD."node_port"
    OR NEW."node_protocol" IS DISTINCT FROM OLD."node_protocol"
    OR NEW."node_country_code" IS DISTINCT FROM OLD."node_country_code"
    OR NEW."node_country_name" IS DISTINCT FROM OLD."node_country_name"
    OR NEW."node_ip_type" IS DISTINCT FROM OLD."node_ip_type"
    OR NEW."node_ip_version" IS DISTINCT FROM OLD."node_ip_version"
    OR NEW."node_expires_at" IS DISTINCT FROM OLD."node_expires_at"
    OR NEW."submitted_at" IS DISTINCT FROM OLD."submitted_at"
    OR NEW."request_key_hash" IS DISTINCT FROM OLD."request_key_hash"
    OR NEW."created_at" IS DISTINCT FROM OLD."created_at"
  THEN
    RAISE EXCEPTION 'proxy node renewal request identity is immutable'
      USING ERRCODE = '23514',
            CONSTRAINT = 'proxy_node_renewal_requests_identity_immutable_check';
  END IF;

  IF NEW."version" <> OLD."version" + 1 THEN
    RAISE EXCEPTION 'proxy node renewal request version must advance by one'
      USING ERRCODE = '23514',
            CONSTRAINT = 'proxy_node_renewal_requests_version_step_check';
  END IF;

  IF NOT (
    (OLD."status" = 'PENDING_PAYMENT_CODE' AND NEW."status" IN ('PENDING', 'WITHDRAWN'))
    OR (OLD."status" = 'PENDING' AND NEW."status" IN ('COMPLETED', 'REJECTED', 'WITHDRAWN'))
    OR (OLD."status" = 'COMPLETED' AND NEW."status" = 'VOIDED')
  ) THEN
    RAISE EXCEPTION 'proxy node renewal request transition is not allowed'
      USING ERRCODE = '23514',
            CONSTRAINT = 'proxy_node_renewal_requests_transition_check';
  END IF;

  -- 收款码只允许在补码（待补收款码 → 待付款）时一次性回填，其余时刻不可变。
  IF NEW."payment_qr_media_asset_id" IS DISTINCT FROM OLD."payment_qr_media_asset_id" THEN
    IF NOT (
      OLD."status" = 'PENDING_PAYMENT_CODE'
      AND NEW."status" = 'PENDING'
      AND OLD."payment_qr_media_asset_id" IS NULL
      AND NEW."payment_qr_media_asset_id" IS NOT NULL
    ) THEN
      RAISE EXCEPTION 'proxy node renewal payment QR is immutable outside supplement'
        USING ERRCODE = '23514',
              CONSTRAINT = 'proxy_node_renewal_requests_qr_identity_check';
    END IF;
  END IF;

  -- 已完成后的唯一变更就是作废；不允许在 VOIDED 上再改金额、凭证或冲正批次。
  IF OLD."status" = 'COMPLETED' AND NEW."status" = 'VOIDED' THEN
    IF NEW."renewal_cost_cny" IS DISTINCT FROM OLD."renewal_cost_cny"
      OR NEW."payment_proof_media_asset_id" IS DISTINCT FROM OLD."payment_proof_media_asset_id"
      OR NEW."paid_at" IS DISTINCT FROM OLD."paid_at"
      OR NEW."paid_by_user_id" IS DISTINCT FROM OLD."paid_by_user_id"
      OR NEW."fund_posting_batch_id" IS DISTINCT FROM OLD."fund_posting_batch_id"
    THEN
      RAISE EXCEPTION 'voiding must not change recorded payment facts'
        USING ERRCODE = '23514',
              CONSTRAINT = 'proxy_node_renewal_requests_void_identity_check';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER "proxy_node_renewal_requests_transition_trigger"
BEFORE UPDATE OR DELETE ON "proxy_node_renewal_requests"
FOR EACH ROW
EXECUTE FUNCTION "enforce_proxy_node_renewal_transition"();

-- 媒体引用保护：保留最新引用函数并加入静态续费收款码/付款截图分支。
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
  ELSIF TG_TABLE_NAME = 'proxy_node_renewal_requests' THEN
    IF TG_OP = 'DELETE' THEN
      IF TG_NARGS > 0 AND TG_ARGV[0] = 'qr' THEN
        reference_asset_id := OLD."payment_qr_media_asset_id";
      ELSE
        reference_asset_id := OLD."payment_proof_media_asset_id";
      END IF;
    ELSE
      IF TG_NARGS > 0 AND TG_ARGV[0] = 'qr' THEN
        reference_asset_id := NEW."payment_qr_media_asset_id";
      ELSE
        reference_asset_id := NEW."payment_proof_media_asset_id";
      END IF;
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
    AND NOT EXISTS (SELECT 1 FROM proxy_node_renewal_requests reference WHERE reference.payment_qr_media_asset_id = reference_asset_id OR reference.payment_proof_media_asset_id = reference_asset_id)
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
  IF EXISTS (SELECT 1 FROM proxy_node_renewal_requests WHERE payment_qr_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'PROXY_NODE_RENEWAL_PAYMENT_QR'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Proxy node renewal QR must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'proxy_node_renewal_requests_qr_ready_check';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM proxy_node_renewal_requests WHERE payment_proof_media_asset_id = reference_asset_id) THEN
    PERFORM 1 FROM media_assets WHERE id = reference_asset_id AND status = 'READY' AND deleted_at IS NULL
      AND media_type = 'IMAGE' AND upload_purpose = 'PROXY_NODE_RENEWAL_PAYMENT_PROOF'
      AND mime_type IN ('image/jpeg', 'image/png', 'image/webp')
      AND object_key IS NOT NULL AND checksum_sha256 ~ '^[a-f0-9]{64}$'
      AND size_bytes > 0 AND size_bytes <= 10485760;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Proxy node renewal payment proof must remain ready' USING ERRCODE = '23514', CONSTRAINT = 'proxy_node_renewal_requests_proof_ready_check';
    END IF;
  END IF;
  RETURN COALESCE(NEW, OLD);
END;
$$;

CREATE CONSTRAINT TRIGGER "proxy_node_renewal_requests_qr_reference_trigger"
AFTER INSERT OR UPDATE OR DELETE ON "proxy_node_renewal_requests"
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION "enforce_ready_media_asset_reference"('qr');

CREATE CONSTRAINT TRIGGER "proxy_node_renewal_requests_proof_reference_trigger"
AFTER INSERT OR UPDATE OR DELETE ON "proxy_node_renewal_requests"
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION "enforce_ready_media_asset_reference"();

DO $$
BEGIN
  IF (SELECT count(*) FROM numbering_rules
      WHERE rule_code = 'PROXY_NODE_RENEWAL_NO' AND purpose = 'BUSINESS' AND status = 'ENABLED') <> 1
    OR (SELECT count(*) FROM numbering_rule_versions version
        JOIN numbering_rules rule ON rule.id = version.rule_id
        WHERE rule.rule_code = 'PROXY_NODE_RENEWAL_NO' AND version.status = 'ACTIVE') <> 1
    OR (SELECT count(*) FROM fund_business_sources
        WHERE code = 'PROXY_NODE_RENEWAL' AND enabled AND version = 1) <> 1
    OR NOT EXISTS (
      SELECT 1 FROM fund_business_source_posting_types binding
      JOIN fund_business_sources source ON source.id = binding.business_source_id
      JOIN fund_posting_types posting_type ON posting_type.id = binding.posting_type_id
      WHERE source.code = 'PROXY_NODE_RENEWAL' AND posting_type.code = 'NETWORK_IP_VPN_FEE'
    )
    OR (SELECT count(*) FROM permissions
        WHERE code IN (
          'proxy-node-renewals:read-self',
          'proxy-node-renewals:create',
          'proxy-node-renewals:read',
          'proxy-node-renewals:pay'
        )) <> 4
  THEN
    RAISE EXCEPTION 'proxy node renewal migration verification failed';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'fund_posting_batches_proxy_node_renewal_shape_check'
  ) THEN
    RAISE EXCEPTION 'proxy node renewal batch shape check missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname = 'proxy_node_renewal_requests_qr_reference_trigger'
  ) THEN
    RAISE EXCEPTION 'proxy node renewal media reference trigger missing';
  END IF;
END;
$$;

COMMIT;
