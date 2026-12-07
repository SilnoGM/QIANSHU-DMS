-- 结算来源：区分「手动确认结算」与「自动对账」写入的结算记录。
-- 只服务于明细行切换器/核对记录的来源展示，不参与金额计算；历史记录统一回填 MANUAL。
--
-- 追加式留痕的生命周期触发器只允许 ACTIVE → SUPERSEDED 与 updated_at 变化，
-- 因此 origin 一经写入即不可改写（与其它快照列同一约束）。

CREATE TYPE "slh_reconciliation_settlement_origin" AS ENUM ('MANUAL', 'AUTO');

ALTER TABLE "slh_reconciliation_settlements"
  ADD COLUMN "origin" "slh_reconciliation_settlement_origin" NOT NULL DEFAULT 'MANUAL';

DO $$
DECLARE
  origin_column record;
BEGIN
  SELECT data_type, udt_name, is_nullable, column_default
    INTO origin_column
    FROM information_schema.columns
   WHERE table_schema = current_schema()
     AND table_name = 'slh_reconciliation_settlements'
     AND column_name = 'origin';

  IF origin_column.udt_name <> 'slh_reconciliation_settlement_origin'
    OR origin_column.is_nullable <> 'NO'
    OR origin_column.column_default IS NULL THEN
    RAISE EXCEPTION 'slh settlement origin column is not shaped as expected';
  END IF;
END $$;
