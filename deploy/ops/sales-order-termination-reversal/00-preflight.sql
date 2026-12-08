-- 撤销终止执行前只读预检。
-- 目标：确认三票仍处于可撤销状态，下游没有新增占用。
-- 任意计数非 0、状态不是 TERMINATED/IN_STORAGE、付款已作废或已存在撤销记录，都必须停止。
BEGIN READ ONLY;

WITH target AS (
  SELECT p.id AS part_id, p.shipment_no,
         po.id AS purchase_order_id, po.order_no AS purchase_no,
         so.id AS sales_order_id, so.order_no AS sales_no
  FROM purchase_order_parts p
  JOIN purchase_orders po ON po.id = p.purchase_order_id
  JOIN sales_orders so ON so.id = po.sales_order_id
  WHERE p.shipment_no IN (
    'PKG/20261201-01111',
    'PKG/20261201-01122',
    'PKG/20261201-01126'
  )
)
SELECT jsonb_pretty(jsonb_agg(x ORDER BY x->>'shipment_no'))
FROM (
  SELECT jsonb_build_object(
    'shipment_no', t.shipment_no,
    'sales_no', t.sales_no,
    'sales_status', so.order_status,
    'sales_fulfillment', so.fulfillment_status,
    'sales_version', so.version,
    'purchase_no', t.purchase_no,
    'purchase_status', po.order_status,
    'purchase_payment', po.payment_status,
    'part_status', p.status,
    'part_shipped', p.shipped_at IS NOT NULL,
    'part_received', p.warehouse_received_at IS NOT NULL,
    'part_loaded', p.loaded_at IS NOT NULL,
    'part_delivered', p.delivered_at IS NOT NULL,
    'ownership', (
      SELECT jsonb_build_object(
        'type', oc.owner_type,
        'sales_order_id', oc.owner_sales_order_id,
        'state', oc.state
      )
      FROM shipment_ownership_current oc
      WHERE oc.shipment_id = p.id
    ),
    'storage', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'id', sr.id,
        'status', sr.status,
        'cost_cny', sr.cost_snapshot->>'totalCostCny',
        'claimed_sales_order_id', sr.claimed_sales_order_id
      ) ORDER BY sr.created_at)
      FROM shipment_storage_records sr
      WHERE sr.shipment_id = p.id
    ), '[]'::jsonb),
    'cost_events', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'direction', ce.direction,
        'amount_cny', ce.amount_cny,
        'fund_posting_batch_ids', ce.fund_posting_batch_ids
      ) ORDER BY ce.occurred_at)
      FROM shipment_cost_events ce
      JOIN shipment_storage_records sr2 ON sr2.id = ce.storage_record_id
      WHERE sr2.shipment_id = p.id
    ), '[]'::jsonb),
    'purchase_payments', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'amount', pay.amount,
        'voided_at', pay.voided_at,
        'fund_posting_batch_id', pay.fund_posting_batch_id,
        'fund_reversal_batch_id', pay.fund_reversal_batch_id
      ) ORDER BY pay.paid_at)
      FROM purchase_order_payments pay
      WHERE pay.purchase_order_id = po.id
    ), '[]'::jsonb),
    'payables', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'type', pp.payment_type,
        'due_amount', pp.due_amount,
        'closed_at', pp.closed_at
      ))
      FROM purchase_order_payables pp
      WHERE pp.purchase_order_id = po.id
    ), '[]'::jsonb),
    'downstream', jsonb_build_object(
      'container_items', (
        SELECT count(*) FROM container_loading_items cli WHERE cli.shipment_id = p.id
      ),
      'slh_settlements', (
        SELECT count(*) FROM slh_reconciliation_settlements s
        WHERE s.shipment_no = p.shipment_no
           OR s.loading_item_id IN (
             SELECT cli.id FROM container_loading_items cli WHERE cli.shipment_id = p.id
           )
      ),
      'sea_express_rows', (
        (SELECT count(*) FROM slh_sea_express_rows r WHERE r.shipment_id = p.id)
        + (SELECT count(*) FROM youji_sea_express_rows r WHERE r.shipment_id = p.id)
      ),
      'sea_express_settlements', (
        (SELECT count(*) FROM slh_sea_express_settlements s
          JOIN slh_sea_express_rows r ON r.id = s.row_id WHERE r.shipment_id = p.id)
        + (SELECT count(*) FROM youji_sea_express_settlements s
          JOIN youji_sea_express_rows r ON r.id = s.row_id WHERE r.shipment_id = p.id)
      ),
      'packaging_pending_or_paid', (
        SELECT count(*) FROM packaging_cost_requests pc
        WHERE pc.shipment_id = p.id AND pc.status IN ('PENDING_PAYMENT', 'PAID')
      ),
      'claim_lines', (
        SELECT count(*) FROM shipment_claim_lines scl
        JOIN shipment_storage_records sr3 ON sr3.id = scl.storage_record_id
        WHERE sr3.shipment_id = p.id
      ),
      'pending_claim_requests', (
        SELECT count(*) FROM shipment_storage_claim_requests scr
        JOIN shipment_storage_records sr4 ON sr4.id = scr.storage_record_id
        WHERE sr4.shipment_id = p.id AND scr.status = 'PENDING'
      ),
      'storage_location_events', (
        SELECT count(*) FROM shipment_storage_location_events sle
        JOIN shipment_storage_records sr5 ON sr5.id = sle.storage_record_id
        WHERE sr5.shipment_id = p.id
      ),
      'warehouse_moves', (
        SELECT count(*) FROM shipment_warehouse_moves swm WHERE swm.shipment_id = p.id
      )
    ),
    'sales_payments_active', (
      SELECT count(*) FROM sales_order_payments sp
      WHERE sp.sales_order_id = so.id AND sp.voided_at IS NULL
    ),
    'sales_receipts_in_flight', (
      SELECT count(*) FROM sales_receipt_requests sr6
      WHERE sr6.sales_order_id = so.id
        AND sr6.status IN ('PENDING_REVIEW', 'PENDING_CONFIRM', 'PENDING_POSTING')
    ),
    'termination_reversals', (
      SELECT count(*) FROM sales_order_termination_reversals sor
      WHERE sor.sales_order_id = so.id
    )
  ) AS x
  FROM target t
  JOIN purchase_order_parts p ON p.id = t.part_id
  JOIN purchase_orders po ON po.id = t.purchase_order_id
  JOIN sales_orders so ON so.id = t.sales_order_id
) report;

COMMIT;
