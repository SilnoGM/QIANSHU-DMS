import type { IncomingHttpHeaders } from 'node:http'
import type { Readable } from 'node:stream'

import { HttpStatus } from '@nestjs/common'
import busboy from 'busboy'

import { ApiException } from '../../infrastructure/http/api.exception'

const MAXIMUM_FILE_BYTES = 50 * 1024 * 1024
const MAXIMUM_MULTIPART_OVERHEAD_BYTES = 64 * 1024

export interface SeaExpressBillUploadRequest extends Readable {
  readonly headers: IncomingHttpHeaders
}

function invalid(message = '海快账单上传格式无效'): ApiException {
  return new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, 'SEA_EXPRESS_BILL_UPLOAD_INVALID', message)
}

/** 单文件 multipart 上传：只接受字段名 file，文件内容整体读入内存（上限 50 MiB）。 */
export async function readSeaExpressBillUpload(
  request: SeaExpressBillUploadRequest,
): Promise<{ buffer: Buffer, fileName: string }> {
  const contentLength = request.headers['content-length']
  if (typeof contentLength === 'string' && /^\d+$/u.test(contentLength)) {
    if (Number(contentLength) > MAXIMUM_FILE_BYTES + MAXIMUM_MULTIPART_OVERHEAD_BYTES) {
      throw invalid('海快账单文件超过 50 MiB')
    }
  }

  let multipart: busboy.Busboy
  try {
    multipart = busboy({
      defParamCharset: 'utf8',
      headers: request.headers,
      limits: { fieldNameSize: 64, fields: 0, fileSize: MAXIMUM_FILE_BYTES + 1, files: 1, headerPairs: 100 },
      preservePath: false,
    })
  }
  catch {
    throw invalid()
  }

  return new Promise((resolve, reject) => {
    let fileSeen = false
    let fileName = ''
    let size = 0
    const chunks: Buffer[] = []
    let failure: ApiException | null = null

    multipart.on('file', (field, stream, info) => {
      if (fileSeen || field !== 'file' || info.filename.length === 0) {
        failure ??= invalid()
        stream.resume()
        return
      }
      fileSeen = true
      fileName = info.filename
      stream.on('data', (chunk: Buffer) => {
        size += chunk.length
        if (size > MAXIMUM_FILE_BYTES) {
          failure ??= invalid('海快账单文件超过 50 MiB')
          stream.resume()
          return
        }
        chunks.push(chunk)
      })
      stream.on('limit', () => {
        failure ??= invalid('海快账单文件超过 50 MiB')
      })
    })
    multipart.on('error', () => reject(invalid()))
    multipart.on('finish', () => {
      if (failure !== null) {
        reject(failure)
        return
      }
      if (!fileSeen || size === 0) {
        reject(invalid('请选择海快账单文件'))
        return
      }
      resolve({ buffer: Buffer.concat(chunks), fileName })
    })
    request.pipe(multipart)
  })
}
