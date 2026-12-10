<script setup lang="ts">
import type { ManualNodeFormValues, ManualProtocol } from './manual-node-form.logic'
import type { ProxyNodeDto } from '@/api/generated/types.gen'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import {
  buildManualNodePayload,
  createEmptyManualNodeForm,
  toLocalInput,
  validateManualNodeForm,
} from './manual-node-form.logic'

const props = withDefaults(defineProps<{
  modelValue: boolean
  /** 传入记录表示编辑；密码和链接不回显，留空表示保持原值。 */
  record?: ProxyNodeDto | null
  submitting?: boolean
  error?: string | null
}>(), { record: null, submitting: false, error: null })

const emit = defineEmits<{
  'update:modelValue': [value: boolean]
  'submit': [data: ReturnType<typeof buildManualNodePayload>]
}>()

const PROTOCOL_OPTIONS: Array<{ label: string, value: ManualProtocol }> = [
  { label: 'VLESS', value: 'VLESS' },
  { label: 'SOCKS5', value: 'SOCKS5' },
  { label: 'HTTP', value: 'HTTP' },
  { label: 'SSH', value: 'SSH' },
]

const editing = computed(() => props.record !== null)
const title = computed(() => editing.value ? '编辑手动节点' : '新增手动节点')
const submitLabel = computed(() => editing.value ? '保存' : '创建')
const form = ref<ManualNodeFormValues>(createEmptyManualNodeForm())
const formError = ref('')

watch(() => [props.modelValue, props.record] as const, ([open, record]) => {
  if (!open) {
    return
  }
  formError.value = ''
  form.value = record === null
    ? createEmptyManualNodeForm()
    : {
        host: record.host,
        port: String(record.port),
        protocol: record.protocol,
        publicIp: record.publicIp ?? '',
        countryCode: record.countryCode ?? '',
        countryName: record.countryName ?? '',
        boughtAt: record.boughtAt === null ? '' : toLocalInput(record.boughtAt),
        expiresAt: toLocalInput(record.expiresAt),
        username: record.username ?? '',
        // 凭据不回显：留空表示保持原值，避免在表单里长时间展示密文。
        password: '',
        credentialUri: '',
        remark: record.remark ?? '',
      }
}, { immediate: true })

function submit(): void {
  const message = validateManualNodeForm(form.value, {
    editing: editing.value,
    existingCredentialUri: props.record?.credentialUri ?? null,
  })
  if (message !== null) {
    formError.value = message
    return
  }

  emit('submit', buildManualNodePayload(form.value))
}
</script>

<template>
  <QsGenericModal
    :model-value="props.modelValue"
    :title="title"
    :description="editing
      ? '修改后立即生效；密码和 VLESS 链接留空表示保持原值。'
      : '手动维护的节点与 IPFoxy 节点共用绑定和到期提醒。'"
    size="lg"
    error-title="保存失败"
    :error="props.error || formError || null"
    :submitting="props.submitting"
    @update:model-value="emit('update:modelValue', $event)"
  >
    <div class="gap-3 grid sm:grid-cols-2">
      <div class="flex flex-col gap-1.5">
        <label for="manual-node-host" class="qs-type-form-label">连接地址 *</label>
        <FaInput
          id="manual-node-host"
          v-model="form.host"
          placeholder="IP 或域名"
          maxlength="255"
          :disabled="props.submitting"
        />
      </div>
      <div class="flex flex-col gap-1.5">
        <label for="manual-node-port" class="qs-type-form-label">端口 *</label>
        <FaInput
          id="manual-node-port"
          v-model="form.port"
          inputmode="numeric"
          maxlength="5"
          :disabled="props.submitting"
        />
      </div>
      <div class="flex flex-col gap-1.5">
        <label for="manual-node-protocol" class="qs-type-form-label">协议</label>
        <FaSelect
          id="manual-node-protocol"
          v-model="form.protocol"
          :options="PROTOCOL_OPTIONS"
          :disabled="props.submitting"
        />
      </div>
      <div class="flex flex-col gap-1.5">
        <label for="manual-node-public-ip" class="qs-type-form-label">出口 IP</label>
        <FaInput
          id="manual-node-public-ip"
          v-model="form.publicIp"
          placeholder="可留空"
          maxlength="64"
          :disabled="props.submitting"
        />
      </div>
      <div class="flex flex-col gap-1.5">
        <label for="manual-node-country-code" class="qs-type-form-label">国家码</label>
        <FaInput
          id="manual-node-country-code"
          v-model="form.countryCode"
          placeholder="两位大写，例如 TW"
          maxlength="2"
          :disabled="props.submitting"
        />
      </div>
      <div class="flex flex-col gap-1.5">
        <label for="manual-node-country-name" class="qs-type-form-label">地区名</label>
        <FaInput
          id="manual-node-country-name"
          v-model="form.countryName"
          placeholder="例如 台湾 · 台北"
          maxlength="64"
          :disabled="props.submitting"
        />
      </div>
      <div class="flex flex-col gap-1.5">
        <label for="manual-node-bought-at" class="qs-type-form-label">购买时间</label>
        <FaInput
          id="manual-node-bought-at"
          v-model="form.boughtAt"
          type="datetime-local"
          :disabled="props.submitting"
        />
      </div>
      <div class="flex flex-col gap-1.5">
        <label for="manual-node-expires-at" class="qs-type-form-label">到期时间 *</label>
        <FaInput
          id="manual-node-expires-at"
          v-model="form.expiresAt"
          type="datetime-local"
          :disabled="props.submitting"
        />
      </div>
      <div class="flex flex-col gap-1.5">
        <label for="manual-node-username" class="qs-type-form-label">账号</label>
        <FaInput
          id="manual-node-username"
          v-model="form.username"
          placeholder="与密码成对填写"
          maxlength="128"
          :disabled="props.submitting"
        />
      </div>
      <div class="flex flex-col gap-1.5">
        <label for="manual-node-password" class="qs-type-form-label">密码</label>
        <FaInput
          id="manual-node-password"
          v-model="form.password"
          type="password"
          :placeholder="editing ? '留空表示不修改' : '与账号成对填写'"
          maxlength="512"
          :disabled="props.submitting"
        />
      </div>
      <div class="flex flex-col gap-1.5 sm:col-span-2">
        <label for="manual-node-credential-uri" class="qs-type-form-label">VLESS 专用链接</label>
        <FaInput
          id="manual-node-credential-uri"
          v-model="form.credentialUri"
          :placeholder="editing ? '留空表示不修改；必须 vless:// 开头' : 'vless://…；协议为 VLESS 时必填'"
          maxlength="4096"
          :disabled="props.submitting"
        />
      </div>
      <div class="flex flex-col gap-1.5 sm:col-span-2">
        <label for="manual-node-remark" class="qs-type-form-label">备注</label>
        <FaInput
          id="manual-node-remark"
          v-model="form.remark"
          placeholder="供应商或用途"
          maxlength="255"
          :disabled="props.submitting"
        />
      </div>
    </div>

    <template #footer>
      <FaButton
        type="button"
        variant="outline"
        :disabled="props.submitting"
        @click="emit('update:modelValue', false)"
      >
        取消
      </FaButton>
      <FaButton type="button" :loading="props.submitting" @click="submit">
        {{ submitLabel }}
      </FaButton>
    </template>
  </QsGenericModal>
</template>
