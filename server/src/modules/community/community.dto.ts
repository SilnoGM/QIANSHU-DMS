import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  Min,
} from 'class-validator'

import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'
import type { CommunityPostCategory, CommunityPostStatus } from '../../generated/prisma/enums'
import {
  COMMUNITY_POST_ADMIN_STATUS_VALUES,
  COMMUNITY_POST_CATEGORY_VALUES,
  COMMUNITY_POST_CONTENT_MAX_LENGTH,
  COMMUNITY_POST_STATUS_TRANSITION_VALUES,
  COMMUNITY_POST_TITLE_MAX_LENGTH,
} from './community.logic'

export class CommunityPostListQueryDto {
  @ApiPropertyOptional({ enum: COMMUNITY_POST_CATEGORY_VALUES })
  @IsOptional() @IsIn(COMMUNITY_POST_CATEGORY_VALUES) category?: CommunityPostCategory

  @ApiPropertyOptional({ default: 1 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number

  @ApiPropertyOptional({ default: 20, maximum: 50 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(50) pageSize?: number
}

export class CommunityAdminPostListQueryDto extends CommunityPostListQueryDto {
  @ApiPropertyOptional({ enum: COMMUNITY_POST_ADMIN_STATUS_VALUES })
  @IsOptional() @IsIn(COMMUNITY_POST_ADMIN_STATUS_VALUES) status?: CommunityPostStatus
}

export class CommunityPostCreateDto {
  @ApiProperty({ enum: COMMUNITY_POST_CATEGORY_VALUES })
  @IsIn(COMMUNITY_POST_CATEGORY_VALUES) category!: CommunityPostCategory

  @ApiProperty({ maxLength: COMMUNITY_POST_TITLE_MAX_LENGTH })
  @IsString() @IsUnicodeCodePointLength(1, COMMUNITY_POST_TITLE_MAX_LENGTH) title!: string

  @ApiProperty({ maxLength: COMMUNITY_POST_CONTENT_MAX_LENGTH })
  @IsString() @IsUnicodeCodePointLength(1, COMMUNITY_POST_CONTENT_MAX_LENGTH) content!: string
}

export class CommunityPostStatusUpdateDto {
  @ApiProperty({
    enum: COMMUNITY_POST_STATUS_TRANSITION_VALUES,
    description: '管理员隐藏或恢复帖子；作者删除使用 DELETE 接口。',
  })
  @IsIn(COMMUNITY_POST_STATUS_TRANSITION_VALUES) status!: 'PUBLISHED' | 'HIDDEN'
}

export class CommunityPostIdParamsDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  @IsUUID('4') id!: string
}

export class CommunityPostAuthorDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  id!: string

  @ApiProperty({ type: 'string' })
  displayName!: string

  @ApiProperty({ type: 'string', nullable: true })
  avatarUrl!: string | null
}

export class CommunityPostDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  id!: string

  @ApiProperty({ type: () => CommunityPostAuthorDto })
  author!: CommunityPostAuthorDto

  @ApiProperty({ enum: COMMUNITY_POST_CATEGORY_VALUES })
  category!: CommunityPostCategory

  @ApiProperty({ type: 'string' })
  title!: string

  @ApiProperty({ type: 'string' })
  content!: string

  @ApiProperty({ type: 'string', format: 'date-time' })
  publishedAt!: string

  @ApiProperty({ type: 'boolean', description: '当前登录用户是否为作者。' })
  isOwn!: boolean
}

export class CommunityPostPageDto {
  @ApiProperty({ type: () => [CommunityPostDto] })
  items!: CommunityPostDto[]

  @ApiProperty({ type: 'integer' })
  page!: number

  @ApiProperty({ type: 'integer' })
  pageSize!: number

  @ApiProperty({ type: 'integer' })
  total!: number
}

export class CommunityAdminPostDto extends CommunityPostDto {
  @ApiProperty({ enum: COMMUNITY_POST_ADMIN_STATUS_VALUES })
  status!: CommunityPostStatus

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true })
  hiddenAt!: string | null

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true })
  deletedAt!: string | null
}

export class CommunityAdminPostPageDto {
  @ApiProperty({ type: () => [CommunityAdminPostDto] })
  items!: CommunityAdminPostDto[]

  @ApiProperty({ type: 'integer' })
  page!: number

  @ApiProperty({ type: 'integer' })
  pageSize!: number

  @ApiProperty({ type: 'integer' })
  total!: number
}
