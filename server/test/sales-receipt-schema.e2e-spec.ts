import { Client } from 'pg'
import { randomUUID } from 'node:crypto'
import { createReceiptTestDatabase } from './fixtures/receipt-test-database'
import { insertFixture, insertRequest } from './fixtures/sales-receipt-schema.fixture'


async function rejectsConstraint(client: Client, action: () => Promise<unknown>, constraint: string) {
  await client.query('SAVEPOINT receipt_expected_failure')
  let failure: unknown
  try { await action(); await client.query('SET CONSTRAINTS ALL IMMEDIATE') } catch (error) { failure = error }
  await client.query('ROLLBACK TO SAVEPOINT receipt_expected_failure')
  expect(failure).toMatchObject({ code: '23514', constraint })
}

describe('sales receipt migration with isolated PostgreSQL', () => {
  let database: Awaited<ReturnType<typeof createReceiptTestDatabase>>
  let client: Client
  beforeAll(async () => {
    if (!process.env.DATABASE_URL) throw new Error('DATABASE_URL is required')
    database = await createReceiptTestDatabase()
    client = new Client({ connectionString: database.databaseUrl })
    await client.connect()
  })
  afterAll(async () => { await client.end(); await database.close() })

  it('creates the immutable receipt queue and assignable finance permissions', async () => {
    const table = await client.query<{ name: string | null }>("SELECT to_regclass('public.sales_receipt_requests')::text AS name")
    expect(table.rows[0].name).toBe('sales_receipt_requests')
    const permissions = await client.query("SELECT code, system_only FROM permissions WHERE code LIKE 'sales-receipts:%' ORDER BY code")
    expect(permissions.rows).toEqual([
      { code: 'sales-receipts:read', system_only: false },
      { code: 'sales-receipts:review', system_only: false },
      { code: 'sales-receipts:void', system_only: false },
    ])
    const sources = await client.query(`SELECT type.code FROM fund_business_sources source
      JOIN fund_business_source_posting_types allowed ON allowed.business_source_id = source.id
      JOIN fund_posting_types type ON type.id = allowed.posting_type_id
      WHERE source.code = 'SALES_RECEIPT'`)
    expect(sources.rows).toEqual([{ code: 'ORDER_SETTLEMENT' }])
  })

  it('requires final transaction consistency for receipts and formal payments', async () => {
    const guards = await client.query(`SELECT tgname, tgdeferrable, tginitdeferred FROM pg_trigger
      WHERE tgname IN ('sales_receipt_requests_consistency_trigger', 'sales_order_payments_receipt_consistency_trigger') ORDER BY tgname`)
    expect(guards.rows).toEqual([
      { tgname: 'sales_order_payments_receipt_consistency_trigger', tgdeferrable: true, tginitdeferred: true },
      { tgname: 'sales_receipt_requests_consistency_trigger', tgdeferrable: true, tginitdeferred: true },
    ])
  })
  it('preserves rejected evidence and refuses deletion, mutation, incomplete approval, and legacy bypass', async () => {
    await client.query('BEGIN')
    try {
      const fixture = await insertFixture(client)
      const id = await insertRequest(client, fixture)
      await client.query('SET CONSTRAINTS ALL IMMEDIATE')
      await client.query('SET CONSTRAINTS ALL DEFERRED')
      await rejectsConstraint(client, () => client.query('DELETE FROM sales_receipt_requests WHERE id=$1', [id]), 'sales_receipt_requests_immutable_check')
      await rejectsConstraint(client, () => client.query('UPDATE sales_receipt_requests SET amount=200 WHERE id=$1', [id]), 'sales_receipt_requests_immutable_check')
      await rejectsConstraint(client, () => client.query(`UPDATE sales_receipt_requests SET status='APPROVED',version=2,reviewed_at=clock_timestamp(),reviewed_by_user_id=$2 WHERE id=$1`, [id, fixture.userId]), 'sales_receipt_requests_transition_check')
      await rejectsConstraint(client, () => client.query(`INSERT INTO sales_order_payments (sales_order_id,payment_type,amount,received_at,created_by_user_id,origin) VALUES ($1,'DEPOSIT',100,CURRENT_TIMESTAMP,$2,'LEGACY')`, [fixture.salesOrderId,fixture.userId]), 'sales_order_payments_review_required_check')
      await rejectsConstraint(client, () => client.query(`UPDATE sales_receipt_requests SET status='REJECTED',version=2,reviewed_at=clock_timestamp(),reviewed_by_user_id=$2,review_remark=NULL WHERE id=$1`, [id,fixture.userId]), 'sales_receipt_requests_state_check')
      // 三步流转只允许前进一步：跳过待确认直接进待入账由触发器拦下。
      await rejectsConstraint(client, () => client.query(`UPDATE sales_receipt_requests SET status='PENDING_POSTING',version=2,voucher_sent_by_user_id=$2,voucher_sent_at=clock_timestamp(),confirmed_by_user_id=$2,confirmed_at=clock_timestamp() WHERE id=$1`, [id,fixture.userId]), 'sales_receipt_requests_transition_check')
      // 版本必须逐次递增，不能借一次更新跳过中间版本。
      await rejectsConstraint(client, () => client.query(`UPDATE sales_receipt_requests SET status='REJECTED',version=3,reviewed_at=clock_timestamp(),reviewed_by_user_id=$2,review_remark='跳版本' WHERE id=$1`, [id,fixture.userId]), 'sales_receipt_requests_version_check')
      // 进入待确认必须同时写入发送水单的处理人与时间。
      await rejectsConstraint(client, () => client.query(`UPDATE sales_receipt_requests SET status='PENDING_CONFIRM',version=2 WHERE id=$1`, [id]), 'sales_receipt_requests_state_check')
      await client.query(`UPDATE sales_receipt_requests SET status='REJECTED',version=2,reviewed_at=clock_timestamp(),reviewed_by_user_id=$2,review_remark='凭证信息需核对' WHERE id=$1`, [id,fixture.userId])
      await client.query('SET CONSTRAINTS ALL IMMEDIATE')
      const media = await client.query<{ status: string }>('SELECT status FROM media_assets WHERE id=$1',[fixture.assetId])
      expect(media.rows[0].status).toBe('READY')
      await rejectsConstraint(client, () => client.query(`UPDATE media_assets SET status='TRASHED', deleted_at=clock_timestamp(), retention_until=clock_timestamp()+interval '30 days' WHERE id=$1`, [fixture.assetId]), 'sales_receipt_requests_voucher_ready_check')
    } finally { await client.query('ROLLBACK') }
  })

  it('walks pending-send to pending-confirm to pending-posting under the trigger', async () => {
    await client.query('BEGIN')
    try {
      const fixture = await insertFixture(client)
      const id = await insertRequest(client, fixture)
      await client.query('SET CONSTRAINTS ALL IMMEDIATE')
      await client.query('SET CONSTRAINTS ALL DEFERRED')
      await client.query(`UPDATE sales_receipt_requests SET status='PENDING_CONFIRM',version=2,voucher_sent_by_user_id=$2,voucher_sent_at=clock_timestamp() WHERE id=$1`, [id, fixture.userId])
      await client.query(`UPDATE sales_receipt_requests SET status='PENDING_POSTING',version=3,confirmed_by_user_id=$2,confirmed_at=clock_timestamp() WHERE id=$1`, [id, fixture.userId])
      const row = await client.query<{ status: string, version: number }>('SELECT status, version FROM sales_receipt_requests WHERE id=$1', [id])
      expect(row.rows[0]).toEqual({ status: 'PENDING_POSTING', version: 3 })
      // 待入账仍然占用订单额度：再提交一笔让合计超过应收，必须被延迟一致性触发器拦下。
      const secondAssetId = randomUUID()
      await client.query(`INSERT INTO media_assets (id, media_type, status, object_key, original_filename,
        mime_type, size_bytes, checksum_sha256, width, height, created_by_user_id)
        VALUES ($1, 'IMAGE', 'READY', $2, 'second.png', 'image/png', 128, $3, 10, 10, $4)`,
      [secondAssetId, `receipt-fixture/${secondAssetId}.png`, 'a'.repeat(64), fixture.userId])
      await rejectsConstraint(client, () => insertRequest(client, fixture, '950', secondAssetId), 'sales_receipt_requests_reserved_amount_check')
    } finally { await client.query('ROLLBACK') }
  })

  it('cancels only pending-send or pending-confirm with reason and allows resubmission from cancelled', async () => {
    await client.query('BEGIN')
    try {
      const entryFixture = await insertFixture(client)
      const confirmFixture = await insertFixture(client)
      const entryId = await insertRequest(client, entryFixture)
      const confirmId = await insertRequest(client, confirmFixture, '200')
      await client.query('SET CONSTRAINTS ALL IMMEDIATE')
      await client.query('SET CONSTRAINTS ALL DEFERRED')
      // 取消原因必填，且必须由取消人/时间与状态证据共同构成。
      await rejectsConstraint(client, () => client.query(`UPDATE sales_receipt_requests SET status='CANCELLED',version=2,cancelled_by_user_id=$2,cancelled_at=clock_timestamp() WHERE id=$1`, [entryId, entryFixture.userId]), 'sales_receipt_requests_state_check')
      await rejectsConstraint(client, () => client.query(`UPDATE sales_receipt_requests SET status='CANCELLED',version=2,cancelled_by_user_id=$2,cancelled_at=clock_timestamp(),cancel_reason='   ' WHERE id=$1`, [entryId, entryFixture.userId]), 'sales_receipt_requests_state_check')
      await rejectsConstraint(client, () => client.query(`UPDATE sales_receipt_requests SET status='CANCELLED',version=3,cancelled_by_user_id=$2,cancelled_at=clock_timestamp(),cancel_reason='信息录错' WHERE id=$1`, [entryId, entryFixture.userId]), 'sales_receipt_requests_version_check')
      await rejectsConstraint(client, () => client.query(`UPDATE sales_receipt_requests SET status='CANCELLED',version=2,cancelled_by_user_id=$2,cancelled_at=clock_timestamp(),cancel_reason='信息录错',amount=200 WHERE id=$1`, [entryId, entryFixture.userId]), 'sales_receipt_requests_immutable_check')
      await client.query(`UPDATE sales_receipt_requests SET status='CANCELLED',version=2,cancelled_by_user_id=$2,cancelled_at=clock_timestamp(),cancel_reason='信息录错' WHERE id=$1`, [entryId, entryFixture.userId])
      // 已取消申请不再占用订单额度：重提复用凭证必须挂在 resubmitted_from_id 上。
      const resubmittedId = await insertRequest(client, entryFixture, '100', entryFixture.assetId, entryId)
      await client.query('SET CONSTRAINTS ALL IMMEDIATE')
      expect(resubmittedId).toBeTruthy()
      // 待确认取消保留水单处理证据。
      await client.query('SET CONSTRAINTS ALL DEFERRED')
      await client.query(`UPDATE sales_receipt_requests SET status='PENDING_CONFIRM',version=2,voucher_sent_by_user_id=$2,voucher_sent_at=clock_timestamp() WHERE id=$1`, [confirmId, confirmFixture.userId])
      await client.query(`UPDATE sales_receipt_requests SET status='CANCELLED',version=3,cancelled_by_user_id=$2,cancelled_at=clock_timestamp(),cancel_reason='客户撤回' WHERE id=$1`, [confirmId, confirmFixture.userId])
      const cancelled = await client.query<{ status: string, voucher_sent_by_user_id: string, cancel_reason: string }>('SELECT status, voucher_sent_by_user_id, cancel_reason FROM sales_receipt_requests WHERE id=$1', [confirmId])
      expect(cancelled.rows[0]).toEqual({ status: 'CANCELLED', voucher_sent_by_user_id: confirmFixture.userId, cancel_reason: '客户撤回' })
      // 待入账已确认到账，不能在订单侧取消。
      const postingFixture = await insertFixture(client)
      const postingId = await insertRequest(client, postingFixture, '300')
      await client.query(`UPDATE sales_receipt_requests SET status='PENDING_CONFIRM',version=2,voucher_sent_by_user_id=$2,voucher_sent_at=clock_timestamp() WHERE id=$1`, [postingId, postingFixture.userId])
      await client.query(`UPDATE sales_receipt_requests SET status='PENDING_POSTING',version=3,confirmed_by_user_id=$2,confirmed_at=clock_timestamp() WHERE id=$1`, [postingId, postingFixture.userId])
      await rejectsConstraint(client, () => client.query(`UPDATE sales_receipt_requests SET status='CANCELLED',version=4,cancelled_by_user_id=$2,cancelled_at=clock_timestamp(),cancel_reason='误操作' WHERE id=$1`, [postingId, postingFixture.userId]), 'sales_receipt_requests_transition_check')
    } finally { await client.query('ROLLBACK') }
  })

  it('rejects a pending reservation beyond receivable without creating a formal payment', async () => {
    await client.query('BEGIN')
    try {
      const fixture = await insertFixture(client)
      await rejectsConstraint(client, () => insertRequest(client,fixture,'1001'), 'sales_receipt_requests_reserved_amount_check')
      const result = await client.query<{ count: number }>('SELECT count(*)::int AS count FROM sales_order_payments WHERE sales_order_id=$1',[fixture.salesOrderId])
      expect(result.rows[0].count).toBe(0)
    } finally { await client.query('ROLLBACK') }
  })

  it('pre-creates a disabled finance group channel for receipt cancellation notices', async () => {
    const channels = await client.query(`SELECT channel, send_method, enabled, target_mode, target_config, quiet_hours, allow_sensitive
      FROM notification_event_channels WHERE event_type = 'SALES_RECEIPT_CANCELLED'`)
    expect(channels.rows).toEqual([{
      channel: 'WECOM',
      send_method: 'ROBOT',
      enabled: false,
      target_mode: 'GROUP',
      target_config: { targetKeys: [] },
      quiet_hours: null,
      allow_sensitive: true,
    }])
  })

})
