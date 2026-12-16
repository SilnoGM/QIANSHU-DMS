import { HttpStatus } from '@nestjs/common'
import { HTTP_CODE_METADATA } from '@nestjs/common/constants'
import { Reflector } from '@nestjs/core'

import { attachRequestAuthContext } from '../auth/auth-context'
import {
  REQUIRED_ANY_PERMISSIONS_METADATA,
  REQUIRED_PERMISSIONS_METADATA,
} from '../auth/decorators/auth.decorators'
import { requestIdMiddleware } from '../../infrastructure/http/request-id.middleware'
import { MachineViewingPhotoController } from './machine-viewing-photo.controller'
import type { MachineViewingPhotoService } from './machine-viewing-photo.service'

const ACTOR = 'c1a2b3c4-d5e6-47f8-9a0b-c1d2e3f4a5b6'
const SESSION_ID = 'd1a2b3c4-d5e6-47f8-9a0b-c1d2e3f4a5b6'
const ASSET_ID = '11111111-1111-4111-8111-111111111111'

function createRequest(): object {
  const request = {}
  requestIdMiddleware(request, { setHeader: jest.fn() }, jest.fn())
  attachRequestAuthContext(request, {
    id: SESSION_ID,
    userId: ACTOR,
    username: 'viewing_operator',
    displayName: '测试运营',
    mustChangePassword: false,
    createdAt: new Date('2026-11-05T00:00:00.000Z'),
    lastActivityAt: new Date('2026-11-05T00:00:00.000Z'),
    idleExpiresAt: new Date('2026-11-06T00:00:00.000Z'),
    absoluteExpiresAt: new Date('2026-12-05T00:00:00.000Z'),
  })
  return request
}

describe('MachineViewingPhotoController', () => {
  it('allows photo upload with either create or update permission', () => {
    const metadata: unknown = new Reflector().get(
      REQUIRED_ANY_PERMISSIONS_METADATA,
      MachineViewingPhotoController.prototype.upload,
    )
    expect(metadata).toEqual(['machine-viewings:create', 'machine-viewings:update'])
    expect(new Reflector().get(HTTP_CODE_METADATA, MachineViewingPhotoController.prototype.upload))
      .toBe(HttpStatus.CREATED)
  })

  it('requires read permission for content and head routes', () => {
    for (const method of ['content', 'headContent'] as const) {
      expect(new Reflector().get(REQUIRED_PERMISSIONS_METADATA, MachineViewingPhotoController.prototype[method]))
        .toEqual(['machine-viewings:read'])
    }
  })

  it('writes stream headers and returns a streamable file for GET but not HEAD', async () => {
    const photos = {
      content: jest.fn().mockResolvedValue({
        headers: { 'Content-Type': 'image/png', 'Content-Length': '3' },
      }),
    }
    const controller = new MachineViewingPhotoController(photos as unknown as MachineViewingPhotoService)
    const response = { status: jest.fn(), setHeader: jest.fn() }

    const head = await controller.headContent({ assetId: ASSET_ID }, createRequest(), response)
    expect(head).toBeUndefined()
    expect(response.status).toHaveBeenCalledWith(HttpStatus.OK)
    expect(response.setHeader).toHaveBeenCalledWith('Content-Type', 'image/png')
    expect(photos.content).toHaveBeenCalledWith(ACTOR, ASSET_ID, 'HEAD')
  })
})
