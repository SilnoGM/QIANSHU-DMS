\set ON_ERROR_STOP on

-- 单事务修复派生费用行。只动 slh_bill_line_charges，不动账单/明细证据。
BEGIN;

CREATE TEMP TABLE repair_actions (
  bill_no text NOT NULL,
  line_number integer NOT NULL,
  action text NOT NULL CHECK (action IN ('delete', 'update_currency')),
  charge_type text NOT NULL,
  currency_code text NOT NULL,
  amount numeric(30, 2) NOT NULL,
  new_currency text
) ON COMMIT DROP;

INSERT INTO repair_actions (bill_no, line_number, action, charge_type, currency_code, amount, new_currency) VALUES
  ('CBILL/202612-06', 25, 'delete', 'HEAVY_CARGO', 'CNY', 100.00, NULL),
  ('CBILL/202612-06', 26, 'delete', 'HEAVY_CARGO', 'CNY', 100.00, NULL),
  ('CBILL/202612-06', 28, 'delete', 'HEAVY_CARGO', 'CNY', 100.00, NULL),
  ('CBILL/202612-26',  8, 'delete', 'HEAVY_CARGO', 'CNY', 100.00, NULL),
  ('CBILL/202612-26',  9, 'delete', 'HEAVY_CARGO', 'CNY', 100.00, NULL),
  ('CBILL/202612-26', 10, 'delete', 'HEAVY_CARGO', 'CNY', 100.00, NULL),
  ('CBILL/202612-26', 11, 'delete', 'HEAVY_CARGO', 'CNY', 100.00, NULL),
  ('CBILL/202612-26', 13, 'delete', 'HEAVY_CARGO', 'CNY', 100.00, NULL),
  ('CBILL/202612-29', 14, 'delete', 'HEAVY_CARGO', 'CNY', 100.00, NULL),
  ('CBILL/202612-01',  4, 'delete', 'HEAVY_CARGO', 'CNY', 100.00, NULL),
  ('CBILL/202612-01',  4, 'delete', 'OTHER',       'TWD', 2800.00, NULL),
  ('CBILL/202612-14',  3, 'update_currency', 'REMOTE_AREA', 'CNY', 2000.00, 'TWD'),
  ('CBILL/202612-31',  6, 'update_currency', 'WAITING',     'CNY', 1000.00, 'TWD');

CREATE TEMP TABLE repair_targets ON COMMIT DROP AS
SELECT
  a.bill_no,
  a.line_number,
  a.action,
  a.charge_type,
  a.currency_code,
  a.amount,
  a.new_currency,
  b.id AS bill_id,
  l.id AS line_id,
  l.reconciled_at,
  c.id AS charge_id,
  EXISTS (
    SELECT 1
    FROM slh_reconciliation_batch_lines m
    WHERE m.line_id = l.id AND m.fund_posted_at IS NOT NULL
  ) AS fund_posted
FROM repair_actions a
JOIN slh_bills b ON b.slh_bill_no = a.bill_no
JOIN slh_bill_lines l ON l.bill_id = b.id AND l.line_number = a.line_number
LEFT JOIN slh_bill_line_charges c
  ON c.line_id = l.id
 AND c.charge_type = a.charge_type::slh_bill_charge_type
 AND c.currency_code = a.currency_code
 AND c.amount = a.amount;

-- 写前断言：目标行必须唯一命中、未核对、未入账。
DO $$
DECLARE
  action_count integer;
  target_count integer;
  distinct_charge_count integer;
  bad_count integer;
BEGIN
  SELECT count(*) INTO action_count FROM repair_actions;
  SELECT count(*) INTO target_count FROM repair_targets;
  SELECT count(DISTINCT charge_id) INTO distinct_charge_count FROM repair_targets;

  IF action_count <> 13 THEN
    RAISE EXCEPTION '修复失败：动作数应为 13，实际 %', action_count;
  END IF;
  IF target_count <> 13 OR distinct_charge_count <> 13 THEN
    RAISE EXCEPTION '修复失败：每条动作必须命中唯一费用行（目标行 %，唯一费用行 %）', target_count, distinct_charge_count;
  END IF;

  SELECT count(*) INTO bad_count
  FROM repair_targets
  WHERE charge_id IS NULL OR reconciled_at IS NOT NULL OR fund_posted;
  IF bad_count <> 0 THEN
    RAISE EXCEPTION '修复失败：% 条目标行已核对/已入账或未命中费用行', bad_count;
  END IF;
END $$;

SELECT
  bill_no, line_number, action, charge_type, currency_code, amount, new_currency, charge_id
FROM repair_targets
ORDER BY bill_no, line_number, charge_type;

-- 派生费用行有不可变触发器；只在本事务内临时停用，提交/回滚后自动恢复。
ALTER TABLE slh_bill_line_charges DISABLE TRIGGER slh_bill_line_charges_immutable_trigger;

DELETE FROM slh_bill_line_charges c
USING repair_targets t
WHERE c.id = t.charge_id
  AND t.action = 'delete';

UPDATE slh_bill_line_charges c
SET currency_code = t.new_currency
FROM repair_targets t
WHERE c.id = t.charge_id
  AND t.action = 'update_currency';

-- 写后断言：删除的行已不存在、改币种的行已切到目标币种、受影响账单的费用拆解与票面列一致。
DO $$
DECLARE
  bad_count integer;
BEGIN
  SELECT count(*) INTO bad_count
  FROM slh_bill_line_charges c
  JOIN repair_targets t ON t.charge_id = c.id
  WHERE t.action = 'delete';
  IF bad_count <> 0 THEN
    RAISE EXCEPTION '修复失败：仍有 % 条待删除的费用行', bad_count;
  END IF;

  SELECT count(*) INTO bad_count
  FROM slh_bill_line_charges c
  JOIN repair_targets t ON t.charge_id = c.id
  WHERE t.action = 'update_currency'
    AND c.currency_code <> t.new_currency;
  IF bad_count <> 0 THEN
    RAISE EXCEPTION '修复失败：仍有 % 条费用行币种未更新', bad_count;
  END IF;

  WITH affected AS (
    SELECT DISTINCT bill_no FROM repair_actions
  ), agg AS (
    SELECT
      c.line_id,
      sum(c.amount) FILTER (WHERE c.currency_code = 'CNY') AS cny,
      sum(c.amount) FILTER (WHERE c.currency_code = 'TWD') AS twd
    FROM slh_bill_line_charges c
    GROUP BY c.line_id
  )
  SELECT count(*) INTO bad_count
  FROM slh_bill_lines l
  JOIN slh_bills b ON b.id = l.bill_id
  LEFT JOIN agg a ON a.line_id = l.id
  WHERE b.slh_bill_no IN (SELECT bill_no FROM affected)
    AND (
      coalesce(a.cny, 0) <> coalesce(l.surcharge_amount_cny, 0)
      OR coalesce(a.twd, 0) <> coalesce(l.ntd_surcharge_amount_twd, 0)
    );
  IF bad_count <> 0 THEN
    RAISE EXCEPTION '修复失败：受影响账单仍有 % 行费用拆解与票面列不一致', bad_count;
  END IF;
END $$;

ALTER TABLE slh_bill_line_charges ENABLE TRIGGER slh_bill_line_charges_immutable_trigger;

SELECT
  (SELECT count(*) FROM repair_targets WHERE action = 'delete') AS planned_deletes,
  (SELECT count(*) FROM repair_targets WHERE action = 'update_currency') AS planned_currency_updates;

COMMIT;
