-- CreateEnum
CREATE TYPE "auth_channel" AS ENUM ('WEB', 'MP');

-- AlterEnum（PostgreSQL 12+ 允许单迁移内追加枚举值；本迁移不使用新值，无需拆分）
ALTER TYPE "audit_event_type" ADD VALUE 'MP_IDENTITY_BOUND';
ALTER TYPE "audit_event_type" ADD VALUE 'MP_IDENTITY_UNBOUND';

-- AlterTable
ALTER TABLE "audit_events" ADD COLUMN     "client_channel" "auth_channel" NOT NULL DEFAULT 'WEB';

-- AlterTable
ALTER TABLE "auth_sessions" ADD COLUMN     "channel" "auth_channel" NOT NULL DEFAULT 'WEB',
ADD COLUMN     "mp_identity_id" UUID;

-- CreateTable
CREATE TABLE "mp_identities" (
    "id" UUID NOT NULL DEFAULT gen_random_uuid(),
    "appid" VARCHAR(64) NOT NULL,
    "openid" VARCHAR(64) NOT NULL,
    "user_id" UUID NOT NULL,
    "last_login_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "mp_identities_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "mp_identities_user_id_appid_idx" ON "mp_identities"("user_id", "appid");

-- CreateIndex
CREATE UNIQUE INDEX "mp_identities_appid_openid_key" ON "mp_identities"("appid", "openid");

-- CreateIndex
CREATE INDEX "auth_sessions_mp_identity_id_idx" ON "auth_sessions"("mp_identity_id");

-- AddForeignKey
ALTER TABLE "auth_sessions" ADD CONSTRAINT "auth_sessions_mp_identity_id_fkey" FOREIGN KEY ("mp_identity_id") REFERENCES "mp_identities"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "mp_identities" ADD CONSTRAINT "mp_identities_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
