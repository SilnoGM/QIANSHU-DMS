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
  @ApiPropertyOptional({ enum: COMMUNITY_POST_CATEGORY_VALUES, description: '分类。可选值：ALL=全部；RECEIPT=收款；PURCHASE=采购；PACKAGING=包装；STORAGE=寄仓；SLH_SETTLEMENT=顺联航结算；SEA_EXPRESS=海运快运；OTHER=其他。', example: 'ALL' })
  @IsOptional() @IsIn(COMMUNITY_POST_CATEGORY_VALUES) category?: CommunityPostCategory

  @ApiPropertyOptional({ type: 'boolean', description: '仅返回精选帖子。', example: true })
  @IsOptional()
  @Transform(({ value }): unknown => value === 'true' ? true : value === 'false' ? false : value)
  @IsBoolean() featured?: boolean

  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number

  @ApiPropertyOptional({ default: 20, maximum: 50, description: '每页返回条数。', example: 20 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(50) pageSize?: number
}

export class CommunityAdminPostListQueryDto extends CommunityPostListQueryDto {
  @ApiPropertyOptional({ enum: COMMUNITY_POST_ADMIN_STATUS_VALUES, description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  @IsOptional() @IsIn(COMMUNITY_POST_ADMIN_STATUS_VALUES) status?: CommunityPostStatus
}

export class CommunityPostCreateDto {
  @ApiProperty({ enum: COMMUNITY_POST_CATEGORY_VALUES, description: '分类。可选值：INDUSTRY_NEWS=INDUSTRY_NEWS；EXPERIENCE=EXPERIENCE；TIPS=TIPS；CHATTER=CHATTER。', example: 'INDUSTRY_NEWS' })
  @IsIn(COMMUNITY_POST_CATEGORY_VALUES) category!: CommunityPostCategory

  @ApiProperty({ maxLength: COMMUNITY_POST_TITLE_MAX_LENGTH, description: '标题。', example: '示例标题' })
  @IsString() @IsUnicodeCodePointLength(1, COMMUNITY_POST_TITLE_MAX_LENGTH) title!: string

  @ApiProperty({ maxLength: COMMUNITY_POST_CONTENT_MAX_LENGTH, description: '内容。', example: '示例文本' })
  @IsString() @IsUnicodeCodePointLength(1, COMMUNITY_POST_CONTENT_MAX_LENGTH) content!: string

  @ApiPropertyOptional({
    example: '示例文本',
    maxLength: COMMUNITY_POST_HTML_MAX_LENGTH,
    description: '富文本 HTML；提交后由服务端净化并以提取出的纯文本覆盖 content。',
  })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, COMMUNITY_POST_HTML_MAX_LENGTH) contentHtml?: string
}

/** PATCH 语义：至少提供一个字段；分类/标题/正文的校验规则与创建一致。 */
export class CommunityPostUpdateDto {
  @ApiPropertyOptional({ enum: COMMUNITY_POST_CATEGORY_VALUES, description: '分类。可选值：INDUSTRY_NEWS=INDUSTRY_NEWS；EXPERIENCE=EXPERIENCE；TIPS=TIPS；CHATTER=CHATTER。', example: 'INDUSTRY_NEWS' })
  @IsOptional() @IsIn(COMMUNITY_POST_CATEGORY_VALUES) category?: CommunityPostCategory

  @ApiPropertyOptional({ maxLength: COMMUNITY_POST_TITLE_MAX_LENGTH, description: '标题。', example: '示例标题' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, COMMUNITY_POST_TITLE_MAX_LENGTH) title?: string

  @ApiPropertyOptional({ maxLength: COMMUNITY_POST_CONTENT_MAX_LENGTH, description: '内容。', example: '示例文本' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, COMMUNITY_POST_CONTENT_MAX_LENGTH) content?: string

  @ApiPropertyOptional({
    example: '示例文本',
    maxLength: COMMUNITY_POST_HTML_MAX_LENGTH,
    description: '富文本 HTML；提交后由服务端净化并以提取出的纯文本覆盖 content。',
  })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, COMMUNITY_POST_HTML_MAX_LENGTH) contentHtml?: string
}

export class CommunityCommentCreateDto {
  @ApiProperty({ maxLength: 1000, description: '内容。', example: '示例文本' })
  @IsString() @IsUnicodeCodePointLength(1, 1000) content!: string

  @ApiPropertyOptional({ type: 'string', format: 'uuid', description: '回复某条评论时传父评论 id。', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional() @IsUUID('4') parentCommentId?: string
}

export class CommunityCommentListQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number

  @ApiPropertyOptional({ default: 20, maximum: 50, description: '每页返回条数。', example: 20 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(50) pageSize?: number

  @ApiPropertyOptional({
    example: 'CREATED_DESC',
    enum: COMMUNITY_COMMENT_SORT_VALUES,
    default: 'time',
    description: 'time 按时间排序，hot 按讨论回复量排序。',
  })
  @IsOptional() @IsIn(COMMUNITY_COMMENT_SORT_VALUES) sort?: CommunityCommentSort
}

export class CommunityNeighborQueryDto {
  @ApiPropertyOptional({ enum: COMMUNITY_POST_CATEGORY_VALUES, description: '分类。可选值：ALL=全部；RECEIPT=收款；PURCHASE=采购；PACKAGING=包装；STORAGE=寄仓；SLH_SETTLEMENT=顺联航结算；SEA_EXPRESS=海运快运；OTHER=其他。', example: 'ALL' })
  @IsOptional() @IsIn(COMMUNITY_POST_CATEGORY_VALUES) category?: CommunityPostCategory
}

export class CommunityPostStatusUpdateDto {
  @ApiProperty({
    example: 'PUBLISHED',
    enum: COMMUNITY_POST_STATUS_TRANSITION_VALUES,
    description: '管理员隐藏或恢复帖子；作者删除使用 DELETE 接口。',
  })
  @IsIn(COMMUNITY_POST_STATUS_TRANSITION_VALUES) status!: 'PUBLISHED' | 'HIDDEN'
}

export class CommunityPostFeaturedUpdateDto {
  @ApiProperty({ type: 'boolean', description: '设为精选或取消精选。', example: true })
  @IsBoolean() featured!: boolean
}

export class CommunityPostIdParamsDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4') id!: string
}

export class CommunityPostImageParamsDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '资产标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4') assetId!: string
}

export class CommunityCommentPinParamsDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '贴文标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4') postId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '评论标识。', example: '00000000-0000-4000-8000-000000000002' })
  @IsUUID('4') commentId!: string
}

