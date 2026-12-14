<template>
  <div class="dashboard-list-page">
    <!-- 头部 banner -->
    <div class="page-header">
      <div class="header-content">
        <h1 class="page-title">{{ t('dbList.manageTitle') }}</h1>
        <p class="page-subtitle">{{ t('dbList.subtitle') }}</p>
      </div>
      <div class="header-actions">
        <el-button :icon="Refresh" circle @click="load" />
        <el-button :icon="Setting" circle />
      </div>
    </div>

    <!-- 仪表板列表 -->
    <section class="dashboard-section">
      <el-tabs v-model="query.scope" class="scope-tabs" @tab-change="load">
        <el-tab-pane :label="t('dbList.tabAll')" name="ALL" />
        <el-tab-pane :label="t('dbList.tabOwned')" name="OWNED" />
        <el-tab-pane :label="t('dbList.tabFavorite')" name="FAVORITE" />
      </el-tabs>

      <div class="section-header">
        <div class="section-title">{{ t('dbList.mine') }}</div>
        <div class="section-tools">
          <el-button type="primary" :icon="Plus" @click="openCreate">{{ t('dbList.createBoard') }}</el-button>
          <el-input
            v-model="query.keyword"
            :placeholder="t('dbList.searchBoard')"
            clearable
            style="width: 240px"
            :prefix-icon="Search"
            @keyup.enter="load"
          />
        </div>
      </div>

      <!-- 分析板列表 -->
      <el-table v-if="list.length || loading" v-loading="loading" :data="list" class="board-table" style="width: 100%">
        <el-table-column label="ID" width="90">
          <template #default="{ row }">
            <span class="mono muted">{{ shortId(row.id) }}</span>
          </template>
        </el-table-column>
        <el-table-column prop="name" :label="t('dbList.boardName')" min-width="240">
          <template #default="{ row }">
            <span class="board-name">{{ row.name || t('dbList.untitled') }}</span>
          </template>
        </el-table-column>
        <el-table-column prop="adminName" :label="t('dbList.resourceAdmin')" width="150">
          <template #default="{ row }"><span class="user-chip"><i>{{ initial(row.adminName) }}</i>{{ row.adminName }}</span></template>
        </el-table-column>
        <el-table-column prop="projectName" :label="t('dbList.projectSpace')" width="160">
          <template #default="{ row }">
            <span v-if="row.projectName && row.projectName !== '-'" class="code-chip">{{ row.projectName }}</span>
            <span v-else class="muted">未关联</span>
          </template>
        </el-table-column>
        <el-table-column prop="createByName" :label="t('dbList.creator')" width="140">
          <template #default="{ row }"><span class="user-chip"><i>{{ initial(row.createByName || row.createBy) }}</i>{{ row.createByName || row.createBy }}</span></template>
        </el-table-column>
        <el-table-column :label="t('dbList.collaborators')" width="150">
          <template #default="{ row }">
            <span v-if="(row.collaborators || []).length" class="avatar-stack">
              <span v-for="(c, i) in (row.collaborators || []).slice(0, 3)" :key="c + i" class="avatar">{{ initial(c) }}</span>
              <span v-if="(row.collaborators || []).length > 3" class="avatar more">+{{ row.collaborators.length - 3 }}</span>
            </span>
            <span v-else class="muted">—</span>
          </template>
        </el-table-column>
        <el-table-column prop="lastEditor" :label="t('dbList.lastEditor')" width="140">
          <template #default="{ row }"><span class="user-chip"><i>{{ initial(row.lastEditor) }}</i>{{ row.lastEditor }}</span></template>
        </el-table-column>
        <el-table-column :label="t('common.actions')" width="110" fixed="right">
          <template #default="{ row }">
            <el-tooltip :content="isFav(row.id) ? t('dbList.unfavorite') : t('dbList.favorite')" placement="top">
              <el-button link @click.stop="toggleFavorite(row)">
                <el-icon :size="16"><Star v-if="!isFav(row.id)" /><StarFilled v-else /></el-icon>
              </el-button>
            </el-tooltip>
            <el-dropdown trigger="click" @command="(cmd: string) => runAction(cmd, row)">
              <el-button link><el-icon><MoreFilled /></el-icon></el-button>
              <template #dropdown>
                <el-dropdown-menu>
                  <el-dropdown-item command="edit">{{ t('common.edit') }}</el-dropdown-item>
                  <el-dropdown-item command="preview">{{ t('dbList.preview') }}</el-dropdown-item>
                  <el-dropdown-item command="history">{{ t('dbList.history') }}</el-dropdown-item>
                  <el-dropdown-item command="perm" divided>{{ t('dbList.permission') }}</el-dropdown-item>
                  <el-dropdown-item v-if="row.status !== 2" command="publish">{{ t('dbList.publish') }}</el-dropdown-item>
                  <el-dropdown-item v-else command="unpublish">{{ t('dbList.unpublish') }}</el-dropdown-item>
                  <el-dropdown-item command="delete" divided>{{ t('common.delete') }}</el-dropdown-item>
                </el-dropdown-menu>
              </template>
            </el-dropdown>
          </template>
        </el-table-column>
      </el-table>

      <el-empty v-if="!loading && !list.length" :description="t('dbList.empty')" :image-size="100">
        <el-button type="primary" :icon="Plus" @click="openCreate">{{ t('dbList.create') }}</el-button>
      </el-empty>

      <el-pagination
        class="pager"
        v-model:current-page="query.current"
        v-model:page-size="query.size"
        :total="total"
        :page-sizes="[12, 24, 48]"
        layout="total, sizes, prev, pager, next, jumper"
        @change="load"
      />
    </section>

    <!-- 新建仪表板对话框 -->
    <el-dialog v-model="dialogVisible" :title="isEdit ? t('dbList.editTitle') : t('dbList.createTitle')" width="560px" destroy-on-close>
      <el-form ref="formRef" :model="form" :rules="formRules" label-width="100px">
        <el-form-item :label="t('dbList.nameLabel')" prop="name">
          <el-input v-model="form.name" :placeholder="t('dbList.namePlaceholder')" />
        </el-form-item>
        <el-form-item :label="t('dbList.description')">
          <el-input v-model="form.description" type="textarea" :rows="2" :placeholder="t('dbList.descriptionPlaceholder')" />
        </el-form-item>
        <el-form-item :label="t('dbList.canvasSize')">
          <el-select v-model="form.canvasPreset" style="width: 100%" @change="onPresetChange">
            <el-option v-for="p in canvasPresets" :key="p.value" :label="p.label" :value="p.value" />
          </el-select>
        </el-form-item>
        <el-row :gutter="12">
          <el-col :span="12">
            <el-form-item :label="t('dbList.width')">
              <el-input-number v-model="form.canvasWidth" :min="375" :max="7680" style="width: 100%" />
            </el-form-item>
          </el-col>
          <el-col :span="12">
            <el-form-item :label="t('dbList.height')">
              <el-input-number v-model="form.canvasHeight" :min="300" :max="4320" style="width: 100%" />
            </el-form-item>
          </el-col>
        </el-row>
      </el-form>
      <template #footer>
        <el-button @click="dialogVisible = false">{{ t('common.cancel') }}</el-button>
        <el-button type="primary" :loading="submitting" @click="submit">{{ isEdit ? t('common.save') : t('dbList.createSubmit') }}</el-button>
      </template>
    </el-dialog>

    <el-drawer v-model="historyDialog" :title="t('dbList.historyTitle')" size="460px" append-to-body>
        <div v-if="historyFor">
          <h4>{{ historyFor.name }}</h4>
          <el-table v-loading="historyLoading" :data="historyRows" size="small" border>
            <el-table-column label="#" width="60">
              <template #default="{ row }">v{{ row.version }}</template>
            </el-table-column>
            <el-table-column prop="remark" :label="t('dbList.note')" min-width="140" show-overflow-tooltip />
            <el-table-column prop="createBy" :label="t('dbList.publisher')" width="110" />
            <el-table-column :label="t('common.actions')" width="120">
              <template #default="{ row }">
                <el-button link type="primary" size="small" @click="rollback(historyFor, row)">{{ t('dbList.rollback') }}</el-button>
              </template>
            </el-table-column>
          </el-table>
          <el-empty v-if="!historyLoading && !historyRows.length" :description="t('dbList.noVersions')" :image-size="60" />
        </div>
      </el-drawer>
