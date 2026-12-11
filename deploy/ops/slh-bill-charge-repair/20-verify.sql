\set ON_ERROR_STOP on

-- 修复后验证：第一条查询应返回 0 行；第二条查询列出 12 条目标行的最终拆解。
WITH agg AS (
  SELECT
    c.line_id,
    sum(c.amount) FILTER (WHERE c.currency_code = 'CNY') AS cny,
    sum(c.amount) FILTER (WHERE c.currency_code = 'TWD') AS twd
  FROM slh_bill_line_charges c
  GROUP BY c.line_id
)
SELECT
  b.slh_bill_no,
  l.line_number,
  l.surcharge_amount_cny,
  l.ntd_surcharge_amount_twd,
  a.cny AS cny_charges,
  a.twd AS twd_charges
FROM slh_bill_lines l
JOIN slh_bills b ON b.id = l.bill_id
LEFT JOIN agg a ON a.line_id = l.id
WHERE b.superseded_by_id IS NULL
  AND (
    coalesce(a.cny, 0) <> coalesce(l.surcharge_amount_cny, 0)
    OR coalesce(a.twd, 0) <> coalesce(l.ntd_surcharge_amount_twd, 0)
  )
ORDER BY b.slh_bill_no, l.line_number;

WITH targets (bill_no, line_number) AS (
  VALUES
    ('CBILL/202612-06', 25),
    ('CBILL/202612-06', 26),
    ('CBILL/202612-06', 28),
    ('CBILL/202612-26',  8),
    ('CBILL/202612-26',  9),
    ('CBILL/202612-26', 10),
    ('CBILL/202612-26', 11),
    ('CBILL/202612-26', 13),
    ('CBILL/202612-29', 14),
    ('CBILL/202612-01',  4),
    ('CBILL/202612-14',  3),
    ('CBILL/202612-31',  6)
)
SELECT
  t.bill_no,
  t.line_number,
  l.surcharge_amount_cny,
  l.ntd_surcharge_amount_twd,
  sum(c.amount) FILTER (WHERE c.currency_code = 'CNY') AS cny_charges,
  sum(c.amount) FILTER (WHERE c.currency_code = 'TWD') AS twd_charges
FROM targets t
JOIN slh_bills b ON b.slh_bill_no = t.bill_no
JOIN slh_bill_lines l ON l.bill_id = b.id AND l.line_number = t.line_number
LEFT JOIN slh_bill_line_charges c ON c.line_id = l.id
GROUP BY t.bill_no, t.line_number, l.surcharge_amount_cny, l.ntd_surcharge_amount_twd
ORDER BY t.bill_no, t.line_number;
