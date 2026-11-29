<script setup lang="ts">
import type { PackagingCostContext, PackagingCostDraft, PackagingCostField, PackagingImageError } from './packaging-cost.logic'
import type { PaymentRecipientAccountInputDto } from '@/api/generated/types.gen'
import MoneyInput from '@/components/base/MoneyInput/index.vue'
import QsDictionarySelect from '@/components/business/QsDictionarySelect/index.vue'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import QsPaymentRecipientEditor from '@/components/business/QsPaymentRecipientEditor/index.vue'
import { validatePaymentRecipientAccounts } from '@/components/business/QsPaymentRecipientEditor/logic'
import RecipientImage from '@/components/business/QsPaymentRecipientEditor/RecipientImage.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import { comboboxSearchFilter } from '@/utils/search-keyword'
import { IMAGE_ONLY_ACCEPT } from '@/utils/upload-policy'
import { PACKAGING_DEFAULT_VENDOR, PACKAGING_IMAGE_LIMIT, PACKAGING_RECIPIENT_METHODS, validatePackagingCost } from './packaging-cost.logic'
import { createPackagingImagePreview } from './packaging-image-preview'
import { usePackagingVendorProfile } from './use-packaging-vendor-profile'

const props = withDefaults(defineProps<{
  modelValue: boolean
  context: PackagingCostContext | null
  loading?: boolean
  error?: string | null
  submitting?: boolean
  draftLocked?: boolean
  submitError?: string
  submitDisabled?: boolean
  submitDisabledHint?: string | null
}>(), { loading: false, error: null, submitting: false, draftLocked: false, submitError: '', submitDisabled: false, submitDisabledHint: null })
const emit = defineEmits<{
  'update:modelValue': [value: boolean]
  'reload': []
  'retrySubmit': []
  'submit': [draft: PackagingCostDraft]
}>()
const { t } = useI18n()
const vendorLabelId = useId()
const { currencies, loading: currencyLoading, errorMessage: currencyError, resolve, reload: reloadCurrencies } = useCurrencyCatalog()
const cny = computed(() => resolve('CNY'))
const currencyReady = computed(() => !currencyLoading.value && !currencyError.value && Boolean(cny.value?.enabled))
const form = useTemplateRef<{ validate: () => Promise<{ valid: boolean }>, setFieldError: (field: string, message: string | undefined) => void }>('form')
const formKey = ref(0)
const validating = ref(false)
const fields = ref(emptyFields())
const recipientBusy = ref(false)
const account = useAppAccountStore()
const vendorProfile = usePackagingVendorProfile(
  computed(() => props.modelValue && !props.submitDisabled && Boolean(props.context)),
  computed(() => account.authEpoch),
  computed(() => fields.value.vendor),
)
const recipientsReady = computed(() => !recipientBusy.value && (fields.value.vendor !== 'CHENGXIN' || vendorProfile.ready.value))
const imageGroups = ['packagingImages', 'quotationImages'] as const
type ImageGroup = typeof imageGroups[number]
const imageUrls = ref<Record<ImageGroup, string[]>>({ packagingImages: [], quotationImages: [] })
const uploadErrors = ref<Partial<Record<ImageGroup, PackagingImageError>>>({})
const previews = shallowRef(createPreviews())
const vendorOptions = computed(() => [
  { value: 'CHENGXIN', label: PACKAGING_DEFAULT_VENDOR },
  { value: 'OTHER', label: t('warehousePackagingCost.otherVendor') },
])
const details = computed(() => ['shipmentNo', 'shippingMarkText', 'purchaseOrderNo', 'salesOrderNo'].map(key => ({
  key,
  value: props.context?.[key as keyof PackagingCostContext] || t(key === 'salesOrderNo' ? 'warehousePackagingCost.noSalesSource' : 'warehousePackagingCost.notRecorded'),
})))
// FaForm 会同步其 model；传入独立快照，避免字段注册或卸载改写图片会话及业务草稿。
const formModel = computed(() => ({ ...fields.value, paymentRecipients: fields.value.paymentRecipients.map(item => ({ ...item })), packagingImages: [...imageUrls.value.packagingImages], quotationImages: [...imageUrls.value.quotationImages] }))
const validation = computed(() => validatePackagingCost({
  ...fields.value,
  packagingImages: previews.value.packagingImages.files(imageUrls.value.packagingImages),
  quotationImages: previews.value.quotationImages.files(imageUrls.value.quotationImages),
}, cny.value?.minorUnit ?? 2))
const rules = Object.fromEntries(['packagingTypeValue', 'vendor', 'amount', ...imageGroups, 'remark', 'paymentRecipients'].map(field => [field, () => {
  if (field === 'paymentRecipients') {
    const error = fields.value.vendor === 'OTHER' ? validatePaymentRecipientAccounts(fields.value.paymentRecipients, 1, PACKAGING_RECIPIENT_METHODS) : null
    return error ? t(error) : true
  }
  const error = uploadErrors.value[field as ImageGroup] ?? validation.value.errors[field as PackagingCostField]
  return error ? t(`warehousePackagingCost.errors.${error}`) : true
}]))

