BEGIN;

-- 把「千树DMS开发维护」加入公司全担类别；其余类别与结算方式的固定映射保持不变。
ALTER TABLE "operating_misc_expenses"
  DROP CONSTRAINT "operating_misc_expenses_category_mode_shape_check";

ALTER TABLE "operating_misc_expenses"
  ADD CONSTRAINT "operating_misc_expenses_category_mode_shape_check"
    CHECK (
      (
        "category" = 'OTHER'
        AND "settlement_mode" IN ('USER_COMPANY_SHARE', 'COMPANY_FULL', 'USER_FULL')
      )
      OR (
        "category" IN (
          'RENT_PROPERTY',
          'UTILITY_AIRCON_HEAT',
          'OFFICE_DRINKING_WATER',
          'DMS_DEVELOPMENT_MAINTENANCE'
        )
        AND "settlement_mode" = 'COMPANY_FULL'
      )
      OR (
        "category" IN (
          'AD_ACCOUNT_OPENING',
          'ACCOUNT_PAGE_BM_LINE',
          'UNBAN_CERTIFICATION',
          'REPAIR',
          'PUBLIC_VPN',
          'TAIWAN_ACCOUNT_TRANSFER',
          'MACHINE_VIEWING_SHARED'
        )
        AND "settlement_mode" = 'USER_COMPANY_SHARE'
      )
    );

-- 末尾自检：枚举值与类别-方式约束都必须包含新类别，否则整体回滚。
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_enum
    WHERE enumtypid = 'operating_misc_expense_category'::regtype
      AND enumlabel = 'DMS_DEVELOPMENT_MAINTENANCE'
  ) THEN
    RAISE EXCEPTION 'operating_misc_expense_category missing DMS_DEVELOPMENT_MAINTENANCE';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'operating_misc_expenses'::regclass
      AND conname = 'operating_misc_expenses_category_mode_shape_check'
      AND pg_get_constraintdef(oid) LIKE '%DMS_DEVELOPMENT_MAINTENANCE%'
  ) THEN
    RAISE EXCEPTION 'operating_misc_expenses_category_mode_shape_check missing DMS_DEVELOPMENT_MAINTENANCE';
  END IF;
END;
$$;

COMMIT;
