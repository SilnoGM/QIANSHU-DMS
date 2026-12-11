\set ON_ERROR_STOP on

-- 只读预检：创建的是会话级临时表，提交后自动删除，不修改任何业务数据。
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
    RAISE EXCEPTION '预检失败：动作数应为 13，实际 %', action_count;
  END IF;
  IF target_count <> 13 OR distinct_charge_count <> 13 THEN
    RAISE EXCEPTION '预检失败：每条动作必须命中唯一费用行（目标行 %，唯一费用行 %）', target_count, distinct_charge_count;
  END IF;

  SELECT count(*) INTO bad_count
  FROM repair_targets
  WHERE charge_id IS NULL OR reconciled_at IS NOT NULL OR fund_posted;
  IF bad_count <> 0 THEN
    RAISE EXCEPTION '预检失败：% 条目标行已核对/已入账或未命中费用行', bad_count;
  END IF;
END $$;

SELECT
  bill_no, line_number, action, charge_type, currency_code, amount, new_currency,
  charge_id, reconciled_at, fund_posted
FROM repair_targets
ORDER BY bill_no, line_number, charge_type;

COMMIT;