function emptyFields() {
  return { packagingTypeValue: null as string | null, vendor: null as string | null, amount: null as string | null, remark: '', paymentRecipients: [] as PaymentRecipientAccountInputDto[] }
}

function createPreviews() {
  return Object.fromEntries(imageGroups.map(group => [group, createPackagingImagePreview({
    createObjectURL: file => URL.createObjectURL(file),
    revokeObjectURL: url => URL.revokeObjectURL(url),
    onError: (error) => {
      uploadErrors.value[group] = error ?? undefined
      form.value?.setFieldError(group, error ? t(`warehousePackagingCost.errors.${error}`) : undefined)
    },
  })])) as Record<ImageGroup, ReturnType<typeof createPackagingImagePreview>>
}

function releasePreviews() {
  imageGroups.forEach(group => previews.value[group].dispose())
}

function resetDraft() {
  releasePreviews()
  fields.value = emptyFields()
  imageUrls.value = { packagingImages: [], quotationImages: [] }
  uploadErrors.value = {}
  previews.value = createPreviews()
  // 更换实例隔离 FaImageUpload 在 await afterUpload 后的旧 model 写入。
  formKey.value += 1
  validating.value = false
  recipientBusy.value = false
}

function updateVendor(value: unknown) {
  fields.value.vendor = value === 'CHENGXIN' || value === 'OTHER' ? value : null
}

async function submit() {
  if (validating.value || props.submitting || props.submitDisabled || props.loading || props.error || !props.modelValue || !props.context) {
    return
  }
  // 未知结果重放原快照，不重新依赖币种或字典的可用性。
  if (props.draftLocked) {
    emit('retrySubmit')
    return
  }
  if (!recipientsReady.value) {
    return
  }
  const key = formKey.value
  validating.value = true
  try {
    const result = await form.value?.validate()
    if (key !== formKey.value || !props.modelValue || !props.context || props.loading || props.error || props.submitDisabled || props.submitting || !result?.valid || !currencyReady.value || !recipientsReady.value) {
      return
    }
    const draft = validation.value.draft
    if (draft) {
      emit('submit', draft)
    }
  }
  finally {
    if (key === formKey.value) {
      validating.value = false
    }
  }
}

// 图片控件排序会先 splice 再赋值，需等完整交换结束再释放移除项，不能消费重复 URL 的中间态。
watch(imageUrls, value => imageGroups.forEach(group => previews.value[group].sync(value[group])), { deep: true, flush: 'post' })
watch(() => [props.modelValue, props.context?.shipmentId], resetDraft, { flush: 'sync' })
watch(() => fields.value.vendor, () => {
  recipientBusy.value = false
}, { flush: 'sync' })
onBeforeUnmount(releasePreviews)
</script>

