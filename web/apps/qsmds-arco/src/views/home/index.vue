<script setup lang="ts">
import type {
  AnnouncementBannerDto,
  ExternalLinkDto,
  TechnicianDto,
} from '@/api/generated/types.gen'
import { computed, onBeforeUnmount, onMounted, reactive, ref } from 'vue'
import { getApiClientFailureMessage } from '@/api/errors'
import announcementsApi from '@/api/modules/announcements'
import externalLinksApi from '@/api/modules/external-links'
import techniciansApi from '@/api/modules/technicians'
import { useAppAuth } from '@/composables/app/auth'
import HomeBannerCarousel from '@/views/operations-report/personal-home/components/HomeBannerCarousel.vue'
import HomeCommunityFeed from './components/HomeCommunityFeed.vue'
import HomeExternalLinkManagerModal from './components/HomeExternalLinkManagerModal.vue'
import HomeExternalLinks from './components/HomeExternalLinks.vue'
import HomeTechnicianDeleteModal from './components/HomeTechnicianDeleteModal.vue'
import HomeTechnicianDirectory from './components/HomeTechnicianDirectory.vue'
import HomeTechnicianFormModal from './components/HomeTechnicianFormModal.vue'

defineOptions({ name: 'HomeDashboard' })

type TechnicianKind = TechnicianDto['kind']

interface TechnicianSection {
  items: TechnicianDto[]
  loading: boolean
  error: string | null
}

const { auth } = useAppAuth()
const canManageLinks = computed(() => auth('external-links:manage'))
const canCreateTechnician = computed(() => auth('technicians:manage-own'))

const announcements = ref<AnnouncementBannerDto[]>([])
const announcementLoading = ref(false)
const announcementError = ref<string | null>(null)
let announcementController: AbortController | null = null

const links = ref<ExternalLinkDto[]>([])
const linkLoading = ref(false)
const linkError = ref<string | null>(null)
let linkController: AbortController | null = null

const technicianSections = reactive<Record<TechnicianKind, TechnicianSection>>({
  REPAIR: { items: [], loading: false, error: null },
  FORKLIFT: { items: [], loading: false, error: null },
})
const technicianControllers: Record<TechnicianKind, AbortController | null> = {
  REPAIR: null,
  FORKLIFT: null,
}

const linkManagerOpen = ref(false)
const technicianFormOpen = ref(false)
const technicianFormKind = ref<TechnicianKind>('REPAIR')
const technicianFormRecord = ref<TechnicianDto | null>(null)
const technicianDeleteOpen = ref(false)
const technicianDeleteTarget = ref<TechnicianDto | null>(null)

async function loadAnnouncements(): Promise<void> {
  announcementController?.abort()
  const current = new AbortController()
  announcementController = current
  announcementLoading.value = true
  announcementError.value = null
  try {
    const response = await announcementsApi.active(current.signal)
    announcements.value = response.data.items
  }
  catch (failure) {
    if (!current.signal.aborted) {
      announcementError.value = getApiClientFailureMessage(failure, '公告加载失败')
    }
  }
  finally {
    if (announcementController === current) {
      announcementController = null
      announcementLoading.value = false
    }
  }
}

async function loadLinks(): Promise<void> {
  linkController?.abort()
  const current = new AbortController()
  linkController = current
  linkLoading.value = true
  linkError.value = null
  try {
    const response = await externalLinksApi.active(current.signal)
    links.value = response.data.items
  }
  catch (failure) {
    if (!current.signal.aborted) {
      linkError.value = getApiClientFailureMessage(failure, '常用外链加载失败')
    }
  }
  finally {
    if (linkController === current) {
      linkController = null
      linkLoading.value = false
    }
  }
}

async function loadTechnicians(kind: TechnicianKind): Promise<void> {
  technicianControllers[kind]?.abort()
  const current = new AbortController()
  technicianControllers[kind] = current
  const section = technicianSections[kind]
  section.loading = true
  section.error = null
  try {
    const response = await techniciansApi.list(kind, current.signal)
    section.items = response.data.items
  }
  catch (failure) {
    if (!current.signal.aborted) {
      section.error = getApiClientFailureMessage(failure, '师傅名录加载失败')
    }
  }
  finally {
    if (technicianControllers[kind] === current) {
      technicianControllers[kind] = null
      section.loading = false
    }
  }
}

function openTechnicianForm(kind: TechnicianKind, record: TechnicianDto | null = null): void {
  technicianFormKind.value = kind
  technicianFormRecord.value = record
  technicianFormOpen.value = true
}

function onTechnicianSaved(): void {
  technicianFormOpen.value = false
  void loadTechnicians(technicianFormKind.value)
}

function requestTechnicianDelete(item: TechnicianDto): void {
  technicianDeleteTarget.value = item
  technicianDeleteOpen.value = true
}

function onTechnicianDeleted(kind: TechnicianKind): void {
  technicianDeleteOpen.value = false
  technicianDeleteTarget.value = null
  void loadTechnicians(kind)
}

function onLinksChanged(): void {
  void loadLinks()
}

onMounted(() => {
  void Promise.all([
    loadAnnouncements(),
    loadLinks(),
    loadTechnicians('REPAIR'),
    loadTechnicians('FORKLIFT'),
  ])
})

onBeforeUnmount(() => {
  announcementController?.abort()
  linkController?.abort()
  technicianControllers.REPAIR?.abort()
  technicianControllers.FORKLIFT?.abort()
})
</script>

