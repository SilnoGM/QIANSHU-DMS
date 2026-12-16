import { Readable } from 'node:stream'

import sharp from 'sharp'

import { ApiException } from '../../infrastructure/http/api.exception'
import { MachineViewingPhotoService } from './machine-viewing-photo.service'

const OWNER = 'c1a2b3c4-d5e6-47f8-9a0b-c1d2e3f4a5b6'
const OTHER = 'd2b3c4d5-e6f7-4a8b-9c0d-1e2f3a4b5c6d'
const SOURCE_ID = '11111111-1111-4111-8111-111111111111'
const RENDERED_ID = '22222222-2222-4222-8222-222222222222'
const CHECKSUM = 'a'.repeat(64)

function sourceAsset(overrides: Record<string, unknown> = {}) {
  return {
    id: SOURCE_ID,
    createdByUserId: OWNER,
    uploadPurpose: 'MACHINE_VIEWING_PHOTO_SOURCE',
    mediaType: 'IMAGE',
    mimeType: 'image/png',
    sizeBytes: 100n,
    status: 'UPLOADING',
    deletedAt: null,
    uploadExpiresAt: new Date(Date.now() + 60_000),
    objectKey: `assets/dev/machine-viewing/2026/12/${SOURCE_ID}.png`,
    checksumSha256: CHECKSUM,
    originalFilename: 'photo.png',
    ...overrides,
  }
}

function createService(options: {
  readonly renderedAsset?: Record<string, unknown>
  readonly userRoleCanViewAll?: boolean
} = {}) {
  const prisma = {
    mediaAsset: { updateMany: jest.fn().mockResolvedValue({ count: 1 }) },
    machineViewingPhoto: {
      findUnique: jest.fn().mockResolvedValue(options.renderedAsset === undefined ? null : {
        appointment: { createdByUserId: OWNER },
        renderedMediaAsset: options.renderedAsset,
      }),
    },
    userRole: {
      findFirst: jest.fn().mockResolvedValue(options.userRoleCanViewAll === true ? { userId: OTHER } : null),
    },
  }
  const media = {
    prepare: jest.fn().mockResolvedValue({ id: RENDERED_ID }),
    activate: jest.fn().mockResolvedValue(undefined),
    fail: jest.fn().mockResolvedValue(undefined),
  }
  const delivery = {
    mode: 'application',
    stat: jest.fn(),
    open: jest.fn(),
  }
  const retention = { markUnreferencedForTrash: jest.fn().mockResolvedValue('TRASHED') }
  const service = new MachineViewingPhotoService(
    prisma as never,
    media as never,
    delivery as never,
    retention as never,
  )
  return { service, prisma, media, delivery, retention }
}

describe('MachineViewingPhotoService source validation', () => {
  it('accepts an uploaded source owned by the actor and rejects expired, foreign or referenced uploads', async () => {
    const { service } = createService()
    const reader = {
      mediaAsset: { findUnique: jest.fn().mockResolvedValue(sourceAsset()) },
      machineViewingPhoto: { findUnique: jest.fn().mockResolvedValue(null) },
    }
    await expect(service.requireUploadedSource(reader as never, OWNER, SOURCE_ID.toUpperCase()))
      .resolves.toMatchObject({ id: SOURCE_ID })

    const failures: Array<{ asset?: Record<string, unknown>, actor?: string, referenced?: unknown }> = [
      { actor: OTHER },
      { asset: sourceAsset({ uploadExpiresAt: new Date(Date.now() - 1_000) }) },
      { asset: sourceAsset({ status: 'READY' }) },
      { asset: sourceAsset({ uploadPurpose: 'COMMUNITY_POST_IMAGE' }) },
      { asset: sourceAsset({ mediaType: 'DOCUMENT' }) },
      { referenced: { id: 'photo-1' } },
    ]
    for (const failure of failures) {
      reader.mediaAsset.findUnique.mockReset().mockResolvedValue(failure.asset ?? sourceAsset())
      reader.machineViewingPhoto.findUnique.mockReset().mockResolvedValue(failure.referenced ?? null)
      await expect(service.requireUploadedSource(reader as never, failure.actor ?? OWNER, SOURCE_ID))
        .rejects.toMatchObject({ code: 'MACHINE_VIEWING_PHOTO_UNAVAILABLE', status: 409 })
    }
  })
})

