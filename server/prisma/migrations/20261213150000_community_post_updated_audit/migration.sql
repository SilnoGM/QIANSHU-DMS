BEGIN;

-- CommunityPostUpdatedAudit
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'COMMUNITY_POST_UPDATED';

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_enum
    JOIN pg_type ON pg_type.oid = pg_enum.enumtypid
    WHERE pg_type.typname = 'audit_event_type'
      AND pg_type.typnamespace = current_schema()::regnamespace
      AND pg_enum.enumlabel = 'COMMUNITY_POST_UPDATED'
  ) THEN
    RAISE EXCEPTION 'community post updated audit event missing' USING ERRCODE = '23514';
  END IF;
END $$;

COMMIT;
