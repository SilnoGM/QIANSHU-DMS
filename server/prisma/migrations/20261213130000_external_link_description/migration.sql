BEGIN;

-- ExternalLinkDescription
-- 首页外链卡片展示面向业务的说明文字，不再直接暴露网址；历史记录保持 NULL，由前端回退到域名。
ALTER TABLE "external_links"
  ADD COLUMN "description" VARCHAR(120);

ALTER TABLE "external_links"
  ADD CONSTRAINT "external_links_description_check"
  CHECK ("description" IS NULL OR char_length("description") BETWEEN 1 AND 120);

-- 自校验：列与 CHECK 缺失即整体回滚。
DO $$
DECLARE
  actual_type TEXT;
  actual_nullable TEXT;
BEGIN
  SELECT data_type, is_nullable
  INTO actual_type, actual_nullable
  FROM information_schema.columns
  WHERE table_schema = current_schema()
    AND table_name = 'external_links'
    AND column_name = 'description';

  IF actual_type IS NULL THEN
    RAISE EXCEPTION 'external link description column missing' USING ERRCODE = '23514';
  END IF;
  IF actual_type <> 'character varying' OR actual_nullable <> 'YES' THEN
    RAISE EXCEPTION 'external link description column invariant mismatch' USING ERRCODE = '23514';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint AS constraint_entry
    JOIN pg_class AS table_entry ON table_entry.oid = constraint_entry.conrelid
    JOIN pg_namespace AS namespace_entry ON namespace_entry.oid = table_entry.relnamespace
    WHERE namespace_entry.nspname = current_schema()
      AND table_entry.relname = 'external_links'
      AND constraint_entry.conname = 'external_links_description_check'
  ) THEN
    RAISE EXCEPTION 'external link description check missing' USING ERRCODE = '23514';
  END IF;
END $$;

COMMIT;
