import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { ApiException } from '../../infrastructure/http/api.exception'

const MP_IDENTITY_SELECT = {
  id: true,
  appid: true,
  openid: true,
  userId: true,
  lastLoginAt: true,
  createdAt: true,
} as const

export type MpIdentityRecord = Readonly<{
  id: string
  appid: string
  openid: string
  userId: string
  lastLoginAt: Date | null
  createdAt: Date
}>

const UNIQUE_VIOLATION_CODE = 'P2002'

/**
 * 小程序身份绑定的唯一数据库入口。
 *
 * mp-auth 的其他组件只依赖该 repository；业务适配层（controller/serializer）
 * 禁止直接注入 PrismaService。
 */
@Injectable()
export class MpIdentityRepository {
  constructor(private readonly prisma: PrismaService) {}

  async transaction<T>(
    run: (transaction: Prisma.TransactionClient) => Promise<T>,
  ): Promise<T> {
    return this.prisma.$transaction(async (transaction) => {
      await applyTransactionTimeouts(transaction)
      return run(transaction)
    })
  }

  findByOpenId(
    appid: string,
    openid: string,
  ): Promise<MpIdentityRecord | null> {
    return this.prisma.mpIdentity.findUnique({
      where: { appid_openid: { appid, openid } },
      select: MP_IDENTITY_SELECT,
    })
  }

  findByOpenIdInTransaction(
    transaction: Prisma.TransactionClient,
    appid: string,
    openid: string,
  ): Promise<MpIdentityRecord | null> {
    return transaction.mpIdentity.findUnique({
      where: { appid_openid: { appid, openid } },
      select: MP_IDENTITY_SELECT,
    })
  }

  countForUserInTransaction(
    transaction: Prisma.TransactionClient,
    userId: string,
    appid: string,
  ): Promise<number> {
    return transaction.mpIdentity.count({ where: { userId, appid } })
  }

  async createInTransaction(
    transaction: Prisma.TransactionClient,
    input: Readonly<{
      appid: string
      openid: string
      userId: string
      lastLoginAt: Date
    }>,
  ): Promise<MpIdentityRecord> {
    try {
      return await transaction.mpIdentity.create({
        data: input,
        select: MP_IDENTITY_SELECT,
      })
    }
    catch (error) {
      // 并发绑定同一微信时依赖唯一索引兜底，映射为稳定的业务冲突。
      if (
        typeof error === 'object'
        && error !== null
        && Reflect.get(error, 'code') === UNIQUE_VIOLATION_CODE
      ) {
        throw new ApiException(
          HttpStatus.CONFLICT,
          'MP_IDENTITY_ALREADY_BOUND',
          '该微信已绑定其他账号',
        )
      }
      throw error
    }
  }

  async touchLastLoginInTransaction(
    transaction: Prisma.TransactionClient,
    id: string,
    at: Date,
  ): Promise<void> {
    await transaction.mpIdentity.update({
      where: { id },
      data: { lastLoginAt: at },
    })
  }

  listForUser(userId: string): Promise<MpIdentityRecord[]> {
    return this.prisma.mpIdentity.findMany({
      where: { userId },
      orderBy: [{ createdAt: 'asc' }, { id: 'asc' }],
      select: MP_IDENTITY_SELECT,
    })
  }

  findForUserInTransaction(
    transaction: Prisma.TransactionClient,
    userId: string,
    id: string,
  ): Promise<MpIdentityRecord | null> {
    return transaction.mpIdentity.findFirst({
      where: { id, userId },
      select: MP_IDENTITY_SELECT,
    })
  }

  async deleteForUserInTransaction(
    transaction: Prisma.TransactionClient,
    userId: string,
    id: string,
  ): Promise<number> {
    const result = await transaction.mpIdentity.deleteMany({
      where: { id, userId },
    })
    return result.count
  }
}
