<template>
  <div class="dataset-list-page bi-ui">
    <div class="page-header">
      <div class="header-left">
        <h2 class="page-title">{{ t('数据集管理') }}</h2>
        <p class="page-subtitle">{{ t('dataset.subtitle') }}</p>
      </div>
      <div class="header-right">
        <el-button type="primary" :icon="Plus" @click="openCreate">{{ t('dataset.create') }}</el-button>
      </div>
    </div>

    <div class="filter-bar">
      <el-input v-model="query.keyword" :placeholder="t('dataset.searchHint')" clearable style="width: 240px" :prefix-icon="Search" @keyup.enter="load" />
      <el-select v-model="query.datasetType" clearable :placeholder="t('dataset.type')" style="width: 120px" @change="load">
        <el-option :label="t('dataset.typeSql')" value="SQL" />
        <el-option :label="t('dataset.typeModel')" value="MODEL" />
      </el-select>
      <el-select v-model="query.status" clearable :placeholder="t('common.status')" style="width: 120px" @change="load">
        <el-option :label="t('dataset.statusDraft')" value="DRAFT" />
        <el-option :label="t('dataset.statusPublished')" value="PUBLISHED" />
        <el-option :label="t('dataset.statusOffline')" value="OFFLINE" />
      </el-select>
      <el-button :icon="Refresh" @click="handleReset">{{ t('common.reset') }}</el-button>
    </div>

    <div v-loading="loading" class="dataset-grid">
      <div v-for="item in list" :key="item.id" class="dataset-card" @click="openEditor(item)">
        <div class="card-header">
          <div class="card-type-tag" :class="`type-${item.datasetType?.toLowerCase()}`">
            {{ item.datasetType === 'SQL' ? 'SQL' : t('dataset.model') }}
          </div>
          <el-dropdown trigger="click" @command="(cmd: any) => handleAction(cmd, item)">
            <el-button :icon="More" circle size="small" class="more-btn" />
            <template #dropdown>
              <el-dropdown-menu>
                <el-dropdown-item command="edit"><el-icon><Edit /></el-icon>{{ t('common.edit') }}</el-dropdown-item>
                <el-dropdown-item v-if="item.status !== 'PUBLISHED'" command="publish" divided><el-icon><Top /></el-icon>{{ t('dataset.publish') }}</el-dropdown-item>
                <el-dropdown-item v-else command="unpublish"><el-icon><Bottom /></el-icon>{{ t('dataset.unpublish') }}</el-dropdown-item>
                <el-dropdown-item command="delete" divided><el-icon><Delete /></el-icon>{{ t('common.delete') }}</el-dropdown-item>
              </el-dropdown-menu>
            </template>
          </el-dropdown>
        </div>
        <div class="card-body">
          <div class="card-name">{{ item.name }}</div>
          <div class="card-desc">{{ item.description || t('dataset.noDescription') }}</div>
          <div class="card-fields">
            <el-tag v-for="f in (item.fields || []).slice(0, 3)" :key="f.fieldCode" size="small" :type="f.fieldType === 'METRIC' ? 'success' : 'info'">
              {{ f.fieldName }}
            </el-tag>
            <span v-if="(item.fields || []).length > 3" class="more-fields">+{{ (item.fields || []).length - 3 }}</span>
          </div>
        </div>
        <div class="card-footer">
          <el-tag v-if="item.status === 'PUBLISHED'" type="success" size="small">{{ t('dataset.statusPublished') }}</el-tag>
          <el-tag v-else-if="item.status === 'DRAFT'" type="warning" size="small">{{ t('dataset.statusDraft') }}</el-tag>
          <el-tag v-else type="info" size="small">{{ t('dataset.statusOffline') }}</el-tag>
          <span class="card-version">v{{ item.version || 1 }}</span>
          <span class="card-time">{{ formatTime(item.updateTime || item.createTime) }}</span>
        </div>
      </div>
    </div>

    <el-empty v-if="!loading && !list.length" :description="t('dataset.empty')" :image-size="100">
      <el-button type="primary" :icon="Plus" @click="openCreate">{{ t('dataset.create') }}</el-button>
    </el-empty>

    <el-pagination class="pager" v-model:current-page="query.current" v-model:page-size="query.size" :total="total" :page-sizes="[12, 24, 48]" layout="total, sizes, prev, pager, next, jumper" @change="load" />

    <DatasetEditorDialog v-model:visible="editorVisible" :dataset="editingDataset" @saved="load" />
  </div>
</template>

