import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Equals, IsBoolean, IsIn, IsInt, IsOptional, IsString, IsUUID, Max, Min } from 'class-validator'
import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'
import { ContainerLoadingItemIdDto } from './container-batch.dto'
import type { OceanChangeKind } from './operations-ocean-change.normalizer'
import { OperationsOceanContainerLineDto } from './operations-ocean-container.dto'

export class OperationsOceanContainerChangeIdDto extends ContainerLoadingItemIdDto {
  @ApiProperty({ format: 'uuid', description: '变更标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') changeId!: string
}
export class OperationsOceanContainerChangeResultDto {
  @ApiProperty({ type: OperationsOceanContainerLineDto }) line!: OperationsOceanContainerLineDto
  @ApiProperty({ format: 'uuid', description: '本次变更或冲正的不可变审计记录 ID。', example: '00000000-0000-4000-8000-000000000001' }) changeId!: string
}
export class OperationsOceanContainerUndoChangeDto {
  @ApiProperty({ format: 'uuid', description: '唯一撤销幂等标识；仅相同重试可复用。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') requestKey!: string
  @ApiProperty({ minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(1) @Max(2_147_483_647) expectedVersion!: number
}
export class OperationsOceanContainerChangeDto {
  @ApiProperty({ format: 'uuid', description: '唯一且不可变的变更幂等标识；仅相同重试可复用。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') requestKey!: string
  @ApiProperty({ enum: ['RECIPIENT', 'COD'], description: '业务类别。可选值：RECIPIENT=收款人；COD=代收货款。', example: 'RECIPIENT' }) @IsIn(['RECIPIENT', 'COD']) kind!: OceanChangeKind
  @ApiProperty({ minimum: 1 , description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(1) @Max(2_147_483_647) expectedVersion!: number
  @ApiProperty({ type: Boolean, enum: [true], description: '必须显式确认复制的修改内容已发送到顺联航群。可选值：true=true。', example: true }) @IsBoolean() @Equals(true) notificationConfirmed!: boolean
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 128, description: 'RECIPIENT 时必填（可为 null）；COD 时禁止填写。', example: '示例收件人' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 128) recipientName?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 128, description: 'RECIPIENT 时必填（可为 null）；COD 时禁止填写。', example: '13800000000' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 128) recipientPhone?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 2000, description: 'RECIPIENT 时必填（可为 null）；COD 时禁止填写。', example: '示例收件地址' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 2000) recipientAddress?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 2000, description: 'RECIPIENT 时必填（可为 null）；COD 时禁止填写。', example: '示例备注' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 2000) remark?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 31, description: 'COD 时必填（可为 null），为非负新台币 decimal(30,2)，传 null 清空；RECIPIENT 时禁止填写。', example: '3680.00' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 31) codAmountTwd?: string | null
}