export class CommunityPostImageUploadDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  mediaAssetId!: string

  @ApiProperty({ type: 'string', description: '文件名。', example: 'example.png' })
  fileName!: string
}

export class CommunityPostAuthorDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  displayName!: string

  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' })
  avatarUrl!: string | null
}

export class CommunityPostDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: () => CommunityPostAuthorDto })
  author!: CommunityPostAuthorDto

  @ApiProperty({ enum: COMMUNITY_POST_CATEGORY_VALUES, description: '分类。可选值：INDUSTRY_NEWS=INDUSTRY_NEWS；EXPERIENCE=EXPERIENCE；TIPS=TIPS；CHATTER=CHATTER。', example: 'INDUSTRY_NEWS' })
  category!: CommunityPostCategory

  @ApiProperty({ type: 'string', description: '标题。', example: '示例标题' })
  title!: string

  @ApiProperty({ type: 'string', description: '内容。', example: '示例文本' })
  content!: string

  @ApiProperty({ type: 'string', nullable: true, description: '服务端净化后的富文本 HTML。', example: '示例文本' })
  contentHtml!: string | null

  @ApiProperty({ type: 'boolean', description: '管理员是否将该帖子设为精选。', example: true })
  isFeatured!: boolean

  @ApiProperty({ type: 'string', format: 'date-time', description: '已发布时间。', example: '2026-12-01T08:00:00.000Z' })
  publishedAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已编辑时间。', example: '2026-12-01T08:00:00.000Z' })
  editedAt!: string | null

  @ApiProperty({ type: 'integer', description: '视图数量。', example: 1 })
  viewCount!: number

  @ApiProperty({ type: 'integer', description: '点赞数量。', example: 1 })
  likeCount!: number

  @ApiProperty({ type: 'integer', description: '评论数量。', example: 1 })
  commentCount!: number

  @ApiProperty({ type: 'boolean', description: '当前登录用户是否已点赞。', example: true })
  likedByMe!: boolean

  @ApiProperty({ type: 'boolean', description: '当前登录用户是否为作者。', example: true })
  isOwn!: boolean
}