<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import { ElMessage, ElMessageBox } from 'element-plus'
import { Delete, Edit, More, Plus, Refresh, Search, Top, Bottom } from '@element-plus/icons-vue'
import { deleteDataset, pageDatasets, publishDataset, unpublishDataset } from '@/api/dataset'
import type { VisualDataset } from '@/types'
import DatasetEditorDialog from './DatasetEditorDialog.vue'
import { getLocale } from '@/i18n'

const { t } = useI18n()

const loading = ref(false)
const list = ref<VisualDataset[]>([])
const total = ref(0)
const query = reactive<Record<string, any>>({ current: 1, size: 12, keyword: '', datasetType: '', status: '' })

const editorVisible = ref(false)
const editingDataset = ref<VisualDataset | undefined>()

async function load() {
  loading.value = true
  try {
    const data = await pageDatasets({ ...query })
    list.value = data.records
    total.value = Number(data.total)
  } finally {
    loading.value = false
  }
}

function handleReset() {
  Object.assign(query, { current: 1, size: 12, keyword: '', datasetType: '', status: '' })
  load()
}

function openCreate() {
  editingDataset.value = undefined
  editorVisible.value = true
}

function openEditor(item: VisualDataset) {
  editingDataset.value = item
  editorVisible.value = true
}

async function handleAction(cmd: string, item: VisualDataset) {
  switch (cmd) {
    case 'edit': openEditor(item); break
    case 'publish': await publishDataset(item.id!); ElMessage.success(t('dataset.publishSuccess')); load(); break
    case 'unpublish': await unpublishDataset(item.id!); ElMessage.success(t('dataset.offlineSuccess')); load(); break
    case 'delete':
      await ElMessageBox.confirm(t('dataset.deleteConfirm', { name: item.name }), t('common.prompt'), { type: 'warning' })
      await deleteDataset(item.id!); ElMessage.success(t('dataset.deleteSuccess')); load(); break
  }
}

function formatTime(value?: string): string {
  if (!value) return '-'
  const d = new Date(value)
  const diff = Date.now() - d.getTime()
  if (diff < 60000) return t('time.justNow')
  if (diff < 3600000) return t('time.minutesAgo', { n: Math.floor(diff / 60000) })
  if (diff < 86400000) return t('time.hoursAgo', { n: Math.floor(diff / 3600000) })
  return d.toLocaleDateString(getLocale())
}

onMounted(load)
</script>

<style scoped>
.dataset-list-page { padding: 0; background: transparent; min-height: 0; display: flex; flex-direction: column; gap: 14px; }
.page-header { display: flex; justify-content: space-between; align-items: flex-end; margin-bottom: 4px; }
.page-title { font-size: 22px; font-weight: 700; letter-spacing: -0.3px; color: var(--bi-ink); margin: 0; }
.page-subtitle { font-size: 13px; color: var(--bi-ink-3); margin: 4px 0 0 0; }
.filter-bar { display: flex; gap: 12px; margin-bottom: 20px; }
.dataset-grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(300px, 1fr)); gap: 16px; }
.dataset-card { background: var(--bi-surface); border: 1px solid var(--bi-border); border-radius: 14px; padding: 16px; cursor: pointer; transition: all 0.2s ease; box-shadow: var(--bi-shadow-1); }
.dataset-card:hover { border-color: var(--bi-border-strong); box-shadow: var(--bi-shadow-2); transform: translateY(-2px); }
.card-header { display: flex; justify-content: space-between; align-items: center; margin-bottom: 12px; }
.card-type-tag { padding: 2px 8px; border-radius: 4px; font-size: 11px; font-weight: 600; }
.type-sql { background: var(--bi-primary-soft); color: var(--bi-primary); }
.type-model { background: var(--bi-teal-soft); color: var(--bi-teal); }
.more-btn { opacity: 0; }
.dataset-card:hover .more-btn { opacity: 1; }
.card-name { font-size: 15px; font-weight: 650; color: var(--bi-ink); margin-bottom: 6px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.card-desc { font-size: 12.5px; color: var(--bi-ink-3); margin-bottom: 10px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.card-fields { display: flex; gap: 4px; flex-wrap: wrap; margin-bottom: 12px; }
.more-fields { font-size: 11px; color: #909399; align-self: center; }
.card-footer { display: flex; align-items: center; gap: 8px; padding-top: 10px; border-top: 1px solid var(--bi-border); }
.card-version, .card-time { font-size: 11px; color: var(--bi-ink-3); }
.card-time { margin-left: auto; }
.pager { margin-top: 24px; justify-content: flex-end; }
</style>
