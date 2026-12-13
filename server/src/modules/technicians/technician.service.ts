import { HttpStatus, Injectable } from '@nestjs/common'

import type { Prisma } from '../../generated/prisma/client'
import type { TechnicianKind } from '../../generated/prisma/enums'
import { AuditActorType, AuditEventType, AuditOutcome } from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { ApiException } from '../../infrastructure/http/api.exception'
import { AccessControlService } from '../access-control/access-control.service'
import { TECHNICIAN_PERMISSION_CODES } from '../access-control/permission.constants'
import { AuditService } from '../audit/audit.service'
import { TechnicianImageService } from './technician-image.service'
import type {
  TechnicianCreateDto,
  TechnicianDto,
  TechnicianListDto,
  TechnicianUpdateDto,
} from './technician.dto'
import {
  TechnicianValidationError,
  normalizeTechnicianCreate,
  normalizeTechnicianUpdate,
  readSpecialties,
  technicianChangedFields,
  type NormalizedTechnicianInput,
} from './technician.logic'

export interface TechnicianCommandContext {
  readonly actorUserId: string
  readonly requestId: string
}

const TECHNICIAN_MANAGE_OWN_PERMISSION = TECHNICIAN_PERMISSION_CODES[0]
const TECHNICIAN_MANAGE_ALL_PERMISSION = TECHNICIAN_PERMISSION_CODES[1]

export const TECHNICIAN_SELECT = {
  id: true,
  kind: true,
  name: true,
  area: true,
  areaCountryRegionId: true,
  areaProvinceStateId: true,
  areaCityId: true,
  address: true,
  phone: true,
  lineId: true,
  specialties: true,
  isStarred: true,
  profileImageMediaAssetId: true,
  createdByUserId: true,
  createdAt: true,
  updatedAt: true,
} as const satisfies Prisma.TechnicianContactSelect

type TechnicianRow = Prisma.TechnicianContactGetPayload<{
  select: typeof TECHNICIAN_SELECT
}>

