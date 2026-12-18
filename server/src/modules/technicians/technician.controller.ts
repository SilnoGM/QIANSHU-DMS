import {
  Body,
  Controller,
  Delete,
  Get,
  Head,
  HttpCode,
  HttpStatus,
  Param,
  Patch,
  Post,
  Query,
  Req,
  Res,
  StreamableFile,
} from '@nestjs/common'
import { ApiOperation, ApiBody, ApiConsumes, ApiTags } from '@nestjs/swagger'

import { getRequestId } from '../../infrastructure/http/request-id.middleware'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../openapi/contract-metadata'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { RequireAuthenticatedSession, RequirePermissions } from '../auth/decorators/auth.decorators'
import { CurrentUserId } from '../auth/decorators/current-user-id.decorator'
import { TECHNICIAN_PERMISSION_CODES } from '../access-control/permission.constants'
import type { SalesOrderDocumentMultipartRequest } from '../sales-orders/documents/sales-order-document-multipart.parser'
import {
  TechnicianCreateDto,
  TechnicianDto,
  TechnicianIdParamsDto,
  TechnicianImageUploadDto,
  TechnicianListDto,
  TechnicianListQueryDto,
  TechnicianUpdateDto,
} from './technician.dto'
import { TechnicianImageService, type TechnicianImageContent } from './technician-image.service'
import { TechnicianService, type TechnicianCommandContext } from './technician.service'

const TECHNICIAN_MANAGE_OWN_PERMISSION = TECHNICIAN_PERMISSION_CODES[0]

function mutationContract(
  operationId: string,
  errors: ApiContractErrorOptions[] = [],
) {
  return ApiApplicationContract({
    operationId,
    session: 'required',
    authorization: true,
    csrf: true,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED', 'CSRF_REJECTED'] },
      { status: 422, codes: ['VALIDATION_FAILED', 'TECHNICIAN_INVALID'] },
      ...errors,
    ],
  })
}

function context(request: object): TechnicianCommandContext {
  return {
    actorUserId: getRequestAuthContext(request).userId,
    requestId: getRequestId(request),
  }
}

interface ContentResponse {
  status(value: number): unknown
  setHeader(name: string, value: string): unknown
}

function deliverImage(result: TechnicianImageContent, response: ContentResponse) {
  response.status(200)
  for (const [name, value] of Object.entries(result.headers)) {
    response.setHeader(name, value)
  }
  return result.stream ? new StreamableFile(result.stream) : undefined
}

const IMAGE_CONTENT = Object.fromEntries(
  ['image/jpeg', 'image/png', 'image/webp'].map(mime => [
    mime,
    { schema: { type: 'string', format: 'binary' } },
  ]),
)

@ApiTags('technicians')
@Controller('technicians')
export class TechnicianController {
  constructor(
    private readonly technicians: TechnicianService,
    private readonly images: TechnicianImageService,
  ) {}