<el-dialog v-model="collabDialog" :title="t('dbList.permission')" width="560px" append-to-body>
        <div v-if="collabTarget" class="collab-box">
          <div class="collab-add">
            <el-input v-model="collabUsername" size="small" :placeholder="t('dbList.username')" style="width: 180px" />
            <el-select v-model="collabRole" size="small" style="width: 120px">
              <el-option value="EDITOR" label="EDITOR" /><el-option value="VIEWER" label="VIEWER" />
            </el-select>
            <el-button size="small" type="primary" :loading="collabSaving" @click="saveCollab">{{ t('dbList.addMember') }}</el-button>
          </div>
          <el-table :data="collabs" size="small" border style="margin-top: 12px">
            <el-table-column prop="username" :label="t('dbList.username')" />
            <el-table-column prop="role" :label="t('dbList.role')" width="100" />
            <el-table-column :label="t('common.actions')" width="90">
              <template #default="{ row }">
                <el-button link type="danger" size="small" @click="removeCollab(row)">{{ t('common.delete') }}</el-button>
              </template>
            </el-table-column>
          </el-table>
        </div>
      </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import { ElMessage, ElMessageBox } from 'element-plus'
import type { FormInstance, FormRules } from 'element-plus'
import { MoreFilled, Plus, Refresh, Search, Setting, Star, StarFilled } from '@element-plus/icons-vue'
import { addCollaborator, createDashboard, dashboardVersions, deleteDashboard, favoriteDashboard, listCollaborators, myFavoriteDashboards, pageDashboards, publishDashboard, removeCollaborator, rollbackDashboard, unfavoriteDashboard, unpublishDashboard, updateDashboard } from '@/api/visual'
import type { VisualDashboard } from '@/types'

