-- 撤销终止执行后只读验证。
-- 目标：确认三票完成「撤销终止 → 误建采购链纠正 → 取消销售单」，且资金/审计留痕完整。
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
    'part_facts_cleared', (
      p.shipped_at IS NULL
      AND p.warehouse_received_at IS NULL
      AND p.loaded_at IS NULL
      AND p.delivered_at IS NULL
    ),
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
        'termination_reversal_records', (
          SELECT count(*) FROM sales_order_termination_reversal_records trr
          WHERE trr.storage_record_id = sr.id
        )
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
    'fund_batches', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'batch_no', b.batch_no,
        'kind', b.kind,
        'amount', b.business_amount,
        'consumer', b.consumer_code,
        'reversal_of_batch_id', b.reversal_of_batch_id
      ) ORDER BY b.posted_at)
      FROM fund_posting_batches b
      WHERE b.id IN (
        SELECT jsonb_array_elements_text(ce2.fund_posting_batch_ids)::uuid
        FROM shipment_cost_events ce2
        JOIN shipment_storage_records sr3 ON sr3.id = ce2.storage_record_id
        WHERE sr3.shipment_id = p.id
      )
    ), '[]'::jsonb),
    'fund_batch_net_cny', (
      SELECT COALESCE(sum(b.business_amount), 0)::text
      FROM fund_posting_batches b
      WHERE b.id IN (
        SELECT jsonb_array_elements_text(ce3.fund_posting_batch_ids)::uuid
        FROM shipment_cost_events ce3
        JOIN shipment_storage_records sr4 ON sr4.id = ce3.storage_record_id
        WHERE sr4.shipment_id = p.id
      )
    ),
    'purchase_payments', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'amount', pay.amount,
        'voided_at', pay.voided_at,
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
    'termination_reversal', (
      SELECT jsonb_build_object(
        'id', sor.id,
        'applied_at', sor.applied_at,
        'reversal_fund_batches', (
          SELECT jsonb_agg(trr.reversal_fund_batch_id)
          FROM sales_order_termination_reversal_records trr
          WHERE trr.reversal_id = sor.id
        )
      )
      FROM sales_order_termination_reversals sor
      WHERE sor.sales_order_id = so.id
    ),
    'audit', COALESCE((
      SELECT jsonb_object_agg(event_type, event_count)
      FROM (
        SELECT a.event_type::text AS event_type, count(*) AS event_count
        FROM audit_events a
        WHERE a.event_type IN (
          'SALES_ORDER_TERMINATION_REVERSED',
          'SHIPMENT_STORAGE_VOIDED',
          'PURCHASE_ORDER_PAYMENT_VOIDED',
          'FUND_POSTING_REVERSED',
          'PURCHASE_ORDER_CORRECTION_APPLIED'
        )
          AND (
            a.target_id = so.id::text
            OR a.target_id IN (
              SELECT sr5.id::text FROM shipment_storage_records sr5 WHERE sr5.shipment_id = p.id
            )
            OR a.target_id IN (
              SELECT pay2.id::text FROM purchase_order_payments pay2 WHERE pay2.purchase_order_id = po.id
            )
          )
        GROUP BY a.event_type
      ) events
    ), '{}'::jsonb),
    'residual', jsonb_build_object(
      'active_purchase_orders', (
        SELECT count(*) FROM purchase_orders po2
        WHERE po2.sales_order_id = so.id AND po2.order_status <> 'CANCELLED'
      ),
      'storage_in_storage', (
        SELECT count(*) FROM shipment_storage_records sr6
        WHERE sr6.shipment_id = p.id AND sr6.status = 'IN_STORAGE'
      ),
      'sales_payments_active', (
        SELECT count(*) FROM sales_order_payments sp
        WHERE sp.sales_order_id = so.id AND sp.voided_at IS NULL
      ),
      'sales_receipts_in_flight', (
        SELECT count(*) FROM sales_receipt_requests sr7
        WHERE sr7.sales_order_id = so.id
          AND sr7.status IN ('PENDING_REVIEW', 'PENDING_CONFIRM', 'PENDING_POSTING')
      )
    )
  ) AS x
  FROM target t
  JOIN purchase_order_parts p ON p.id = t.part_id
  JOIN purchase_orders po ON po.id = t.purchase_order_id
  JOIN sales_orders so ON so.id = t.sales_order_id
) report;

