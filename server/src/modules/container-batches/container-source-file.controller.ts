import { Controller, Get, Head, HttpCode, Param, Post, Req, Res, StreamableFile, applyDecorators } from '@nestjs/common'
import { ApiOperation, ApiBody, ApiConsumes, ApiTags } from '@nestjs/swagger'
import { ApiApplicationContract } from '../../openapi/api-contract.decorator'
import { ApiContractResponse } from '../../openapi/contract-response.decorator'
import { getRequestAuthContext } from '../auth/auth-context'
import { RequirePermissions } from '../auth/decorators/auth.decorators'
import type { SalesOrderDocumentMultipartRequest } from '../sales-orders/documents/sales-order-document-multipart.parser'
import { ContainerSourceFileDto, ContainerSourceFileIdDto } from './container-source-file.dto'
import { CONTAINER_SOURCE_MIME, ContainerSourceFileService } from './container-source-file.service'

function contract(operationId: string, mutation = false, requiresBatch = true) {
  return ApiApplicationContract({ operationId, session: 'required', authorization: true, csrf: mutation, badRequest: true, validation: true, privateNoStore: true,
    errors: [{ status: 403, codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED', ...(mutation ? ['CSRF_REJECTED'] : [])] },
      ...(requiresBatch ? [{ status: 404 as const, codes: ['CONTAINER_BATCH_NOT_FOUND', 'CONTAINER_SOURCE_FILE_NOT_FOUND'] }] : []),
      { status: 422, codes: ['VALIDATION_FAILED', ...(mutation ? [...(requiresBatch ? ['CONTAINER_SOURCE_FILE_LOCKED'] : []), 'CONTAINER_SOURCE_FILE_INVALID', 'CONTAINER_SOURCE_FILE_TOO_LARGE', 'OCEAN_FREIGHT_SOURCE_FILE_UNAVAILABLE'] : [])] },
      { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] }] })
}
function binaryContract(operationId: string, head = false) {
  return applyDecorators(contract(operationId), ApiContractResponse({ status: 200, ...(head ? { description: '源文件响应头信息，不返回响应体。' } : { content: { [CONTAINER_SOURCE_MIME]: { schema: { type: 'string', format: 'binary' } } } }) }))
}
interface FileResponse { setHeader(name: string, value: string): unknown }

@ApiTags('container-batches')
@Controller('container-batches')
export class ContainerSourceFileController {
  constructor(private readonly files: ContainerSourceFileService) {}
  @ApiOperation({
    summary: '创建柜次来源文件',
    description: '创建柜次来源文件；请求字段按 DTO 校验，成功后返回创建结果。',
  })
  @Post('source-file-uploads') @HttpCode(201) @RequirePermissions('container-batches:create') @ApiConsumes('multipart/form-data')
  @ApiBody({ schema: { type: 'object', required: ['mediaType', 'file'], additionalProperties: false, properties: { mediaType: { type: 'string', enum: ['DOCUMENT'], description: '上传媒体类型。', example: 'DOCUMENT' }, file: { type: 'string', format: 'binary', description: '上传文件内容。' } } } })
  @ApiContractResponse({ status: 201, type: ContainerSourceFileDto }) @contract('container_source_files_upload_for_create', true, false)
  uploadForCreate(@Req() request: SalesOrderDocumentMultipartRequest) { return this.files.uploadForCreate(getRequestAuthContext(request).userId, request) }

  @ApiOperation({
    summary: '上传柜次来源文件',
    description: '上传柜次来源文件文件；服务端校验文件类型与大小后返回媒体资产信息。',
  })
  @Post(':id/source-file-uploads') @HttpCode(201) @RequirePermissions('container-batches:read', 'container-batches:update') @ApiConsumes('multipart/form-data')
  @ApiBody({ schema: { type: 'object', required: ['mediaType', 'file'], additionalProperties: false, properties: { mediaType: { type: 'string', enum: ['DOCUMENT'], description: '上传媒体类型。', example: 'DOCUMENT' }, file: { type: 'string', format: 'binary', description: '上传文件内容。' } } } })
  @ApiContractResponse({ status: 201, type: ContainerSourceFileDto }) @contract('container_source_files_upload', true)
  upload(@Param() params: ContainerSourceFileIdDto, @Req() request: SalesOrderDocumentMultipartRequest) { return this.files.upload(getRequestAuthContext(request).userId, params.id, request) }

  @ApiOperation({
    summary: '查询柜次来源文件详情',
    description: '按请求标识查询柜次来源文件详情；受登录身份、操作权限与数据范围约束。',
  })
  @Get(':id/source-file') @RequirePermissions('container-batches:read') @ApiContractResponse({ status: 200, type: ContainerSourceFileDto }) @contract('container_source_files_get')
  metadata(@Param() params: ContainerSourceFileIdDto) { return this.files.metadata(params.id) }

  @ApiOperation({
    summary: '下载柜次来源文件',
    description: '下载柜次来源文件内容，响应使用实际媒体类型而非 JSON 包装。',
  })
  @Get(':id/source-file/content') @RequirePermissions('container-batches:read') @binaryContract('container_source_files_download')
  async download(@Param() params: ContainerSourceFileIdDto, @Res({ passthrough: true }) response: FileResponse) {
    const result = await this.files.content(params.id, 'GET')
    for (const [key, value] of Object.entries(result.headers)) response.setHeader(key, value)
    return result.stream ? new StreamableFile(result.stream) : undefined
  }
  @ApiOperation({
    summary: '读取柜次来源文件响应头',
    description: '读取柜次来源文件的响应头信息，不返回响应体。',
  })
  @Head(':id/source-file/content') @RequirePermissions('container-batches:read') @binaryContract('container_source_files_head', true)
  async head(@Param() params: ContainerSourceFileIdDto, @Res({ passthrough: true }) response: FileResponse) {
    const result = await this.files.content(params.id, 'HEAD')
    for (const [key, value] of Object.entries(result.headers)) response.setHeader(key, value)
  }
}