const router = useRouter()
const { t } = useI18n()

// ============ 状态 ============
const loading = ref(false)
const historyDialog = ref(false)
const historyLoading = ref(false)
const historyRows = ref<any[]>([])
async function openHistory(row: any) {
  historyFor.value = row
  historyDialog.value = true
  historyLoading.value = true
  try {
    historyRows.value = (await dashboardVersions(row.id)) ?? []
  } finally {
    historyLoading.value = false
  }
}
async function rollback(row: any, v: any) {
  await ElMessageBox.confirm(`${t('dbList.rollbackTo')} v${v.version}？${t('dbList.rollbackHint')}`, t('dbList.rollback'), { type: 'warning' })
  await rollbackDashboard(row.id, v.id)
  ElMessage.success(t('dbList.rolledBack'))
  historyDialog.value = false
  load()
}

const collabDialog = ref(false)
const collabTarget = ref<any>(null)
const historyFor = ref<any>(null)
const collabUsername = ref('')
const collabRole = ref<'EDITOR' | 'VIEWER'>('EDITOR')
const collabSaving = ref(false)
const collabs = ref<any[]>([])
async function openCollab(row: any) {
  collabTarget.value = row
  collabUsername.value = ''
  collabs.value = (await listCollaborators(row.id)) ?? []
  collabDialog.value = true
}
async function saveCollab() {
  if (!collabUsername.value.trim() || !collabTarget.value) return
  collabSaving.value = true
  try {
    await addCollaborator(collabTarget.value.id, collabUsername.value.trim(), collabRole.value)
    collabs.value = (await listCollaborators(collabTarget.value.id)) ?? []
    collabUsername.value = ''
    load()
  } finally {
    collabSaving.value = false
  }
}
async function removeCollab(row: any) {
  await removeCollaborator(collabTarget.value.id, row.userId)
  collabs.value = collabs.value.filter((c) => c.userId !== row.userId)
  load()
}

const favoriteIds = ref<string[]>([])
function shortId(id?: string): string {
  if (!id) return '-'
  return id.length > 5 ? id.slice(-5) : id
}
function initial(name?: string): string {
  return name ? name.trim().charAt(0).toUpperCase() : '?'
}
function runAction(cmd: string, row: any) {
  if (cmd === 'edit') openEditor(row)
  else if (cmd === 'preview') previewDashboard(row)
  else if (cmd === 'perm') openCollab(row)
  else if (cmd === 'history') openHistory(row)
  else if (cmd === 'publish') handlePublish(row)
  else if (cmd === 'unpublish') handleUnpublish(row)
  else if (cmd === 'delete') handleDelete(row)
}