describe('MachineViewingPhotoService rendering', () => {
  jest.setTimeout(30_000)

  it('renders a stamped asset from the source bytes and marks its upload purpose', async () => {
    const bytes = await sharp({ create: { width: 120, height: 90, channels: 3, background: '#ffffff' } }).png().toBuffer()
    const { service, delivery, media, prisma } = createService()
    const asset = sourceAsset({ sizeBytes: BigInt(bytes.length) })
    delivery.stat.mockResolvedValue({ sizeBytes: asset.sizeBytes })
    delivery.open.mockResolvedValue({ stream: Readable.from(bytes) })

    await expect(service.prepareRenderedAsset(OWNER, asset as never, true)).resolves.toBe(RENDERED_ID)
    expect(media.prepare).toHaveBeenCalledWith(expect.objectContaining({
      actorUserId: OWNER,
      allowedTypes: ['IMAGE'],
      requestedType: 'IMAGE',
      declaredMimeType: 'image/png',
      pool: 'machine-viewing',
    }))
    expect(prisma.mediaAsset.updateMany).toHaveBeenCalledWith({
      where: {
        id: RENDERED_ID,
        status: 'UPLOADING',
        createdByUserId: OWNER,
        uploadPurpose: null,
      },
      data: { uploadPurpose: 'MACHINE_VIEWING_PHOTO' },
    })
  })

  it('maps storage failures to 409/503 instead of returning unmarked bytes', async () => {
    const { service, delivery } = createService()
    const asset = sourceAsset()
    delivery.stat.mockResolvedValueOnce(null)
    await expect(service.prepareRenderedAsset(OWNER, asset as never, false))
      .rejects.toMatchObject({ code: 'MACHINE_VIEWING_PHOTO_UNAVAILABLE', status: 409 })

    delivery.stat.mockRejectedValueOnce(new Error('storage down'))
    await expect(service.prepareRenderedAsset(OWNER, asset as never, false))
      .rejects.toMatchObject({ code: 'MEDIA_STORAGE_UNAVAILABLE', status: 503 })
  })
})

describe('MachineViewingPhotoService content', () => {
  function renderedAsset() {
    return sourceAsset({
      id: RENDERED_ID,
      uploadPurpose: 'MACHINE_VIEWING_PHOTO',
      status: 'READY',
      uploadExpiresAt: null,
      objectKey: `assets/dev/machine-viewing/2026/12/${RENDERED_ID}.png`,
      originalFilename: 'photo-tagged.png',
    })
  }

  it('serves stamped content for the appointment owner and respects data scope for other viewers', async () => {
    const bytes = Buffer.alloc(100, 1)
    const ownerHarness = createService({ renderedAsset: renderedAsset() })
    ownerHarness.delivery.stat.mockResolvedValue({ sizeBytes: 100n })
    ownerHarness.delivery.open.mockResolvedValue({ stream: Readable.from(bytes) })

    const result = await ownerHarness.service.content(OWNER, RENDERED_ID, 'GET')
    expect(result.headers).toMatchObject({
      'Content-Type': 'image/png',
      'Content-Length': '100',
      'X-Content-Type-Options': 'nosniff',
    })
    expect(result.stream).toBeDefined()

    const head = await ownerHarness.service.content(OWNER, RENDERED_ID, 'HEAD')
    expect(head.stream).toBeUndefined()

    const otherNoScope = createService({ renderedAsset: renderedAsset(), userRoleCanViewAll: false })
    await expect(otherNoScope.service.content(OTHER, RENDERED_ID, 'GET'))
      .rejects.toMatchObject({ code: 'MACHINE_VIEWING_PHOTO_NOT_FOUND', status: 404 })

    const otherWithScope = createService({ renderedAsset: renderedAsset(), userRoleCanViewAll: true })
    otherWithScope.delivery.stat.mockResolvedValue({ sizeBytes: 100n })
    const headed = await otherWithScope.service.content(OTHER, RENDERED_ID, 'HEAD')
    expect(headed.headers['Content-Type']).toBe('image/png')
    expect(headed.stream).toBeUndefined()
  })

  it('returns 404 for malformed or missing photo assets and 503 for storage failures', async () => {
    const { service } = createService()
    await expect(service.content(OWNER, 'not-a-uuid', 'GET'))
      .rejects.toMatchObject({ code: 'MACHINE_VIEWING_PHOTO_NOT_FOUND', status: 404 })
    await expect(service.content(OWNER, RENDERED_ID, 'GET'))
      .rejects.toMatchObject({ code: 'MACHINE_VIEWING_PHOTO_NOT_FOUND', status: 404 })

    const broken = createService({ renderedAsset: renderedAsset() })
    broken.delivery.stat.mockRejectedValue(new Error('storage down'))
    await expect(broken.service.content(OWNER, RENDERED_ID, 'GET'))
      .rejects.toMatchObject({ code: 'MEDIA_STORAGE_UNAVAILABLE', status: 503 })
    expect(new ApiException(503, 'x', 'y')).toBeInstanceOf(Error)
  })
})
