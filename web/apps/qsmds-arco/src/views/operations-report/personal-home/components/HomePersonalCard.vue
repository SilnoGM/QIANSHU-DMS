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
  <FaCard class="py-0 gap-0 overflow-hidden" content-class="flex min-h-0 flex-1 flex-col p-0">
    <div class="px-4 border-b border-border/60 flex shrink-0 gap-3.5 h-[104px] items-center relative overflow-hidden from-primary/5 to-card bg-gradient-to-b dark:from-primary/10">
      <div class="rounded-full bg-primary/10 size-40 pointer-events-none absolute blur-2xl -end-8 -top-12" aria-hidden="true" />
      <div class="border border-primary/10 rounded-full size-40 pointer-events-none absolute -end-11 -top-11" aria-hidden="true" />

      <div class="flex gap-3.5 min-w-0 w-full items-center relative z-10">
        <FaAvatar
          :src="avatarUrl"
          :fallback="fallback"
          class="text-[17px] text-primary font-semibold border border-primary/15 rounded-full shrink-0 size-[68px] ring-4 ring-card from-primary/5 to-primary/15 bg-gradient-to-br dark:text-emerald-300 dark:from-primary/15 dark:to-primary/20"
        />
        <div class="min-w-0">
          <h2 class="text-[21px] leading-tight tracking-tight font-semibold truncate">
            {{ displayName }}
          </h2>
          <p class="text-[11.5px] text-muted-foreground leading-none mt-1.5 flex gap-1.5 items-center">
            <span class="rounded-full bg-primary size-1 dark:bg-emerald-300" aria-hidden="true" />
            {{ t('home.personal.alias') }} ·
            <b class="text-primary font-semibold dark:text-emerald-300">{{ alias || t('home.personal.noAlias') }}</b>
          </p>
        </div>
      </div>
    </div>

    <dl class="px-4 pb-2.5 pt-2 flex flex-1 flex-col justify-center">
      <div class="py-2 flex gap-2 min-w-0 items-center">
        <span class="text-primary rounded-[7px] bg-primary/10 flex shrink-0 size-6 items-center justify-center dark:text-emerald-300">
          <FaIcon name="i-lucide:phone" class="size-3.5" aria-hidden="true" />
        </span>
        <dt class="text-[11px] text-muted-foreground shrink-0">
          {{ t('home.personal.phone') }}
        </dt>
        <dd class="text-xs font-medium ms-auto text-right min-w-0 truncate tabular-nums">
          {{ phone || t('home.personal.noPhone') }}
        </dd>
      </div>
      <div class="py-2 border-t border-border/60 flex gap-2 min-w-0 items-center">
        <span class="text-primary rounded-[7px] bg-primary/10 flex shrink-0 size-6 items-center justify-center dark:text-emerald-300">
          <FaIcon name="i-lucide:mail" class="size-3.5" aria-hidden="true" />
        </span>
        <dt class="text-[11px] text-muted-foreground shrink-0">
          {{ t('home.personal.email') }}
        </dt>
        <dd class="text-xs font-medium ms-auto text-right min-w-0 truncate">
          {{ email || t('home.personal.noEmail') }}
        </dd>
      </div>
    </dl>
  </FaCard>
</template>