function isFav(id?: string): boolean {
  return !!id && favoriteIds.value.includes(id)
}
async function refreshFavorites() {
  try {
    favoriteIds.value = (await myFavoriteDashboards()) ?? []
  } catch {
    favoriteIds.value = []
  }
}
async function toggleFavorite(row: any) {
  if (isFav(row.id)) await unfavoriteDashboard(row.id)
  else await favoriteDashboard(row.id)
  await refreshFavorites()
  if (query.scope === 'FAVORITE') load()
}
const submitting = ref(false)
const list = ref<VisualDashboard[]>([])
const total = ref(0)
const query = reactive<Record<string, any>>({ current: 1, size: 12, keyword: '', scope: 'ALL' })

const dialogVisible = ref(false)
const formRef = ref<FormInstance>()
const isEdit = ref(false)
const form = reactive<any>({
  name: '',
  description: '',
  canvasPreset: '1920x1080',
  canvasWidth: 1920,
  canvasHeight: 1080,
})
const formRules = computed<FormRules>(() => ({
  name: [{ required: true, message: t('dbList.nameRequired'), trigger: 'blur' }],
}))

const canvasPresets = computed(() => [
  { label: t('dbList.presetDataWall'), value: '1920x1080', width: 1920, height: 1080 },
  { label: t('dbList.presetCommandWall'), value: '3840x2160', width: 3840, height: 2160 },
  { label: t('dbList.presetPcReport'), value: '1440x900', width: 1440, height: 900 },
  { label: t('dbList.presetPcWide'), value: '1920x1200', width: 1920, height: 1200 },
  { label: t('dbList.presetMobile'), value: '375x667', width: 375, height: 667 },
])

// ============ 方法 ============
async function load() {
  loading.value = true
  try {
    const data = await pageDashboards({ ...query })
    list.value = data.records
    total.value = Number(data.total)
  } finally {
    loading.value = false
  }
}

function onPresetChange(val: string) {
  const preset = canvasPresets.value.find((p) => p.value === val)
  if (preset) {
    form.canvasWidth = preset.width
    form.canvasHeight = preset.height
  }
}

function openCreate() {
  isEdit.value = false
  Object.assign(form, {
    id: undefined,
    name: '',
    description: '',
    canvasPreset: '1920x1080',
    canvasWidth: 1920,
    canvasHeight: 1080,
  })
  dialogVisible.value = true
}

async function submit() {
  await formRef.value?.validate()
  submitting.value = true
  try {
    const payload = {
      ...form,
      layout: JSON.stringify({ canvasWidth: form.canvasWidth, canvasHeight: form.canvasHeight }),
      refreshInterval: 60,
      status: 1,
    }
    if (isEdit.value && form.id) {
      await updateDashboard(payload)
      ElMessage.success(t('dbList.saved'))
    } else {
      const res = await createDashboard(payload)
      ElMessage.success(t('dbList.created'))
    }
    dialogVisible.value = false
    load()
  } finally {
    submitting.value = false
  }
}

async function handleDelete(row: VisualDashboard) {
  await ElMessageBox.confirm(t('dbList.deleteConfirm', { name: row.name }), t('common.prompt'), { type: 'warning' })
  await deleteDashboard(row.id!)
  ElMessage.success(t('dbList.deleted'))
  load()
}

async function handlePublish(row: VisualDashboard) {
  const { value } = await ElMessageBox.prompt(t('dbList.publishPrompt'), t('dbList.publishTitle'), {
    confirmButtonText: t('dbList.publishConfirm'),
    cancelButtonText: t('common.cancel'),
    inputType: 'textarea',
  }).catch(() => ({ value: '' }))
  submitting.value = true
  try {
    const v = await publishDashboard(row.id!, value || undefined)
    ElMessage.success(t('dbList.published', { n: v }))
    load()
  } finally {
    submitting.value = false
  }
}

async function handleUnpublish(row: VisualDashboard) {
  await ElMessageBox.confirm(t('dbList.unpublishConfirm', { name: row.name }), t('common.prompt'), { type: 'warning' })
  await unpublishDashboard(row.id!)
  ElMessage.success(t('dataset.offlineSuccess'))
  load()
}

