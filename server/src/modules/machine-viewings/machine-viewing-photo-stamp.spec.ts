import sharp from 'sharp'

import { renderMachineViewingPhotoStamp } from './machine-viewing-photo-stamp'

async function createImage(width = 800, height = 600, format: 'png' | 'jpeg' | 'webp' = 'png'): Promise<Buffer> {
  return sharp({ create: { width, height, channels: 3, background: '#ffffff' } }).toFormat(format).toBuffer()
}

async function colorPixels(
  bytes: Buffer,
  region: { left: number, top: number, width: number, height: number },
  matcher: (red: number, green: number, blue: number) => boolean,
): Promise<number> {
  const { data, info } = await sharp(bytes).extract(region).removeAlpha().raw().toBuffer({ resolveWithObject: true })
  let count = 0
  for (let index = 0; index < data.length; index += info.channels) {
    if (matcher(data[index] ?? 0, data[index + 1] ?? 0, data[index + 2] ?? 0)) count += 1
  }
  return count
}

describe('renderMachineViewingPhotoStamp', () => {
  jest.setTimeout(30_000)

  it('burns the cannot-test label into the top-right corner while keeping dimensions and original bytes', async () => {
    const original = await createImage()
    const before = Buffer.from(original)
    const rendered = await renderMachineViewingPhotoStamp({ bytes: original, mimeType: 'image/png', canTestRun: false })

    expect(rendered).toMatchObject({ width: 800, height: 600, mimeType: 'image/png' })
    expect(await sharp(rendered.bytes).metadata()).toMatchObject({ format: 'png', width: 800, height: 600 })
    expect(original).toEqual(before)

    // 右上角有警示红标签像素，左下角保持白底未被绘制。
    const topRight = { left: 400, top: 0, width: 400, height: 200 }
    expect(await colorPixels(rendered.bytes, topRight, (r, g, b) => r > 150 && g < 120 && b < 120)).toBeGreaterThan(500)
    expect(await colorPixels(rendered.bytes, { left: 0, top: 400, width: 300, height: 200 }, (r, g, b) => r < 250 || g < 250 || b < 250)).toBe(0)
  })

  it('burn green label pixels when the material can be test-run', async () => {
    const original = await createImage()
    const rendered = await renderMachineViewingPhotoStamp({ bytes: original, mimeType: 'image/png', canTestRun: true })
    const topRight = { left: 400, top: 0, width: 400, height: 200 }
    expect(await colorPixels(rendered.bytes, topRight, (r, g, b) => g > 100 && r < 80 && b < 120)).toBeGreaterThan(500)
    expect(await colorPixels(rendered.bytes, topRight, (r, g, b) => r > 180 && g < 80 && b < 80)).toBe(0)
  })

  it.each(['jpeg', 'webp'] as const)('retains %s format and dimensions', async format => {
    const mimeType = `image/${format}`
    const original = await createImage(640, 480, format)
    const rendered = await renderMachineViewingPhotoStamp({ bytes: original, mimeType, canTestRun: false })
    expect(rendered.mimeType).toBe(mimeType)
    expect(await sharp(rendered.bytes).metadata()).toMatchObject({ format, width: 640, height: 480 })
  })

  it('normalizes EXIF orientation before stamping', async () => {
    const original = await sharp({ create: { width: 600, height: 400, channels: 3, background: '#ffffff' } })
      .withMetadata({ orientation: 6 })
      .jpeg()
      .toBuffer()
    const rendered = await renderMachineViewingPhotoStamp({ bytes: original, mimeType: 'image/jpeg', canTestRun: false })
    expect(rendered).toMatchObject({ width: 400, height: 600 })
    expect(await sharp(rendered.bytes).metadata()).toMatchObject({ width: 400, height: 600 })
  })

  it('fails closed for unsupported types, invalid bytes and oversized outputs', async () => {
    const original = await createImage()
    await expect(renderMachineViewingPhotoStamp({ bytes: original, mimeType: 'image/gif', canTestRun: false }))
      .rejects.toMatchObject({ code: 'UNSUPPORTED' })
    await expect(renderMachineViewingPhotoStamp({ bytes: Buffer.from('not an image'), mimeType: 'image/png', canTestRun: false }))
      .rejects.toMatchObject({ code: 'INVALID' })
    await expect(renderMachineViewingPhotoStamp({ bytes: original, mimeType: 'image/png', canTestRun: false, maxBytes: 100n }))
      .rejects.toMatchObject({ code: 'TOO_LARGE' })
  })
})
