import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Transform, Type } from 'class-transformer'
import {
  IsBoolean,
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
import { COMMUNITY_POST_HTML_MAX_LENGTH } from './community-content'
import {
  COMMUNITY_COMMENT_SORT_VALUES,
  COMMUNITY_POST_ADMIN_STATUS_VALUES,
  COMMUNITY_POST_CATEGORY_VALUES,
  COMMUNITY_POST_CONTENT_MAX_LENGTH,
  COMMUNITY_POST_STATUS_TRANSITION_VALUES,
  COMMUNITY_POST_TITLE_MAX_LENGTH,
} from './community.logic'
import type { CommunityCommentSort } from './community.logic'

export class CommunityPostListQueryDto {
  @ApiPropertyOptional({ enum: COMMUNITY_POST_CATEGORY_VALUES })
  @IsOptional() @IsIn(COMMUNITY_POST_CATEGORY_VALUES) category?: CommunityPostCategory

  @ApiPropertyOptional({ type: 'boolean', description: '仅返回精选帖子。' })
  @IsOptional()
  @Transform(({ value }): unknown => value === 'true' ? true : value === 'false' ? false : value)
  @IsBoolean() featured?: boolean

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

  @ApiPropertyOptional({
    maxLength: COMMUNITY_POST_HTML_MAX_LENGTH,
    description: '富文本 HTML；提交后由服务端净化并以提取出的纯文本覆盖 content。',
  })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, COMMUNITY_POST_HTML_MAX_LENGTH) contentHtml?: string
}

/** PATCH 语义：至少提供一个字段；分类/标题/正文的校验规则与创建一致。 */
export class CommunityPostUpdateDto {
  @ApiPropertyOptional({ enum: COMMUNITY_POST_CATEGORY_VALUES })
  @IsOptional() @IsIn(COMMUNITY_POST_CATEGORY_VALUES) category?: CommunityPostCategory

  @ApiPropertyOptional({ maxLength: COMMUNITY_POST_TITLE_MAX_LENGTH })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, COMMUNITY_POST_TITLE_MAX_LENGTH) title?: string

  @ApiPropertyOptional({ maxLength: COMMUNITY_POST_CONTENT_MAX_LENGTH })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, COMMUNITY_POST_CONTENT_MAX_LENGTH) content?: string

  @ApiPropertyOptional({
    maxLength: COMMUNITY_POST_HTML_MAX_LENGTH,
    description: '富文本 HTML；提交后由服务端净化并以提取出的纯文本覆盖 content。',
  })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, COMMUNITY_POST_HTML_MAX_LENGTH) contentHtml?: string
}

export class CommunityCommentCreateDto {
  @ApiProperty({ maxLength: 1000 })
  @IsString() @IsUnicodeCodePointLength(1, 1000) content!: string

  @ApiPropertyOptional({ type: 'string', format: 'uuid', description: '回复某条评论时传父评论 id。' })
  @IsOptional() @IsUUID('4') parentCommentId?: string
}

