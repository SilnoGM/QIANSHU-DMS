<script setup lang="ts">
import type { TechnicianDto } from '@/api/generated/types.gen'
import { computed, ref } from 'vue'
import HomeTechnicianDetailModal from './HomeTechnicianDetailModal.vue'
import HomeTechnicianListModal from './HomeTechnicianListModal.vue'

defineOptions({ name: 'HomeTechnicianDirectory' })

const props = defineProps<{
  kind: TechnicianDto['kind']
  title: string
  items: TechnicianDto[]
  loading: boolean
  error: string | null
  canCreate: boolean
}>()

const emit = defineEmits<{
  add: []
  edit: [item: TechnicianDto]
  delete: [item: TechnicianDto]
  refresh: []
}>()

const viewAllOpen = ref(false)
const detailOpen = ref(false)
const detailRecord = ref<TechnicianDto | null>(null)
const kindLabel = computed(() => props.kind === 'REPAIR' ? '维修师傅' : '堆高机师傅')

// 卡片标签只显示三级地区中的城市，列表长度与可读性更稳定。
function cityLabel(item: TechnicianDto): string {
  const parts = item.area.trim().split(/\s+/)
  return parts.at(-1) ?? item.area
}

// 统一拼接区域与详细地址，避免模板换行产生多余空格。
function addressText(item: TechnicianDto): string {
  return [item.area, item.address].filter(Boolean).join(' ')
}

function openDetail(item: TechnicianDto): void {
  detailRecord.value = item
  detailOpen.value = true
}
</script>

<template>
  <section class="home-card home-tech" :aria-label="props.title">
    <header class="home-card-head">
      <div class="home-card-head-left">
        <h2 class="home-card-title">
          {{ props.title }}
        </h2>
        <span class="home-count">{{ props.items.length }}</span>
      </div>
      <div class="home-tech-actions">
        <button type="button" class="home-text-btn" @click="viewAllOpen = true">
          查看全部
        </button>
        <button v-if="props.canCreate" type="button" class="home-text-btn" @click="emit('add')">
          新增
        </button>
      </div>
    </header>

    <div v-if="props.loading" class="home-tech-list" aria-busy="true">
      <div v-for="index in 3" :key="index" class="home-tech-item home-tech-skeleton">
        <div class="home-tech-head">
          <span class="home-skeleton-line w-24" />
          <span class="home-skeleton-line w-16" />
        </div>
        <span class="home-skeleton-line w-40" />
        <span class="home-skeleton-line w-32" />
        <span class="home-skeleton-line w-24" />
      </div>
    </div>

    <div v-else-if="props.error" class="home-empty">
      <FaIcon name="i-lucide:circle-alert" class="size-6" aria-hidden="true" />
      <p>{{ props.error }}</p>
      <button type="button" class="home-text-btn" @click="emit('refresh')">
        重试
      </button>
    </div>

    <div v-else-if="props.items.length === 0" class="home-empty">
      <FaIcon name="i-lucide:contact" class="size-6" aria-hidden="true" />
      <p>还没有登记师傅</p>
      <p v-if="props.canCreate">
        点击右上角「新增」添加
      </p>
    </div>

    <div v-else class="home-tech-list">
      <article
        v-for="item in props.items"
        :key="item.id"
        class="home-tech-item"
        role="button"
        tabindex="0"
        :aria-label="`查看 ${kindLabel} ${item.name} 的详情`"
        @click="openDetail(item)"
        @keydown.enter="openDetail(item)"
        @keydown.space.prevent="openDetail(item)"
      >
        <div class="home-tech-head">
          <div class="home-tech-name-row">
            <span v-if="item.isStarred" class="home-tech-star" title="星标师傅">🌟</span>
            <span class="home-tech-name">{{ item.name }}</span>
            <span class="home-tech-kind">
              <FaIcon name="i-lucide:map-pin" class="home-tech-kind-icon" aria-hidden="true" />
              {{ cityLabel(item) }}
            </span>
          </div>
          <div v-if="item.canManage" class="home-tech-item-actions">
            <button
              type="button"
              class="home-tech-action"
              @click.stop="emit('edit', item)"
            >
              <FaIcon name="i-lucide:pencil" class="size-3.5" aria-hidden="true" />
              编辑
            </button>
            <button
              type="button"
              class="home-tech-action home-tech-action-danger"
              @click.stop="emit('delete', item)"
            >
              <FaIcon name="i-lucide:trash-2" class="size-3.5" aria-hidden="true" />
              删除
            </button>
          </div>
        </div>

        <div class="home-tech-lines">
          <p class="home-tech-line">
            <FaIcon name="i-lucide:map-pin" class="home-tech-line-icon" aria-hidden="true" />
            <span class="home-tech-line-text">{{ addressText(item) }}</span>
          </p>
        </div>

        <div v-if="item.specialties.length > 0" class="home-tech-tags">
          <span v-for="tag in item.specialties" :key="tag" class="home-tech-tag">{{ tag }}</span>
        </div>
      </article>
    </div>

    <HomeTechnicianListModal
      v-if="viewAllOpen"
      v-model="viewAllOpen"
      :title="props.title"
      :items="props.items"
      @detail="openDetail"
    />
    <HomeTechnicianDetailModal
      v-model="detailOpen"
      :record="detailRecord"
      :z-index="2100"
    />
  </section>
</template>

<style scoped>
.home-card {
  display: flex;
  flex-direction: column;
  min-height: 0;
  overflow: hidden;
  background: var(--home-card);
  border: 1px solid var(--home-border);
  border-radius: 16px;
  box-shadow: var(--home-shadow);
}

