import {
  Controller,
  Get,
  Head,
  HttpCode,
  HttpStatus,
  Param,
  Post,
  Req,
  Res,
  StreamableFile,
  applyDecorators,
} from '@nestjs/common'
import { ApiOperation, ApiBody, ApiConsumes, ApiTags } from '@nestjs/swagger'

import { getRequestAuthContext } from '../auth/auth-context'
import { RequireAnyPermissions, RequirePermissions } from '../auth/decorators/auth.decorators'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import type { ApiContractErrorOptions } from '../../openapi/contract-metadata'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import type { SalesOrderDocumentMultipartRequest } from '../sales-orders/documents/sales-order-document-multipart.parser'
import {
  MACHINE_VIEWING_PERMISSION_CREATE,
  MACHINE_VIEWING_PERMISSION_READ,
  MACHINE_VIEWING_PERMISSION_UPDATE,
} from './machine-viewing.contract'
import { MachineViewingPhotoParamsDto, MachineViewingPhotoUploadDto } from './machine-viewing.dto'
import { MachineViewingPhotoService, type MachineViewingPhotoContent } from './machine-viewing-photo.service'

interface ContentResponse {
  status(status: number): unknown
  setHeader(name: string, value: string): unknown
}

const IMAGE_CONTENT = Object.fromEntries(
  ['image/jpeg', 'image/png', 'image/webp'].map(mimeType => [
    mimeType,
    { schema: { type: 'string', format: 'binary' } },
  ]),
)

function contentResult(result: MachineViewingPhotoContent, response: ContentResponse): StreamableFile | undefined {
  response.status(HttpStatus.OK)
  for (const [name, value] of Object.entries(result.headers)) response.setHeader(name, value)
  return result.stream ? new StreamableFile(result.stream) : undefined
}

function contract(operationId: string, mutation = false, errors: ApiContractErrorOptions[] = []) {
  return ApiApplicationContract({
    operationId,
    session: 'required',
    authorization: true,
    csrf: mutation,
    badRequest: true,
    validation: true,
    privateNoStore: true,
    errors: [
      { status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED', ...(mutation ? ['CSRF_REJECTED'] : [])] },
      { status: 422, codes: ['VALIDATION_FAILED'] },
      ...errors,
    ],
  })
}

function contentContract(operationId: string, head = false) {
  return applyDecorators(
    contract(operationId, false, [
      { status: 404, codes: ['MACHINE_VIEWING_PHOTO_NOT_FOUND'] },
      { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
    ]),
    ApiContractResponse({
      status: HttpStatus.OK,
      ...(head
        ? { description: '看机预约照片响应头信息，不返回响应体。' }
        : { content: IMAGE_CONTENT }),
    }),
  )
}

/**
 * 看机预约照片：上传源图 + 读取已合成标签的展示图。
 *
 * 上传入口同时服务新建（create 权限）与编辑（update 权限），因此使用任一权限即可访问。
 */
@ApiTags('machine-viewings')
@Controller('machine-viewings')
export class MachineViewingPhotoController {
  constructor(private readonly photos: MachineViewingPhotoService) {}

  @ApiOperation({
    summary: '上传看机预约照片',
    description: '上传看机预约照片文件；服务端校验文件类型与大小后返回媒体资产信息。',
  })
  @Post('photos')
  @HttpCode(HttpStatus.CREATED)
  @RequireAnyPermissions(MACHINE_VIEWING_PERMISSION_CREATE, MACHINE_VIEWING_PERMISSION_UPDATE)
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
  @ApiContractResponse({ status: HttpStatus.CREATED, type: MachineViewingPhotoUploadDto })
  @contract('machine_viewings_upload_photo', true, [
    { status: 409, codes: ['MACHINE_VIEWING_PHOTO_UNAVAILABLE'] },
    {
      status: 422,
      codes: ['MACHINE_VIEWING_PHOTO_INVALID', 'MACHINE_VIEWING_PHOTO_TOO_LARGE'],
    },
    { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
  ])
  upload(@Req() request: SalesOrderDocumentMultipartRequest): Promise<MachineViewingPhotoUploadDto> {
    return this.photos.upload(getRequestAuthContext(request).userId, request)
  }

  @ApiOperation({
    summary: '读取看机预约照片内容',
    description: '读取看机预约照片的二进制内容，响应使用实际媒体类型而非 JSON 包装。',
  })
  @Get('photos/:assetId/content')
  @RequirePermissions(MACHINE_VIEWING_PERMISSION_READ)
  @contentContract('machine_viewings_photo_content')
  async content(
    @Param() params: MachineViewingPhotoParamsDto,
    @Req() request: object,
    @Res({ passthrough: true }) response: ContentResponse,
  ): Promise<StreamableFile | undefined> {
    const result = await this.photos.content(getRequestAuthContext(request).userId, params.assetId, 'GET')
    return contentResult(result, response)
  }

  @ApiOperation({
    summary: '读取看机预约照片响应头',
    description: '读取看机预约照片的响应头信息，不返回响应体。',
  })
  @Head('photos/:assetId/content')
  @RequirePermissions(MACHINE_VIEWING_PERMISSION_READ)
  @contentContract('machine_viewings_photo_head_content', true)
  async headContent(
    @Param() params: MachineViewingPhotoParamsDto,
    @Req() request: object,
    @Res({ passthrough: true }) response: ContentResponse,
  ): Promise<void> {
    const result = await this.photos.content(getRequestAuthContext(request).userId, params.assetId, 'HEAD')
    contentResult(result, response)
  }
}