export class CommunityCommentListQueryDto {
  @ApiPropertyOptional({ default: 1 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number

  @ApiPropertyOptional({ default: 20, maximum: 50 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(50) pageSize?: number

  @ApiPropertyOptional({
    enum: COMMUNITY_COMMENT_SORT_VALUES,
    default: 'time',
    description: 'time 按时间排序，hot 按讨论回复量排序。',
  })
  @IsOptional() @IsIn(COMMUNITY_COMMENT_SORT_VALUES) sort?: CommunityCommentSort
}

export class CommunityNeighborQueryDto {
  @ApiPropertyOptional({ enum: COMMUNITY_POST_CATEGORY_VALUES })
  @IsOptional() @IsIn(COMMUNITY_POST_CATEGORY_VALUES) category?: CommunityPostCategory
}

export class CommunityPostStatusUpdateDto {
  @ApiProperty({
    enum: COMMUNITY_POST_STATUS_TRANSITION_VALUES,
    description: '管理员隐藏或恢复帖子；作者删除使用 DELETE 接口。',
  })
  @IsIn(COMMUNITY_POST_STATUS_TRANSITION_VALUES) status!: 'PUBLISHED' | 'HIDDEN'
}

export class CommunityPostFeaturedUpdateDto {
  @ApiProperty({ type: 'boolean', description: '设为精选或取消精选。' })
  @IsBoolean() featured!: boolean
}

export class CommunityPostIdParamsDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  @IsUUID('4') id!: string
}

export class CommunityPostImageParamsDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  @IsUUID('4') assetId!: string
}

export class CommunityPostImageUploadDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  mediaAssetId!: string

  @ApiProperty({ type: 'string' })
  fileName!: string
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

  @ApiProperty({ type: 'string', nullable: true, description: '服务端净化后的富文本 HTML。' })
  contentHtml!: string | null

  @ApiProperty({ type: 'boolean', description: '管理员是否将该帖子设为精选。' })
  isFeatured!: boolean

  @ApiProperty({ type: 'string', format: 'date-time' })
  publishedAt!: string

  @ApiProperty({ type: 'string', format: 'date-time' })
  updatedAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true })
  editedAt!: string | null

  @ApiProperty({ type: 'integer' })
  viewCount!: number

  @ApiProperty({ type: 'integer' })
  likeCount!: number

  @ApiProperty({ type: 'integer' })
  commentCount!: number

  @ApiProperty({ type: 'boolean', description: '当前登录用户是否已点赞。' })
  likedByMe!: boolean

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

export class CommunityCommentDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  id!: string

  @ApiProperty({ type: 'string', format: 'uuid' })
  postId!: string

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true })
  parentId!: string | null

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true })
  rootId!: string | null

  @ApiProperty({ type: 'integer', minimum: 0, maximum: 5 })
  depth!: number

  @ApiProperty({ type: () => CommunityPostAuthorDto })
  author!: CommunityPostAuthorDto

  @ApiProperty({ type: () => CommunityPostAuthorDto, nullable: true, description: '被回复人。' })
  replyTo!: CommunityPostAuthorDto | null

  @ApiProperty({ type: 'string' })
  content!: string

  @ApiProperty({ type: 'string', format: 'date-time' })
  createdAt!: string

  @ApiProperty({ type: 'boolean' })
  isOwn!: boolean

  @ApiProperty({ type: () => [CommunityCommentDto] })
  replies!: CommunityCommentDto[]
}

export class CommunityCommentPageDto {
  @ApiProperty({ type: () => [CommunityCommentDto] })
  items!: CommunityCommentDto[]

  @ApiProperty({ type: 'integer' })
  page!: number

  @ApiProperty({ type: 'integer' })
  pageSize!: number

  @ApiProperty({ type: 'integer', description: '根评论总数，用于分页。' })
  rootTotal!: number

  @ApiProperty({ type: 'integer', description: '全部已发布评论（含回复）总数。' })
  total!: number
}

export class CommunityLikeResultDto {
  @ApiProperty({ type: 'boolean' })
  liked!: boolean

  @ApiProperty({ type: 'integer' })
  likeCount!: number
}

export class CommunityViewResultDto {
  @ApiProperty({ type: 'boolean', description: '本次是否首次计入阅读量。' })
  counted!: boolean

  @ApiProperty({ type: 'integer' })
  viewCount!: number
}

export class CommunityRelatedPostListDto {
  @ApiProperty({ type: () => [CommunityPostDto] })
  items!: CommunityPostDto[]
}

export class CommunityPostNeighborsDto {
  @ApiProperty({ type: () => CommunityPostDto, nullable: true })
  previous!: CommunityPostDto | null

  @ApiProperty({ type: () => CommunityPostDto, nullable: true })
  next!: CommunityPostDto | null
}
