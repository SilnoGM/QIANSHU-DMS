-- 静态节点是否由 IPFoxy 自动同步，还是由管理员手动维护。
-- 手动节点与自动同步节点共用一张表：绑定、到期倒计时与提醒、权限和运营工作台视图完全复用。
-- 同步逻辑只允许改写 source = IPFOXY 的行，手动节点不会被标记为供应商侧缺失。
ALTER TABLE "proxy_nodes"
  ADD COLUMN "source" "proxy_node_source" NOT NULL DEFAULT 'IPFOXY',
  ADD COLUMN "remark" VARCHAR(255),
  ADD COLUMN "credential_uri_ciphertext" TEXT;

-- 手动节点没有供应商 ID，统一使用 manual:<host>:<port> 作为幂等键；放宽长度以容纳域名地址。
ALTER TABLE "proxy_nodes"
  ALTER COLUMN "provider_proxy_id" TYPE VARCHAR(191);

-- 只有 VLESS 链接、没有账号密码的手动节点合法，因此凭据列放宽为可空。
ALTER TABLE "proxy_nodes"
  ALTER COLUMN "username" DROP NOT NULL,
  ALTER COLUMN "password_ciphertext" DROP NOT NULL;

ALTER TABLE "proxy_nodes"
  DROP CONSTRAINT "proxy_nodes_username_shape_check",
  DROP CONSTRAINT "proxy_nodes_password_ciphertext_check";

ALTER TABLE "proxy_nodes"
  ADD CONSTRAINT "proxy_nodes_username_shape_check" CHECK (
    "username" IS NULL
    OR ("username" = btrim("username") AND length("username") > 0)
  ),
  ADD CONSTRAINT "proxy_nodes_password_ciphertext_check" CHECK (
    "password_ciphertext" IS NULL OR length("password_ciphertext") > 0
  ),
  ADD CONSTRAINT "proxy_nodes_remark_shape_check" CHECK (
    "remark" IS NULL
    OR ("remark" = btrim("remark") AND length("remark") > 0)
  );

-- 至少存在一种可用凭据：VLESS 链接，或成对的账号密码。
-- 存量 IPFoxy 节点两列都有值，不受影响。
ALTER TABLE "proxy_nodes"
  ADD CONSTRAINT "proxy_nodes_credential_shape_check" CHECK (
    "credential_uri_ciphertext" IS NOT NULL
    OR ("username" IS NOT NULL AND "password_ciphertext" IS NOT NULL)
  );

-- 手动节点只能使用 manual: 前缀的标识，且永远不会被标记为供应商侧缺失。
ALTER TABLE "proxy_nodes"
  ADD CONSTRAINT "proxy_nodes_manual_identity_check" CHECK (
    "source" <> 'MANUAL' OR "provider_proxy_id" LIKE 'manual:%'
  ),
  ADD CONSTRAINT "proxy_nodes_manual_vendor_missing_check" CHECK (
    "source" <> 'MANUAL' OR "vendor_missing" = false
  );

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_type AS type
    JOIN pg_enum AS enum_value ON enum_value.enumtypid = type.oid
    WHERE type.typname = 'proxy_protocol'
      AND enum_value.enumlabel = 'VLESS'
  ) THEN
    RAISE EXCEPTION 'proxy_protocol is missing VLESS'
      USING ERRCODE = '23514', CONSTRAINT = 'proxy_node_manual_enum_check';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_type AS type
    JOIN pg_enum AS enum_value ON enum_value.enumtypid = type.oid
    WHERE type.typname = 'proxy_ip_type'
      AND enum_value.enumlabel = 'MANUAL'
  ) THEN
    RAISE EXCEPTION 'proxy_ip_type is missing MANUAL'
      USING ERRCODE = '23514', CONSTRAINT = 'proxy_node_manual_enum_check';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'proxy_nodes'
      AND column_name = 'source'
      AND is_nullable = 'NO'
  ) THEN
    RAISE EXCEPTION 'proxy_nodes.source is missing or nullable'
      USING ERRCODE = '23514', CONSTRAINT = 'proxy_node_manual_schema_check';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'proxy_nodes'
      AND column_name = 'credential_uri_ciphertext'
  ) THEN
    RAISE EXCEPTION 'proxy_nodes.credential_uri_ciphertext is missing'
      USING ERRCODE = '23514', CONSTRAINT = 'proxy_node_manual_schema_check';
  END IF;

  IF (
    SELECT count(*)
    FROM pg_constraint
    WHERE conname IN (
      'proxy_nodes_credential_shape_check',
      'proxy_nodes_manual_identity_check',
      'proxy_nodes_manual_vendor_missing_check',
      'proxy_nodes_remark_shape_check'
    )
      AND conrelid = 'proxy_nodes'::regclass
  ) <> 4 THEN
    RAISE EXCEPTION 'proxy node manual constraints are incomplete'
      USING ERRCODE = '23514', CONSTRAINT = 'proxy_node_manual_schema_check';
  END IF;
END $$;
