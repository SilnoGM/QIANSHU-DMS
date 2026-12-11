\set ON_ERROR_STOP on

-- 导出目标费用行作为人工回滚材料；只读，不修改数据库。
-- 输出到 psql 标准输出，由调用方重定向为 CSV 文件。
COPY (
  WITH repair_actions (bill_no, line_number, action, charge_type, currency_code, amount, new_currency) AS (
    VALUES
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
      ('CBILL/202612-31',  6, 'update_currency', 'WAITING',     'CNY', 1000.00, 'TWD')
  )
  SELECT
    c.id,
    c.line_id,
    c.charge_type,
    c.currency_code,
    c.amount,
    c.pricing_basis,
    c.source_remark_text,
    c.created_at,
    a.bill_no,
    a.line_number,
    a.action,
    a.new_currency
  FROM repair_actions a
  JOIN slh_bills b ON b.slh_bill_no = a.bill_no
  JOIN slh_bill_lines l ON l.bill_id = b.id AND l.line_number = a.line_number
  JOIN slh_bill_line_charges c
    ON c.line_id = l.id
   AND c.charge_type = a.charge_type::slh_bill_charge_type
   AND c.currency_code = a.currency_code
   AND c.amount = a.amount
  ORDER BY a.bill_no, a.line_number, c.charge_type, c.id
) TO STDOUT WITH (FORMAT csv, HEADER true);