  @Get()
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.OK, type: TechnicianListDto })
  @ApiApplicationContract({
    summary: '查询师傅列表',
    description: '分页查询师傅，支持接口声明的筛选、分页与排序条件。',
    operationId: 'technicians_list',
    session: 'required',
    authorization: false,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: ['PASSWORD_CHANGE_REQUIRED'] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
    ],
  })
  list(
    @Query() query: TechnicianListQueryDto,
    @CurrentUserId() userId: string,
  ): Promise<TechnicianListDto> {
    return this.technicians.list(userId, query.kind)
  }

  @Post('image-uploads')
  @HttpCode(HttpStatus.CREATED)
  @RequirePermissions(TECHNICIAN_MANAGE_OWN_PERMISSION)
  @ApiConsumes('multipart/form-data')
  @ApiBody({
    schema: {
      type: 'object',
      required: ['mediaType', 'file'],
      additionalProperties: false,
      properties: {
        mediaType: { type: 'string', enum: ['IMAGE'], description: '上传媒体类型。', example: 'IMAGE' },
        file: { type: 'string', format: 'binary', description: '上传文件内容。' },
      },
    },
  })
  @ApiContractResponse({ status: HttpStatus.CREATED, type: TechnicianImageUploadDto })
  @ApiApplicationContract({
    summary: '上传师傅图片',
    description: '上传师傅图片文件；服务端校验文件类型与大小后返回媒体资产信息。',
    operationId: 'technicians_upload_image',
    session: 'required',
    authorization: true,
    csrf: true,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED', 'CSRF_REJECTED'] },
      {
        status: 422,
        codes: ['VALIDATION_FAILED', 'TECHNICIAN_IMAGE_INVALID', 'TECHNICIAN_IMAGE_TOO_LARGE'],
      },
      { status: 409, codes: ['TECHNICIAN_IMAGE_UNAVAILABLE'] },
      { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
    ],
  })
  uploadImage(
    @Req() request: SalesOrderDocumentMultipartRequest,
  ): Promise<TechnicianImageUploadDto> {
    return this.images.upload(getRequestAuthContext(request).userId, request)
  }

  @Get(':id/image-content')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.OK, content: IMAGE_CONTENT })
  @ApiApplicationContract({
    summary: '读取师傅图片内容',
    description: '读取师傅图片的二进制内容，响应使用实际媒体类型而非 JSON 包装。',
    operationId: 'technicians_image_content',
    session: 'required',
    authorization: false,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: ['PASSWORD_CHANGE_REQUIRED'] },
      { status: 404, codes: ['TECHNICIAN_IMAGE_NOT_FOUND'] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
      { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
    ],
  })
  async image(
    @Param() params: TechnicianIdParamsDto,
    @Res({ passthrough: true }) response: ContentResponse,
  ): Promise<StreamableFile | undefined> {
    return deliverImage(await this.images.content(params.id, 'GET'), response)
  }

  @Head(':id/image-content')
  @RequireAuthenticatedSession()
  @ApiContractResponse({ status: HttpStatus.OK, description: '师傅图片响应头信息，不返回响应体。' })
  @ApiApplicationContract({
    summary: '读取师傅图片响应头',
    description: '读取师傅图片的响应头信息，不返回响应体。',
    operationId: 'technicians_head_image_content',
    session: 'required',
    authorization: false,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: ['PASSWORD_CHANGE_REQUIRED'] },
      { status: 404, codes: ['TECHNICIAN_IMAGE_NOT_FOUND'] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
      { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
    ],
  })
  async headImage(
    @Param() params: TechnicianIdParamsDto,
    @Res({ passthrough: true }) response: ContentResponse,
  ): Promise<void> {
    deliverImage(await this.images.content(params.id, 'HEAD'), response)
  }

  @ApiOperation({
    summary: '创建师傅',
    description: '创建师傅；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post()
  @RequirePermissions(TECHNICIAN_MANAGE_OWN_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.CREATED, type: TechnicianDto })
  @mutationContract('technicians_create')
  create(
    @Body() body: TechnicianCreateDto,
    @Req() request: object,
  ): Promise<TechnicianDto> {
    return this.technicians.create(context(request), body)
  }

  @ApiOperation({
    summary: '更新师傅',
    description: '更新师傅；并发写操作按接口要求携带版本号，并返回更新后的数据。',
  })
  @Patch(':id')
  @RequirePermissions(TECHNICIAN_MANAGE_OWN_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.OK, type: TechnicianDto })
  @mutationContract('technicians_update', [
    { status: 404, codes: ['TECHNICIAN_NOT_FOUND'] },
  ])
  update(
    @Param() params: TechnicianIdParamsDto,
    @Body() body: TechnicianUpdateDto,
    @Req() request: object,
  ): Promise<TechnicianDto> {
    return this.technicians.update(context(request), params.id, body)
  }

  @ApiOperation({
    summary: '删除师傅',
    description: '删除师傅指定记录；存在进行中或受保护关联时按业务规则拒绝。',
  })
  @Delete(':id')
  @HttpCode(HttpStatus.NO_CONTENT)
  @RequirePermissions(TECHNICIAN_MANAGE_OWN_PERMISSION)
  @ApiContractResponse({ status: HttpStatus.NO_CONTENT })
  @mutationContract('technicians_delete', [
    { status: 404, codes: ['TECHNICIAN_NOT_FOUND'] },
  ])
  async remove(
    @Param() params: TechnicianIdParamsDto,
    @Req() request: object,
  ): Promise<void> {
    await this.technicians.delete(context(request), params.id)
  }
}
