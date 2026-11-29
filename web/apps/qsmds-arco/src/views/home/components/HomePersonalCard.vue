<script setup lang="ts">
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'

defineOptions({ name: 'HomePersonalCard' })

const { t } = useI18n()
const accountStore = useAppAccountStore()

const displayName = computed(() => accountStore.displayName || accountStore.account || '—')
const alias = computed(() => accountStore.profile?.issuerPrefix?.trim() || '')
const phone = computed(() => accountStore.profile?.mobileE164?.trim() || '')
const email = computed(() => accountStore.profile?.email?.trim() || '')
const avatarUrl = computed(() => accountStore.avatar || '')
const fallback = computed(() => displayName.value.slice(0, 2))
</script>

<template>
  <FaCard class="py-0 gap-0 overflow-hidden" content-class="p-0">
    <div class="text-primary-foreground px-4 pb-12 pt-4 relative from-primary to-primary/70 via-primary bg-gradient-to-br">
      <div class="flex gap-3 items-start justify-between">
        <span class="text-primary-foreground/90 qs-type-tag px-2 py-0.5 rounded-full bg-white/15">
          {{ t('home.personal.alias') }}
        </span>
        <span class="text-primary-foreground/90 qs-type-tag truncate">
          {{ alias || t('home.personal.noAlias') }}
        </span>
      </div>
      <div class="rounded-full bg-white/10 size-32 pointer-events-none absolute -end-6 -top-10" aria-hidden="true" />
      <div class="rounded-full bg-white/10 size-16 pointer-events-none top-12 absolute -end-2" aria-hidden="true" />
    </div>

    <div class="px-4 pb-4 relative">
      <div class="mb-2 flex gap-3 items-end -mt-9">
        <FaAvatar
          :src="avatarUrl"
          :fallback="fallback"
          class="text-lg text-muted-foreground font-semibold rounded-full bg-card shrink-0 size-16 ring-4 ring-card"
        />
      </div>

      <div class="min-w-0">
        <h2 class="qs-type-component-title truncate">
          {{ displayName }}
        </h2>
      </div>

      <dl class="mt-3 pt-3 border-t border-border/60 flex flex-col gap-2">
        <div class="flex gap-2 items-center">
          <FaIcon name="i-lucide:phone" class="text-muted-foreground shrink-0 size-3.5" aria-hidden="true" />
          <dt class="qs-type-meta shrink-0">
            {{ t('home.personal.phone') }}
          </dt>
          <dd class="qs-type-body m-0 ms-auto text-end min-w-0 truncate tabular-nums">
            {{ phone || t('home.personal.noPhone') }}
          </dd>
        </div>
        <div class="flex gap-2 items-center">
          <FaIcon name="i-lucide:mail" class="text-muted-foreground shrink-0 size-3.5" aria-hidden="true" />
          <dt class="qs-type-meta shrink-0">
            {{ t('home.personal.email') }}
          </dt>
          <dd class="qs-type-body m-0 ms-auto text-end min-w-0 truncate">
            {{ email || t('home.personal.noEmail') }}
          </dd>
        </div>
      </dl>
    </div>
  </FaCard>
</template>