@Injectable()
export class TechnicianService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly access: AccessControlService,
    private readonly audit: AuditService,
    private readonly images: TechnicianImageService,
  ) {}

  async list(actorUserId: string, kind: TechnicianKind): Promise<TechnicianListDto> {
    const permissions = await this.access.getPermissionCodes(actorUserId)
    const manageAll = permissions.includes(TECHNICIAN_MANAGE_ALL_PERMISSION)
    const manageOwn = permissions.includes(TECHNICIAN_MANAGE_OWN_PERMISSION)
    const rows = await this.prisma.technicianContact.findMany({
      where: { kind },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: 200,
      select: TECHNICIAN_SELECT,
    })
    return {
      items: rows.map(row => this.toDto(row, actorUserId, manageAll, manageOwn)),
    }
  }

  async create(
    context: TechnicianCommandContext,
    input: TechnicianCreateDto,
  ): Promise<TechnicianDto> {
    try {
      const normalized = normalizeTechnicianCreate(input)
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        if (normalized.profileImageMediaAssetId !== null) {
          await this.images.attach(transaction, context.actorUserId, normalized.profileImageMediaAssetId)
        }
        const created = await transaction.technicianContact.create({
          data: {
            kind: input.kind,
            ...normalized,
            createdByUserId: context.actorUserId,
            updatedByUserId: context.actorUserId,
          },
          select: TECHNICIAN_SELECT,
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.TECHNICIAN_CREATED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'TechnicianContact',
          targetId: created.id,
          metadata: {
            kind: created.kind,
            createdByUserId: created.createdByUserId,
          },
        })
        return this.toDto(created, context.actorUserId, false, true)
      })
    }
    catch (error) {
      throw this.mapError(error)
    }
  }

  async update(
    context: TechnicianCommandContext,
    id: string,
    input: TechnicianUpdateDto,
  ): Promise<TechnicianDto> {
    try {
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const permissions = await this.access.getPermissionCodesInTransaction(
          transaction,
          context.actorUserId,
        )
        const manageAll = permissions.includes(TECHNICIAN_MANAGE_ALL_PERMISSION)
        const manageOwn = permissions.includes(TECHNICIAN_MANAGE_OWN_PERMISSION)
        const existing = await transaction.technicianContact.findUnique({
          where: { id },
          select: TECHNICIAN_SELECT,
        })
        if (existing === null) {
          throw this.notFound()
        }
        this.assertCanManage(existing, context.actorUserId, manageAll)

        const current = this.toNormalized(existing)
        const next = normalizeTechnicianUpdate(current, input)
        const changedFields = technicianChangedFields(current, next)
        if (changedFields.length === 0) {
          return this.toDto(existing, context.actorUserId, manageAll, manageOwn)
        }

        if (
          next.profileImageMediaAssetId !== null
          && next.profileImageMediaAssetId !== current.profileImageMediaAssetId
        ) {
          await this.images.attach(transaction, context.actorUserId, next.profileImageMediaAssetId)
        }

        const updated = await transaction.technicianContact.update({
          where: { id },
          data: {
            ...next,
            updatedByUserId: context.actorUserId,
          },
          select: TECHNICIAN_SELECT,
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.TECHNICIAN_UPDATED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'TechnicianContact',
          targetId: id,
          metadata: { kind: existing.kind, changedFields: changedFields.join(',') },
        })
        return this.toDto(updated, context.actorUserId, manageAll, manageOwn)
      })
    }
    catch (error) {
      throw this.mapError(error)
    }
  }

  async delete(context: TechnicianCommandContext, id: string): Promise<void> {
    await this.prisma.$transaction(async (transaction) => {
      await applyTransactionTimeouts(transaction)
      const permissions = await this.access.getPermissionCodesInTransaction(
        transaction,
        context.actorUserId,
      )
      const manageAll = permissions.includes(TECHNICIAN_MANAGE_ALL_PERMISSION)
      const existing = await transaction.technicianContact.findUnique({
        where: { id },
        select: TECHNICIAN_SELECT,
      })
      if (existing === null) {
        throw this.notFound()
      }
      this.assertCanManage(existing, context.actorUserId, manageAll)
      await transaction.technicianContact.delete({ where: { id } })
      await this.audit.record(transaction, {
        eventType: AuditEventType.TECHNICIAN_DELETED,
        outcome: AuditOutcome.SUCCESS,
        actorType: AuditActorType.USER,
        actorUserId: context.actorUserId,
        requestId: context.requestId,
        targetType: 'TechnicianContact',
        targetId: id,
        metadata: {
          kind: existing.kind,
          createdByUserId: existing.createdByUserId,
        },
      })
    })
  }

  private assertCanManage(row: TechnicianRow, actorUserId: string, manageAll: boolean): void {
    if (manageAll || row.createdByUserId === actorUserId) {
      return
    }
    throw new ApiException(403, 'FORBIDDEN', '无权修改或删除他人新增的师傅记录')
  }

  private toNormalized(row: TechnicianRow): NormalizedTechnicianInput {
    return {
      name: row.name,
      area: row.area,
      areaCountryRegionId: row.areaCountryRegionId,
      areaProvinceStateId: row.areaProvinceStateId,
      areaCityId: row.areaCityId,
      address: row.address,
      phone: row.phone,
      lineId: row.lineId,
      specialties: readSpecialties(row.specialties),
      isStarred: row.isStarred,
      profileImageMediaAssetId: row.profileImageMediaAssetId,
    }
  }

  private toDto(
    row: TechnicianRow,
    actorUserId: string,
    manageAll: boolean,
    manageOwn: boolean,
  ): TechnicianDto {
    const isOwn = row.createdByUserId === actorUserId
    return {
      id: row.id,
      kind: row.kind,
      name: row.name,
      area: row.area,
      areaCountryRegionId: row.areaCountryRegionId,
      areaProvinceStateId: row.areaProvinceStateId,
      areaCityId: row.areaCityId,
      address: row.address,
      phone: row.phone,
      lineId: row.lineId,
      specialties: readSpecialties(row.specialties),
      isStarred: row.isStarred,
      profileImageMediaAssetId: row.profileImageMediaAssetId,
      canManage: manageAll || (isOwn && manageOwn),
      isOwn,
      createdAt: row.createdAt.toISOString(),
      updatedAt: row.updatedAt.toISOString(),
    }
  }

  private notFound(): ApiException {
    return new ApiException(404, 'TECHNICIAN_NOT_FOUND', '师傅记录不存在')
  }

  private mapError(error: unknown): unknown {
    if (error instanceof TechnicianValidationError) {
      return new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, error.code, error.message)
    }
    return error
  }
}