-- 三票汇总：全部为 true 才算通过。
WITH target_sales AS (
  SELECT DISTINCT so.id, so.order_no
  FROM sales_orders so
  JOIN purchase_orders po ON po.sales_order_id = so.id
  JOIN purchase_order_parts p ON p.purchase_order_id = po.id
  WHERE p.shipment_no IN (
    'PKG/20261201-01111',
    'PKG/20261201-01122',
    'PKG/20261201-01126'
  )
)
SELECT jsonb_pretty(jsonb_build_object(
  'sales_orders', (
    SELECT jsonb_object_agg(order_no, order_status)
    FROM (
      SELECT so.order_no, so.order_status
      FROM sales_orders so
      JOIN target_sales ts ON ts.id = so.id
    ) rows
  ),
  'all_sales_cancelled', (
    SELECT count(*) = 3 FROM sales_orders so
    JOIN target_sales ts ON ts.id = so.id
    WHERE so.order_status = 'CANCELLED'
  ),
  'all_purchases_cancelled', (
    SELECT count(*) = 3 FROM purchase_orders po
    JOIN target_sales ts ON ts.id = po.sales_order_id
    WHERE po.order_status = 'CANCELLED'
  ),
  'all_parts_cancelled_and_cleared', (
    SELECT count(*) = 3
    FROM purchase_order_parts p
    JOIN purchase_orders po ON po.id = p.purchase_order_id
    JOIN target_sales ts ON ts.id = po.sales_order_id
    WHERE p.status = 'CANCELLED'
      AND p.shipped_at IS NULL
      AND p.warehouse_received_at IS NULL
      AND p.loaded_at IS NULL
      AND p.delivered_at IS NULL
  ),
  'all_payments_voided', (
    SELECT count(*) = 0
    FROM purchase_order_payments pay
    JOIN purchase_orders po ON po.id = pay.purchase_order_id
    JOIN target_sales ts ON ts.id = po.sales_order_id
    WHERE pay.voided_at IS NULL
  ),
  'all_payables_closed', (
    SELECT count(*) = 0
    FROM purchase_order_payables pp
    JOIN purchase_orders po ON po.id = pp.purchase_order_id
    JOIN target_sales ts ON ts.id = po.sales_order_id
    WHERE pp.closed_at IS NULL
  ),
  'all_storage_voided', (
    SELECT count(*) = 0
    FROM shipment_storage_records sr
    JOIN purchase_order_parts p ON p.id = sr.shipment_id
    JOIN purchase_orders po ON po.id = p.purchase_order_id
    JOIN target_sales ts ON ts.id = po.sales_order_id
    WHERE sr.status <> 'VOIDED'
  ),
  'termination_reversals', (
    SELECT count(*) FROM sales_order_termination_reversals sor
    JOIN target_sales ts ON ts.id = sor.sales_order_id
    WHERE sor.applied_at IS NOT NULL
  ),
  'no_active_sales_payments', (
    SELECT count(*) = 0
    FROM sales_order_payments sp
    JOIN target_sales ts ON ts.id = sp.sales_order_id
    WHERE sp.voided_at IS NULL
  ),
  'no_in_flight_receipts', (
    SELECT count(*) = 0
    FROM sales_receipt_requests sr
    JOIN target_sales ts ON ts.id = sr.sales_order_id
    WHERE sr.status IN ('PENDING_REVIEW', 'PENDING_CONFIRM', 'PENDING_POSTING')
  )
)) AS summary;

COMMIT;
