BEGIN;

-- CommunityCommentPinEnums
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'COMMUNITY_COMMENT_PINNED';
ALTER TYPE "audit_event_type" ADD VALUE IF NOT EXISTS 'COMMUNITY_COMMENT_UNPINNED';

DO $$
BEGIN
  IF (
    SELECT count(*) FROM pg_enum
    JOIN pg_type ON pg_type.oid = pg_enum.enumtypid
    WHERE pg_type.typname = 'audit_event_type'
      AND pg_type.typnamespace = current_schema()::regnamespace
      AND pg_enum.enumlabel IN ('COMMUNITY_COMMENT_PINNED', 'COMMUNITY_COMMENT_UNPINNED')
  ) <> 2 THEN
    RAISE EXCEPTION 'community comment pin audit events missing' USING ERRCODE = '23514';
  END IF;
END $$;

COMMIT;
