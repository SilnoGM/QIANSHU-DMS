import type { UploadImageFailure } from './image-upload-rules'
import { validateUploadImage } from './image-upload-rules'

export type MachineViewingPhotoUploadError = 'too-many' | UploadImageFailure

export interface MachineViewingClipboardDataLike {
  readonly files?: ArrayLike<File>
  readonly items?: ArrayLike<{
    readonly kind: string
    readonly getAsFile: () => File | null
  }>
}

/**
 * 点击选择、拖入与粘贴共用同一份批量校验：
 * 先校验剩余数量，再按单文件策略逐张校验，任一张无效即整批拒绝并返回原因。
 */
export function validateMachineViewingPhotoUploadBatch(
  files: readonly File[],
  currentCount: number,
  maxCount: number,
): { readonly files: File[] } | { readonly error: MachineViewingPhotoUploadError } {
  if (files.length === 0) {
    return { files: [] }
  }
  if (currentCount >= maxCount || currentCount + files.length > maxCount) {
    return { error: 'too-many' }
  }
  for (const file of files) {
    const failure = validateUploadImage(file)
    if (failure !== null) {
      return { error: failure }
    }
  }
  return { files: [...files] }
}

/** 读取剪贴板中的图片文件；部分浏览器只填充 items，需要回退读取 getAsFile()。 */
export function extractMachineViewingClipboardFiles(
  data: MachineViewingClipboardDataLike | null | undefined,
): File[] {
  if (data === null || data === undefined) {
    return []
  }
  const directFiles = Array.from(data.files ?? [])
  if (directFiles.length > 0) {
    return directFiles
  }
  return Array.from(data.items ?? [])
    .filter(item => item.kind === 'file')
    .map(item => item.getAsFile())
    .filter((file): file is File => file !== null)
}
