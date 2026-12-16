import { access } from 'node:fs/promises'
import { resolve } from 'node:path'

import sharp from 'sharp'

import { MACHINE_VIEWING_PHOTO_MAX_BYTES, MACHINE_VIEWING_PHOTO_MIME_TYPES } from './machine-viewing.contract'

const FONT_DIRECTORY = resolve(__dirname, '../../../deploy/fonts/noto-sans-sc')
const FONT_FILE = resolve(FONT_DIRECTORY, 'NotoSansSC.ttf')
const MAX_EDGE_PIXELS = 16_384
const MAX_INPUT_PIXELS = 40_000_000

const MIME_FORMATS = {
  'image/jpeg': 'jpeg',
  'image/png': 'png',
  'image/webp': 'webp',
} as const

export const MACHINE_VIEWING_PHOTO_STAMP_LABELS = Object.freeze({
  canTestRun: '该物料可试机',
  cannotTestRun: '该物料不可试机',
})

// 与采购单作废印章一致：可试机采用项目品牌绿，不可试机采用 destructive 红。
const STAMP_COLORS = Object.freeze({
  canTestRun: '#008236',
  cannotTestRun: '#e7000b',
})

export type MachineViewingPhotoStampErrorCode = 'INVALID' | 'UNSUPPORTED' | 'TOO_LARGE' | 'UNAVAILABLE'

const ERROR_MESSAGES: Readonly<Record<MachineViewingPhotoStampErrorCode, string>> = {
  INVALID: 'Image content is invalid',
  UNSUPPORTED: 'Image content type is unsupported',
  TOO_LARGE: 'Image content exceeds the allowed size',
  UNAVAILABLE: 'Image renderer is unavailable',
}

export class MachineViewingPhotoStampError extends Error {
  readonly code: MachineViewingPhotoStampErrorCode

  constructor(code: MachineViewingPhotoStampErrorCode) {
    super(ERROR_MESSAGES[code])
    this.name = 'MachineViewingPhotoStampError'
    this.code = code
  }
}

export interface RenderMachineViewingPhotoStampInput {
  readonly bytes: Buffer
  readonly mimeType: string
  readonly canTestRun: boolean
  readonly maxBytes?: bigint
}

export interface RenderedMachineViewingPhoto {
  readonly bytes: Buffer
  readonly width: number
  readonly height: number
  readonly mimeType: (typeof MACHINE_VIEWING_PHOTO_MIME_TYPES)[number]
}

/**
 * 将「该物料可试机 / 该物料不可试机」标签合成进图片右上角像素。
 *
 * 输出保持原格式与尺寸（先按 EXIF 方向摆正）；合成后仍超过 10 MiB 时失败关闭，
 * 不允许把未带标签的原图交给通知附件或展示接口。
 */
export async function renderMachineViewingPhotoStamp(
  input: RenderMachineViewingPhotoStampInput,
): Promise<RenderedMachineViewingPhoto> {
  const format = MIME_FORMATS[input.mimeType as keyof typeof MIME_FORMATS]
  if (format === undefined || !MACHINE_VIEWING_PHOTO_MIME_TYPES.includes(input.mimeType as typeof MACHINE_VIEWING_PHOTO_MIME_TYPES[number])) {
    throw new MachineViewingPhotoStampError('UNSUPPORTED')
  }
  try {
    await access(FONT_FILE)
  }
  catch {
    throw new MachineViewingPhotoStampError('UNAVAILABLE')
  }
  process.env.FONTCONFIG_FILE ??= resolve(FONT_DIRECTORY, 'fonts.conf')

  try {
    const image = sharp(input.bytes, { limitInputPixels: MAX_INPUT_PIXELS, failOn: 'error' })
    const metadata = await image.metadata()
    if (
      !metadata.width
      || !metadata.height
      || metadata.width > MAX_EDGE_PIXELS
      || metadata.height > MAX_EDGE_PIXELS
      || (metadata.pages ?? 1) !== 1
    ) {
      throw new MachineViewingPhotoStampError('INVALID')
    }
    const original = await image.autoOrient().ensureAlpha().raw().toBuffer({ resolveWithObject: true })
    const { width, height } = original.info
    const label = input.canTestRun
      ? MACHINE_VIEWING_PHOTO_STAMP_LABELS.canTestRun
      : MACHINE_VIEWING_PHOTO_STAMP_LABELS.cannotTestRun
    const color = input.canTestRun ? STAMP_COLORS.canTestRun : STAMP_COLORS.cannotTestRun

    const fontSize = Math.max(14, Math.min(72, Math.round(width * 0.042)))
    const text = await sharp({
      text: {
        text: `<span foreground="#ffffff" weight="700">${label}</span>`,
        font: `Noto Sans SC ${fontSize}`,
        fontfile: FONT_FILE,
        rgba: true,
      },
    }).png().toBuffer({ resolveWithObject: true })
    const paddingX = Math.max(4, Math.round(fontSize * 0.5))
    const paddingY = Math.max(2, Math.round(fontSize * 0.3))
    const pillWidth = text.info.width + paddingX * 2
    const pillHeight = text.info.height + paddingY * 2
    const radius = Math.max(2, Math.round(pillHeight * 0.28))
    const background = Buffer.from(
      `<svg xmlns="http://www.w3.org/2000/svg" width="${pillWidth}" height="${pillHeight}"><rect width="${pillWidth}" height="${pillHeight}" rx="${radius}" fill="${color}" fill-opacity="0.92"/></svg>`,
    )
    let pill = await sharp(background).composite([{
      input: text.data,
      left: paddingX,
      top: paddingY,
    }]).png().toBuffer({ resolveWithObject: true })

    // 小图或异常长宽比按比例收窄标签，避免标签铺满画面甚至超出合成边界。
    const maxPillWidth = Math.max(1, Math.floor(width * 0.58))
    const maxPillHeight = Math.max(1, Math.floor(height * 0.22))
    if (pill.info.width > maxPillWidth || pill.info.height > maxPillHeight) {
      pill = await sharp(pill.data)
        .resize({ width: maxPillWidth, height: maxPillHeight, fit: 'inside', withoutEnlargement: true })
        .png()
        .toBuffer({ resolveWithObject: true })
    }
    const margin = Math.max(0, Math.round(Math.min(width, height) * 0.03))
    const left = Math.max(0, width - pill.info.width - margin)
    const top = margin

    let result = sharp(original.data, { raw: original.info }).composite([{
      input: pill.data,
      left,
      top,
    }])
    if (!metadata.hasAlpha) result = result.removeAlpha()
    if (metadata.density) result = result.withMetadata({ density: metadata.density })
    const output = await result
      .toFormat(format, format === 'png' ? {} : { quality: 90 })
      .toBuffer()
    if (BigInt(output.length) > (input.maxBytes ?? MACHINE_VIEWING_PHOTO_MAX_BYTES)) {
      throw new MachineViewingPhotoStampError('TOO_LARGE')
    }
    return {
      bytes: output,
      width,
      height,
      mimeType: input.mimeType as (typeof MACHINE_VIEWING_PHOTO_MIME_TYPES)[number],
    }
  }
  catch (error) {
    if (error instanceof MachineViewingPhotoStampError) throw error
    throw new MachineViewingPhotoStampError('INVALID')
  }
}