.home-card-head {
  display: flex;
  flex: 0 0 auto;
  gap: 10px;
  align-items: center;
  justify-content: space-between;
  min-height: 50px;
  padding: 0 20px;
  border-bottom: 1px solid color-mix(in oklab, var(--home-border) 78%, transparent);
}

.home-card-head-left {
  display: flex;
  gap: 8px;
  align-items: center;
  min-width: 0;
}

.home-tech-actions {
  display: flex;
  flex: 0 0 auto;
  gap: 10px;
  align-items: center;
}

.home-card-title {
  margin: 0;
  font-size: 15px;
  font-weight: 650;
  letter-spacing: 0.1px;
  white-space: nowrap;
}

.home-count {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  min-width: 20px;
  height: 20px;
  padding: 0 6px;
  font-size: 12px;
  font-weight: 700;
  color: var(--home-primary);
  background: var(--home-primary-soft);
  border-radius: 999px;
}

.home-tech-list {
  display: flex;
  flex: 1 1 auto;
  flex-direction: column;
  gap: 7px;
  min-height: 0;
  padding: 8px;
  overflow-y: auto;
  overscroll-behavior: contain;
  scrollbar-color: var(--home-border) transparent;
  scrollbar-width: thin;
}

.home-tech-item {
  padding: 11px 12px;
  cursor: pointer;
  background: var(--home-card);
  border: 1px solid color-mix(in oklab, var(--home-border) 82%, transparent);
  border-radius: 12px;
  transition: border-color 0.15s, box-shadow 0.15s;
}

.home-tech-item:hover {
  border-color: color-mix(in oklab, var(--home-primary) 24%, var(--home-border));
  box-shadow: 0 1px 2px color-mix(in oklab, var(--home-text) 5%, transparent);
}

.home-tech-item:focus-visible {
  outline: 2px solid color-mix(in oklab, var(--home-primary) 55%, transparent);
  outline-offset: 1px;
}

.home-tech-head {
  display: flex;
  gap: 8px;
  align-items: flex-start;
  justify-content: space-between;
}

.home-tech-name-row {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  align-items: center;
  min-width: 0;
  padding-top: 1px;
}

.home-tech-name {
  overflow: hidden;
  text-overflow: ellipsis;
  font-size: 14px;
  font-weight: 700;
  line-height: 1.3;
  white-space: nowrap;
}

.home-tech-star {
  flex: 0 0 auto;
  font-size: 13px;
  line-height: 1;
}

.home-tech-kind {
  display: inline-flex;
  flex: 0 0 auto;
  gap: 3px;
  align-items: center;
  height: 21px;
  padding: 0 7px;
  font-size: 11.5px;
  font-weight: 600;
  line-height: 1;
  color: var(--home-primary);
  white-space: nowrap;
  background: var(--home-primary-soft);
  border-radius: 6px;
}

.home-tech-kind-icon {
  width: 12px;
  height: 12px;
}

.home-tech-item-actions {
  display: flex;
  flex: 0 0 auto;
  gap: 2px;
  align-items: center;
  margin: -3px -4px 0 0;
}

.home-tech-action {
  display: inline-flex;
  gap: 4px;
  align-items: center;
  height: 26px;
  padding: 0 6px;
  font-size: 12px;
  color: var(--home-muted);
  white-space: nowrap;
  background: transparent;
  border: 0;
  border-radius: 6px;
  transition: color 0.15s, background-color 0.15s;
}

.home-tech-action:hover {
  color: var(--home-primary);
  background: var(--home-primary-soft);
}

.home-tech-action-danger:hover {
  color: oklch(var(--destructive));
  background: color-mix(in oklab, oklch(var(--destructive)) 9%, transparent);
}

.home-tech-lines {
  display: flex;
  flex-direction: column;
  gap: 4px;
  margin-top: 7px;
}

.home-tech-line {
  display: flex;
  flex-wrap: wrap;
  gap: 4px;
  align-items: center;
  margin: 0;
  font-size: 12.5px;
  line-height: 1.45;
  color: var(--home-muted);
}

.home-tech-line-icon {
  flex: 0 0 auto;
  width: 14px;
  height: 14px;
  color: color-mix(in oklab, var(--home-muted) 85%, var(--home-text));
}

.home-tech-line-text {
  min-width: 0;
  overflow-wrap: anywhere;
}

.home-tech-tags {
  display: flex;
  flex-wrap: wrap;
  gap: 5px;
  margin-top: 8px;
}

.home-tech-tag {
  display: inline-flex;
  align-items: center;
  height: 22px;
  padding: 0 8px;
  font-size: 12px;
  color: var(--home-primary);
  white-space: nowrap;
  background: var(--home-primary-soft);
  border-radius: 999px;
}

.home-tech-skeleton { pointer-events: none; }

.home-skeleton-line {
  display: block;
  height: 8px;
  margin-top: 5px;
  background: color-mix(in oklab, var(--home-muted) 16%, transparent);
  border-radius: 4px;
}
.home-skeleton-line.w-24 { width: 96px; }
.home-skeleton-line.w-32 { width: 128px; }
.home-skeleton-line.w-40 { width: 160px; }

.home-empty {
  display: flex;
  flex: 1 1 auto;
  flex-direction: column;
  gap: 7px;
  align-items: center;
  justify-content: center;
  min-height: 120px;
  padding: 18px;
  color: var(--home-muted);
  text-align: center;
}

.home-empty p {
  margin: 0;
  font-size: 12.5px;
  line-height: 1.6;
}

.home-text-btn {
  display: inline-flex;
  align-items: center;
  min-height: 24px;
  padding: 0 2px;
  font-size: 12.5px;
  font-weight: 600;
  color: var(--home-primary);
  background: transparent;
  border: 0;
}
.home-text-btn:hover { text-decoration: underline; }
</style>
