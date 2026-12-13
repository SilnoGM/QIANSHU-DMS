BEGIN;

-- TechnicianRegionAddress
-- 负责区域改用三级地区结构化 ID，详细地址独立保存。地区展示仍保留在 area 快照列：
-- 前端只写入「省/州 + 城市」，不包含「中国台湾」，历史记录继续按原 area 展示。
ALTER TABLE "technician_contacts"
  ADD COLUMN "area_country_region_id" UUID,
  ADD COLUMN "area_province_state_id" UUID,
  ADD COLUMN "area_city_id" UUID,
  ADD COLUMN "address" VARCHAR(200);

-- 三级地区必须同时为空（历史记录）或同时有值，禁止只保存半条路径。
ALTER TABLE "technician_contacts"
  ADD CONSTRAINT "technician_contacts_region_shape_check"
  CHECK (
    (
      "area_country_region_id" IS NULL
      AND "area_province_state_id" IS NULL
      AND "area_city_id" IS NULL
    )
    OR (
      "area_country_region_id" IS NOT NULL
      AND "area_province_state_id" IS NOT NULL
      AND "area_city_id" IS NOT NULL
    )
  );

ALTER TABLE "technician_contacts"
  ADD CONSTRAINT "technician_contacts_address_check"
  CHECK ("address" IS NULL OR char_length("address") BETWEEN 1 AND 200);

ALTER TABLE "technician_contacts"
  ADD CONSTRAINT "technician_contacts_area_country_region_id_fkey"
  FOREIGN KEY ("area_country_region_id") REFERENCES "regions"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "technician_contacts"
  ADD CONSTRAINT "technician_contacts_area_province_state_id_fkey"
  FOREIGN KEY ("area_province_state_id") REFERENCES "regions"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE "technician_contacts"
  ADD CONSTRAINT "technician_contacts_area_city_id_fkey"
  FOREIGN KEY ("area_city_id") REFERENCES "regions"("id")
  ON DELETE RESTRICT ON UPDATE RESTRICT;

CREATE INDEX "technician_contacts_kind_city_idx"
  ON "technician_contacts"("kind", "area_city_id");

-- MigrationSelfCheck
DO $$
DECLARE
  actual_count INTEGER;
BEGIN
  SELECT count(*)::integer
  INTO actual_count
  FROM information_schema.columns
  WHERE table_schema = current_schema()
    AND table_name = 'technician_contacts'
    AND column_name IN (
      'area_country_region_id',
      'area_province_state_id',
      'area_city_id',
      'address'
    );
  IF actual_count <> 4 THEN
    RAISE EXCEPTION 'technician region migration invariant mismatch: columns';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM pg_constraint AS constraint_entry
  JOIN pg_class AS table_entry ON table_entry.oid = constraint_entry.conrelid
  JOIN pg_namespace AS namespace_entry ON namespace_entry.oid = table_entry.relnamespace
  WHERE namespace_entry.nspname = current_schema()
    AND table_entry.relname = 'technician_contacts'
    AND constraint_entry.conname IN (
      'technician_contacts_region_shape_check',
      'technician_contacts_address_check',
      'technician_contacts_area_country_region_id_fkey',
      'technician_contacts_area_province_state_id_fkey',
      'technician_contacts_area_city_id_fkey'
    );
  IF actual_count <> 5 THEN
    RAISE EXCEPTION 'technician region migration invariant mismatch: constraints';
  END IF;

  SELECT count(*)::integer
  INTO actual_count
  FROM pg_indexes
  WHERE schemaname = current_schema()
    AND tablename = 'technician_contacts'
    AND indexname = 'technician_contacts_kind_city_idx';
  IF actual_count <> 1 THEN
    RAISE EXCEPTION 'technician region migration invariant mismatch: index';
  END IF;
END;
$$;

COMMIT;