<template>
  <QsGenericModal
    :model-value="modelValue"
    :title="t('warehousePackagingCost.title')"
    size="lg"
    :loading="loading"
    :error="error"
    :submitting="submitting"
    :before-close="() => !draftLocked"
    @update:model-value="emit('update:modelValue', $event)"
  >
    <template #header-leading>
      <FaIcon name="i-lucide:hammer" class="size-5" aria-hidden="true" />
    </template>
    <template #error-actions>
      <FaButton type="button" variant="outline" @click="emit('reload')">
        {{ t('warehousePackagingCost.retry') }}
      </FaButton>
    </template>
    <div v-if="context" class="space-y-5">
      <section :aria-label="t('warehousePackagingCost.shipmentSection')" class="p-4 border border-border rounded-lg bg-muted/25">
        <h3 class="qs-type-component-title m-0">
          {{ t('warehousePackagingCost.shipmentSection') }}
        </h3>
        <dl class="mt-3 gap-x-6 gap-y-4 grid sm:grid-cols-3">
          <div v-for="detail in details" :key="detail.key" class="min-w-0" :class="{ 'sm:col-span-2': detail.key === 'shippingMarkText' }">
            <dt class="qs-type-meta text-muted-foreground">
              {{ t(`warehousePackagingCost.${detail.key}`) }}
            </dt>
            <dd class="qs-type-data-emphasis mt-1 whitespace-pre-wrap [overflow-wrap:anywhere]">
              {{ detail.value }}
            </dd>
          </div>
          <div class="min-w-0 sm:pl-6">
            <dt class="qs-type-meta text-muted-foreground">
              {{ t('warehousePackagingCost.owner') }}
            </dt>
            <dd class="mt-1 flex min-h-6 items-center">
              <QsPersonDisplay v-if="context.ownerName" :display-name="context.ownerName" :avatar-url="context.ownerAvatarUrl" size="sm" class="max-w-full" />
              <span v-else class="qs-type-meta text-muted-foreground">{{ t('warehousePackagingCost.notRecorded') }}</span>
            </dd>
          </div>
        </dl>
      </section>
      <FaAlert v-if="submitError" :title="t('warehousePackagingCost.submitFailed')" :description="draftLocked ? t('warehousePackagingCost.resultUnknown') : submitError" variant="destructive" />
      <FaForm ref="form" :key="formKey" :model="formModel" :disabled="submitting || draftLocked" class="gap-4" @submit="submit">
        <section :aria-label="t('warehousePackagingCost.costSection')">
          <h3 class="qs-type-component-title m-0 mb-3">
            {{ t('warehousePackagingCost.costSection') }}
          </h3>
          <div class="gap-x-4 gap-y-1 grid items-start sm:grid-cols-3">
            <FaFormItem name="packagingTypeValue" :label="t('warehousePackagingCost.packagingType')" :rules="rules.packagingTypeValue" :auto-bind="false" required>
              <QsDictionarySelect v-model="fields.packagingTypeValue" dictionary-code="warehouse.packaging_type" :disabled="submitting || draftLocked" :placeholder="t('warehousePackagingCost.selectPackagingType')" />
            </FaFormItem>
            <FaFormItem name="vendor" :label="t('warehousePackagingCost.vendor')" :rules="rules.vendor" :auto-bind="false" required>
              <template #label>
                <span :id="vendorLabelId">{{ t('warehousePackagingCost.vendor') }}</span>
                <span class="text-destructive" aria-hidden="true">*</span>
              </template>
              <FaCombobox :model-value="fields.vendor ?? undefined" :options="vendorOptions" :disabled="submitting || draftLocked" :filter="comboboxSearchFilter" :placeholder="t('warehousePackagingCost.selectVendor')" :input-attrs="{ 'aria-labelledby': vendorLabelId, 'aria-required': true }" class="w-full" @update:model-value="updateVendor" />
            </FaFormItem>
            <FaFormItem name="amount" :label="t('warehousePackagingCost.amount')" :rules="rules.amount" :auto-bind="false" required>
              <MoneyInput v-model="fields.amount" currency="CNY" :currencies="currencies" :currency-selectable="false" :disabled="submitting || draftLocked || !currencyReady" min="0.01" />
            </FaFormItem>
          </div>
          <p v-if="currencyLoading" role="status" class="qs-type-meta text-muted-foreground">
            {{ t('warehousePackagingCost.currencyLoading') }}
          </p>
          <FaAlert v-else-if="!currencyReady" :title="t('warehousePackagingCost.currencyUnavailable')" variant="destructive">
            <template #description>
              <FaButton type="button" variant="outline" size="sm" :disabled="submitting || draftLocked" @click="reloadCurrencies">
                {{ t('warehousePackagingCost.retry') }}
              </FaButton>
            </template>
          </FaAlert>
        </section>
        <section v-if="fields.vendor" :aria-label="t('warehousePackagingCost.recipientSection')" class="pt-4 border-t border-border">
          <h3 class="qs-type-component-title m-0 mb-1">
            {{ t('warehousePackagingCost.recipientSection') }}
          </h3>
          <template v-if="fields.vendor === 'CHENGXIN'">
            <p class="qs-type-meta text-muted-foreground mb-3">
              {{ t('warehousePackagingCost.fixedRecipientHint') }}
            </p>
            <p v-if="vendorProfile.loading.value" role="status" class="qs-type-meta text-muted-foreground py-3">
              {{ t('warehousePackagingCost.recipientLoading') }}
            </p>
            <FaAlert v-else-if="vendorProfile.error.value || !vendorProfile.ready.value" :title="t('warehousePackagingCost.recipientUnavailable')" :description="vendorProfile.error.value || t('warehousePackagingCost.recipientUnconfigured')" variant="destructive">
              <template #description>
                <p>{{ vendorProfile.error.value || t('warehousePackagingCost.recipientUnconfigured') }}</p>
                <FaButton type="button" variant="outline" size="sm" :disabled="submitting || draftLocked" @click="vendorProfile.reload">
                  {{ t('warehousePackagingCost.retry') }}
                </FaButton>
              </template>
            </FaAlert>
            <div v-else class="gap-3 grid sm:grid-cols-2">
              <div v-for="recipient in vendorProfile.profile.value?.accounts" :key="recipient.id" class="p-3 border border-border rounded-lg flex gap-3 min-w-0 items-center">
                <RecipientImage v-if="recipient.qrMediaAssetId" :media-asset-id="recipient.qrMediaAssetId" thumbnail :thumbnail-size="96" />
                <div class="min-w-0 space-y-1">
                  <p class="qs-type-label">
                    {{ t(`paymentRecipient.methods.${recipient.paymentMethod}`) }}
                  </p>
                  <p class="qs-type-meta text-muted-foreground break-words">
                    {{ recipient.recipientName }}
                  </p>
                </div>
              </div>
            </div>
          </template>
          <FaFormItem v-else name="paymentRecipients" :rules="rules.paymentRecipients" :auto-bind="false">
            <p class="qs-type-meta text-muted-foreground mb-3">
              {{ t('warehousePackagingCost.otherRecipientHint') }}
            </p>
            <QsPaymentRecipientEditor v-model="fields.paymentRecipients" :methods="PACKAGING_RECIPIENT_METHODS" :minimum="1" compact :disabled="submitting || draftLocked" @busy-change="recipientBusy = $event" />
          </FaFormItem>
        </section>
        <section :aria-label="t('warehousePackagingCost.imagesSection')" class="pt-4 border-t border-border">
          <h3 class="qs-type-component-title m-0">
            {{ t('warehousePackagingCost.imagesSection') }}
          </h3>
          <p class="qs-type-meta text-muted-foreground mb-3 mt-1">
            {{ t('warehousePackagingCost.imageHint') }}
          </p>
          <div class="gap-x-4 gap-y-1 grid items-start sm:grid-cols-2">
            <FaFormItem v-for="group in imageGroups" :key="group" :name="group" :label="t(`warehousePackagingCost.${group}`)" :rules="rules[group]" :auto-bind="false" required>
              <FaImageUpload
                v-model="imageUrls[group]"
                :accept="IMAGE_ONLY_ACCEPT"
                :disabled="submitting || draftLocked"
                :max="PACKAGING_IMAGE_LIMIT"
                :width="88"
                :height="88"
                :before-upload="previews[group].beforeUpload"
                :http-request="previews[group].httpRequest"
                :after-upload="previews[group].afterUpload"
              >
                <span class="text-muted-foreground border-2 border-border rounded-lg border-dashed flex flex-col gap-1 size-full items-center justify-center">
                  <FaIcon name="i-icon-park-outline:upload" class="size-6" aria-hidden="true" />
                  <span class="text-xs">{{ t('warehousePackagingCost.addImage') }}</span>
                </span>
              </FaImageUpload>
            </FaFormItem>
          </div>
        </section>
        <FaFormItem name="remark" :label="t('warehousePackagingCost.remark')" :rules="rules.remark" :auto-bind="false">
          <template #label>
            <span>{{ t('warehousePackagingCost.remark') }}</span>
            <span class="qs-type-meta text-muted-foreground ml-auto">{{ fields.remark.length }}/500</span>
          </template>
          <FaTextarea v-model="fields.remark" :disabled="submitting || draftLocked" :rows="3" :maxlength="500" :placeholder="t('warehousePackagingCost.remarkPlaceholder')" />
        </FaFormItem>
      </FaForm>
    </div>
    <template #footer>
      <div class="flex flex-col gap-3 w-full">
        <p v-if="submitDisabledHint" role="status" class="qs-type-meta text-muted-foreground">
          {{ submitDisabledHint }}
        </p>
        <div class="flex gap-2 justify-end">
          <FaButton type="button" variant="outline" :disabled="submitting || draftLocked" @click="emit('update:modelValue', false)">
            {{ t('warehousePackagingCost.cancel') }}
          </FaButton>
          <FaButton type="button" :disabled="submitDisabled || loading || Boolean(error) || !context || (!draftLocked && (!currencyReady || !recipientsReady))" :loading="submitting || validating" @click="submit">
            {{ t(draftLocked ? 'warehousePackagingCost.retrySubmission' : 'warehousePackagingCost.submit') }}
          </FaButton>
        </div>
      </div>
    </template>
  </QsGenericModal>
</template>
