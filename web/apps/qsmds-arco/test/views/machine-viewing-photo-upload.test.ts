import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 看机照片上传纯函数使用 Node.js 内置 runner 校验。
import test from 'node:test'
import {
  extractMachineViewingClipboardFiles,
  validateMachineViewingPhotoUploadBatch,
} from '../../src/utils/machine-viewing-photo-upload'

function uploadFile(name: string, type: string, size = 1024): File {
  return { name, type, size } as File
}

function clipboard(
  files: readonly File[],
  items: readonly { kind: string, file: File | null }[] = [],
) {
  return {
    files,
    items: items.map(item => ({
      kind: item.kind,
      getAsFile: () => item.file,
    })),
  }
}

test('看机照片批量选择校验数量与图片策略', () => {
  const valid = [
    uploadFile('one.jpg', 'image/jpeg'),
    uploadFile('two.png', 'image/png'),
    uploadFile('three.webp', 'image/webp'),
  ]

  const accepted = validateMachineViewingPhotoUploadBatch(valid, 0, 3)
  assert.deepEqual(accepted, { files: valid })

  assert.deepEqual(
    validateMachineViewingPhotoUploadBatch([valid[0]!], 2, 3),
    { files: [valid[0]!] },
  )
  assert.deepEqual(
    validateMachineViewingPhotoUploadBatch(valid, 0, 2),
    { error: 'too-many' },
  )
  assert.deepEqual(
    validateMachineViewingPhotoUploadBatch([valid[0]!], 3, 3),
    { error: 'too-many' },
  )
  assert.deepEqual(
    validateMachineViewingPhotoUploadBatch([], 0, 3),
    { files: [] },
  )
})

test('看机照片批量选择按单文件策略返回首个错误', () => {
  assert.deepEqual(
    validateMachineViewingPhotoUploadBatch(
      [uploadFile('fake.jpg', 'image/png')],
      0,
      3,
    ),
    { error: 'type' },
  )
  assert.deepEqual(
    validateMachineViewingPhotoUploadBatch(
      [uploadFile('empty.png', 'image/png', 0)],
      0,
      3,
    ),
    { error: 'empty' },
  )
  assert.deepEqual(
    validateMachineViewingPhotoUploadBatch(
      [uploadFile('large.webp', 'image/webp', 10 * 1024 * 1024 + 1)],
      0,
      3,
    ),
    { error: 'too-large' },
  )
})

test('粘贴上传从文件列表或剪贴板条目读取图片文件', () => {
  const first = uploadFile('first.png', 'image/png')
  const second = uploadFile('second.jpg', 'image/jpeg')

  assert.deepEqual(extractMachineViewingClipboardFiles(null), [])
  assert.deepEqual(
    extractMachineViewingClipboardFiles(clipboard([first, second])),
    [first, second],
  )
  assert.deepEqual(
    extractMachineViewingClipboardFiles(clipboard([], [
      { kind: 'string', file: null },
      { kind: 'file', file: first },
      { kind: 'file', file: null },
      { kind: 'file', file: second },
    ])),
    [first, second],
  )
  assert.deepEqual(
    extractMachineViewingClipboardFiles(clipboard([], [
      { kind: 'string', file: null },
    ])),
    [],
  )
})