<template>
  <div class="home-page">
    <div class="home-layout">
      <div class="home-left">
        <HomeBannerCarousel
          class="home-announcement"
          :items="announcements"
          :loading="announcementLoading"
          :error="announcementError"
          @refresh="loadAnnouncements"
        />
        <HomeExternalLinks
          :items="links"
          :loading="linkLoading"
          :error="linkError"
          :can-manage="canManageLinks"
          @manage="linkManagerOpen = true"
          @refresh="loadLinks"
        />
        <div class="home-tech-row">
          <HomeTechnicianDirectory
            kind="REPAIR"
            title="台湾维修师傅"
            :items="technicianSections.REPAIR.items"
            :loading="technicianSections.REPAIR.loading"
            :error="technicianSections.REPAIR.error"
            :can-create="canCreateTechnician"
            @add="openTechnicianForm('REPAIR')"
            @edit="item => openTechnicianForm('REPAIR', item)"
            @delete="requestTechnicianDelete"
            @refresh="loadTechnicians('REPAIR')"
          />
          <HomeTechnicianDirectory
            kind="FORKLIFT"
            title="台湾堆高机师傅"
            :items="technicianSections.FORKLIFT.items"
            :loading="technicianSections.FORKLIFT.loading"
            :error="technicianSections.FORKLIFT.error"
            :can-create="canCreateTechnician"
            @add="openTechnicianForm('FORKLIFT')"
            @edit="item => openTechnicianForm('FORKLIFT', item)"
            @delete="requestTechnicianDelete"
            @refresh="loadTechnicians('FORKLIFT')"
          />
        </div>
      </div>
      <HomeCommunityFeed class="home-community" />
    </div>

    <HomeExternalLinkManagerModal v-model="linkManagerOpen" @changed="onLinksChanged" />
    <HomeTechnicianFormModal
      v-model="technicianFormOpen"
      :kind="technicianFormKind"
      :record="technicianFormRecord"
      @saved="onTechnicianSaved"
    />
    <HomeTechnicianDeleteModal
      v-model="technicianDeleteOpen"
      :item="technicianDeleteTarget"
      @deleted="onTechnicianDeleted"
    />
  </div>
</template>

<style scoped>
.home-page {
  --home-page-height: calc(100dvh - var(--g-slots-layout-top-height, 0px) - var(--g-header-actual-height, 0px) - var(--g-topbar-actual-height, 0px) - var(--g-main-container-padding-top, 0px) - var(--g-slots-layout-bottom-height, 0px) - var(--g-main-container-padding-bottom, 0px));
  --home-card: oklch(var(--card));
  --home-bg: oklch(var(--background));
  --home-text: oklch(var(--foreground));
  --home-muted: oklch(var(--muted-foreground));
  --home-border: oklch(var(--border));
  --home-primary: oklch(var(--primary));
  --home-primary-soft: color-mix(in oklab, var(--home-primary) 12%, var(--home-card));
  --home-amber: #b45309;
  --home-amber-soft: #fff3e2;
  --home-blue: #0369a1;
  --home-blue-soft: #e8f4fb;
  --home-violet: #6d28d9;
  --home-violet-soft: #f1ecfd;
  --home-rose: #be123c;
  --home-rose-soft: #fdecef;
  --home-teal: #0f766e;
  --home-teal-soft: #e6f6f3;
  --home-gap: 12px;
  --home-shadow: 0 1px 2px rgb(22 38 28 / 4%), 0 10px 30px rgb(22 38 28 / 5%);

  height: var(--home-page-height);
  padding: 16px;
  overflow: hidden;
  background: radial-gradient(1100px 520px at 8% -12%, color-mix(in oklab, var(--home-primary) 6%, transparent), transparent 62%);
}

:global(.dark) .home-page {
  --home-amber: #fbbf24;
  --home-amber-soft: color-mix(in oklab, #fbbf24 16%, var(--home-card));
  --home-blue: #7dd3fc;
  --home-blue-soft: color-mix(in oklab, #38bdf8 16%, var(--home-card));
  --home-violet: #c4b5fd;
  --home-violet-soft: color-mix(in oklab, #a78bfa 16%, var(--home-card));
  --home-rose: #fda4af;
  --home-rose-soft: color-mix(in oklab, #fb7185 16%, var(--home-card));
  --home-teal: #5eead4;
  --home-teal-soft: color-mix(in oklab, #2dd4bf 16%, var(--home-card));
  --home-shadow: 0 1px 2px rgb(0 0 0 / 18%), 0 10px 30px rgb(0 0 0 / 22%);
}

.home-layout {
  display: grid;
  grid-template-columns: minmax(0, 3fr) minmax(0, 2fr);
  gap: var(--home-gap);
  height: 100%;
  min-height: 0;
}

.home-left {
  display: grid;
  grid-template-rows: 210px auto minmax(220px, 1fr);
  gap: var(--home-gap);
  min-height: 0;
}
.home-announcement { min-height: 0; }

.home-tech-row {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: var(--home-gap);
  min-height: 0;
}
.home-community { min-height: 0; }

@media (width <= 1180px) {
  .home-left { grid-template-rows: 200px auto minmax(220px, 1fr); }
}

/* 视口过矮时外链改为内部滚动，避免整页内容溢出或师傅卡片被压没。 */
@media (width >= 1024px) and (height <= 820px) {
  .home-left { grid-template-rows: 210px minmax(200px, 1fr) minmax(220px, 1fr); }
}

@media (width <= 1023px) {
  .home-page {
    --home-gap: 10px;

    height: auto;
    min-height: var(--home-page-height);
    padding: 12px;
    overflow: visible;
  }

  .home-layout {
    display: flex;
    flex-direction: column;
    height: auto;
  }

  .home-left {
    display: flex;
    flex-direction: column;
  }
  .home-announcement { min-height: 210px; }
  .home-tech-row { grid-template-columns: 1fr; }
  .home-community { height: 560px; }
}

@media (width <= 640px) {
  .home-page { padding: 12px; }
}
</style>
