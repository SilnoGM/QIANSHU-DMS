import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
// eslint-disable-next-line test/no-import-node-test -- 运营杂费新增页页面契约使用 Node.js 内置 runner。
import test from 'node:test'

const DIR = new URL('../../src/views/workbenches/operating-misc-expenses/', import.meta.url)

test('运营杂费列表新增按钮改为进入独立新增页，弹窗文件已移除', async () => {
  const source = await readFile(new URL('index.vue', DIR), 'utf8')
  assert.equal(source.includes('CreateModal'), false)
  assert.equal(source.includes('./create-modal.vue'), false)
  assert.match(source, /router\.push\(\{\s*name: 'qsFinanceRealtimeOperatingMiscExpenseCreate'\s*\}\)/u)
  assert.match(source, /auth\('operating-misc-expenses:create'\)/u)
  await assert.rejects(readFile(new URL('create-modal.vue', DIR), 'utf8'), /ENOENT/u)
})

test('运营杂费新增页使用页面骨架并在提交成功后返回列表', async () => {
  const source = await readFile(new URL('create.vue', DIR), 'utf8')
  assert.match(source, /defineOptions\(\{ name: 'FinanceOperatingMiscExpenseCreate' \}\)/u)
  assert.match(source, /<FaPageHeader[\s\S]*?operatingMisc\.create\.title/u)
  assert.match(source, /<FaPageMain/u)
  assert.match(source, /<FaFixedBar/u)
  assert.equal(source.includes('QsGenericModal'), false)
  assert.match(source, /operatingMiscExpensesApi\.options\(/u)
  assert.match(source, /operatingMiscExpensesApi\.create\(payload, createKey\)/u)
  assert.match(source, /operatingMiscExpensesApi\.uploadProof\(/u)
  assert.match(source, /const createKey = crypto\.randomUUID\(\)/u)
  assert.match(source, /toast\.success\(t\('operatingMisc\.toast\.created'\)\)/u)
  assert.match(source, /router\.replace\(\{\s*name: 'qsFinanceRealtimeOperatingMiscExpenses'\s*\}\)/u)
  const submit = source.slice(source.indexOf('async function submit'), source.indexOf('function goBack'))
  assert.match(submit, /let succeeded = false/u)
  assert.ok(submit.indexOf('submitting.value = false') < submit.indexOf('router.replace'), '成功跳转必须晚于释放 submitting')
  assert.match(source, /onBeforeRouteLeave\(\(\) => \{[\s\S]*?if \(submitting\.value \|\| uploading\.value\)[\s\S]*?return false/u)
  assert.match(source, /t\('operatingMisc\.error\.noCreatePermission'\)/u)
})