export class CommunityPostPageDto {
  @ApiProperty({ type: () => [CommunityPostDto], description: '当前页数据列表。' })
  items!: CommunityPostDto[]

  @ApiProperty({ type: 'integer', description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', description: '符合条件的总记录数。', example: 1 })
  total!: number
}

export class CommunityAdminPostDto extends CommunityPostDto {
  @ApiProperty({ enum: COMMUNITY_POST_ADMIN_STATUS_VALUES, description: '当前状态。可选值：PUBLISHED=已发布；HIDDEN=隐藏；DELETED=已删除。', example: 'PUBLISHED' })
  status!: CommunityPostStatus

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '隐藏时间。', example: '2026-12-01T08:00:00.000Z' })
  hiddenAt!: string | null

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已删除时间。', example: '2026-12-01T08:00:00.000Z' })
  deletedAt!: string | null
}

export class CommunityAdminPostPageDto {
  @ApiProperty({ type: () => [CommunityAdminPostDto], description: '当前页数据列表。' })
  items!: CommunityAdminPostDto[]

  @ApiProperty({ type: 'integer', description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', description: '符合条件的总记录数。', example: 1 })
  total!: number
}

export class CommunityCommentDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '帖子标识。', example: '00000000-0000-4000-8000-000000000001' })
  postId!: string

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '上级标识。', example: '00000000-0000-4000-8000-000000000001' })
  parentId!: string | null

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '根标识。', example: '00000000-0000-4000-8000-000000000001' })
  rootId!: string | null

  @ApiProperty({ type: 'integer', minimum: 0, maximum: 5, description: '深度。', example: 1 })
  depth!: number

  @ApiProperty({ type: () => CommunityPostAuthorDto })
  author!: CommunityPostAuthorDto

  @ApiProperty({ type: () => CommunityPostAuthorDto, nullable: true, description: '被回复人。' })
  replyTo!: CommunityPostAuthorDto | null

  @ApiProperty({ type: 'string', description: '内容。', example: '示例文本' })
  content!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'boolean', description: '是否本人。', example: true })
  isOwn!: boolean

  @ApiProperty({ type: 'boolean', description: '是否为当前贴文的置顶评论；仅根评论可能为 true。', example: false })
  isPinned!: boolean

  @ApiProperty({ type: () => [CommunityCommentDto], description: '回复。' })
  replies!: CommunityCommentDto[]
}

export class CommunityCommentPageDto {
  @ApiProperty({ type: () => [CommunityCommentDto], description: '当前页数据列表。' })
  items!: CommunityCommentDto[]

  @ApiProperty({ type: 'integer', description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', description: '根评论总数，用于分页。', example: 1 })
  rootTotal!: number

  @ApiProperty({ type: 'integer', description: '全部已发布评论（含回复）总数。', example: 1 })
  total!: number
}

export class CommunityLikeResultDto {
  @ApiProperty({ type: 'boolean', description: '已点赞。', example: true })
  liked!: boolean

  @ApiProperty({ type: 'integer', description: '点赞数量。', example: 1 })
  likeCount!: number
}

export class CommunityViewResultDto {
  @ApiProperty({ type: 'boolean', description: '本次是否首次计入阅读量。', example: true })
  counted!: boolean

  @ApiProperty({ type: 'integer', description: '视图数量。', example: 1 })
  viewCount!: number
}

export class CommunityRelatedPostListDto {
  @ApiProperty({ type: () => [CommunityPostDto], description: '当前页数据列表。' })
  items!: CommunityPostDto[]
}

export class CommunityPostNeighborsDto {
  @ApiProperty({ type: () => CommunityPostDto, nullable: true , description: '前一个。' })
  previous!: CommunityPostDto | null

  @ApiProperty({ type: () => CommunityPostDto, nullable: true , description: '下一个。' })
  next!: CommunityPostDto | null
}