function openEditor(row: VisualDashboard) {
  router.push({ name: 'VisualDashboardEdit', params: { id: row.id } })
}

function previewDashboard(row: VisualDashboard) {
  window.open(`${location.origin}/visual/dashboard/view/${row.id}`, '_blank')
}

onMounted(() => {
  refreshFavorites()
  load()
})
</script>

<style scoped>
.dashboard-list-page {
  min-height: 100vh;
  background: #f4f6fa;
  padding: 20px 24px 32px;
  color: #0f172a;
}

/* ============ 头部 ============ */
.page-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 16px;
}

.page-title {
  font-size: 21px;
  font-weight: 700;
  color: #0f172a;
  margin: 0 0 4px 0;
  letter-spacing: -0.2px;
}

.page-subtitle {
  font-size: 13px;
  color: #64748b;
  margin: 0;
}

.header-actions { display: flex; gap: 8px; }

/* ============ 分析板列表卡片 ============ */
.dashboard-section {
  background: #fff;
  border: 1px solid #e6ebf2;
  border-radius: 14px;
  padding: 6px 20px 20px;
  box-shadow: 0 1px 2px rgba(15, 23, 42, 0.04);
}

.scope-tabs { --el-color-primary: #2563eb; }
.scope-tabs :deep(.el-tabs__header) { margin-bottom: 4px; }
.scope-tabs :deep(.el-tabs__item) { font-size: 13.5px; color: #64748b; }
.scope-tabs :deep(.el-tabs__item.is-active) { color: #2563eb; font-weight: 600; }

.section-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin: 12px 0 14px;
}

.section-title { font-size: 15px; font-weight: 600; color: #0f172a; }

.section-tools { display: flex; align-items: center; gap: 10px; }

/* ============ 列表表格 ============ */
.board-table {
  --el-table-header-bg-color: #f8fafc;
  --el-table-border-color: #eef2f7;
  --el-table-row-hover-bg-color: #f8fbff;
  border-radius: 10px;
  overflow: hidden;
  width: 100%;
}
.board-table :deep(.el-table__inner-wrapper::before) { display: none; }
.board-table :deep(th.el-table__cell) {
  font-size: 12px;
  font-weight: 600;
  color: #64748b;
  padding: 10px 0;
  background: #f8fafc;
}
.board-table :deep(td.el-table__cell) { padding: 11px 0; }
.board-table :deep(.cell) { line-height: 22px; }

.board-name { font-weight: 600; color: #0f172a; }
.mono { font-family: ui-monospace, Menlo, monospace; font-size: 12px; }
.muted { color: #94a3b8; }

.user-chip { display: inline-flex; align-items: center; gap: 6px; font-size: 13px; color: #334155; }
.user-chip i {
  width: 24px; height: 24px; border-radius: 50%;
  background: linear-gradient(135deg, #dbeafe, #bfdbfe);
  color: #2563eb; font-style: normal; font-size: 12px; font-weight: 600;
  display: inline-flex; align-items: center; justify-content: center;
  flex-shrink: 0;
}

.avatar-stack { display: inline-flex; padding-left: 6px; }
.avatar-stack .avatar {
  width: 24px; height: 24px; border-radius: 50%;
  background: linear-gradient(135deg, #dcfce7, #bbf7d0);
  color: #16a34a; font-size: 12px; font-weight: 600;
  margin-left: -6px; border: 2px solid #fff;
  display: inline-flex; align-items: center; justify-content: center;
  box-sizing: content-box;
}
.avatar-stack .avatar.more { background: #f1f5f9; color: #64748b; }

.code-chip {
  padding: 1px 8px; border-radius: 6px; background: #f1f5f9;
  color: #475569; font-family: ui-monospace, Menlo, monospace; font-size: 12px;
}

/* 分页 */
.pager { margin-top: 16px; justify-content: flex-end; }

/* 空态 */
.dashboard-section :deep(.el-empty) { padding: 32px 0; }

/* ============ 响应式 ============ */
@media (max-width: 768px) {
  .dashboard-list-page { padding: 16px; }
  .page-header { flex-direction: column; align-items: flex-start; gap: 12px; }
  .section-header { flex-wrap: wrap; gap: 10px; }
  .section-tools { flex-wrap: wrap; }
}
</style>
