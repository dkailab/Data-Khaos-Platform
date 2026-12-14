<template>
  <div class="dashboard-list-page">
    <!-- 头部 banner -->
    <div className="page-header">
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
          <el-radio-group v-model="viewMode" size="small">
            <el-radio-button value="grid"><el-icon><Grid /></el-icon></el-radio-button>
            <el-radio-button value="list"><el-icon><List /></el-icon></el-radio-button>
          </el-radio-group>
        </div>
      </div>

      <!-- 网格视图 -->
      <div v-if="viewMode === 'grid'" v-loading="loading" class="dashboard-grid">
        <div
          v-for="item in list"
          :key="item.id"
          class="dashboard-card"
          @click="openEditor(item)"
        >
          <div class="card-fav" @click.stop="toggleFavorite(item)">
            <el-icon><StarFilled v-if="isFav(item.id)" /><Star v-else /></el-icon>
          </div>
          <div class="card-thumbnail" :style="getCardStyle(item)">
            <div class="card-overlay">
              <el-button circle :icon="View" @click.stop="previewDashboard(item)" />
              <el-button circle :icon="Edit" @click.stop="openEditor(item)" />
            </div>
          </div>
          <div class="card-info">
            <div class="card-title">{{ item.name || t('dbList.untitled') }}</div>
            <div class="card-meta">
              <el-tag v-if="item.status === 2" type="success" size="small">{{ t('dbList.online') }}</el-tag>
              <el-tag v-else type="warning" size="small">{{ t('dbList.draft') }}</el-tag>
              <span class="card-time">{{ formatTime(item.updateTime || item.createTime) }}</span>
            <span>{{ item.adminName }}</span><span>{{ item.projectName }}</span></div>
          </div>
          <div class="card-actions">
            <el-dropdown trigger="click" @command="(cmd: any) => handleAction(cmd, item)">
              <el-button :icon="More" circle size="small" />
              <template #dropdown>
                <el-dropdown-menu>
                  <el-dropdown-item command="edit"><el-icon><Edit /></el-icon>{{ t('common.edit') }}</el-dropdown-item>
                  <el-dropdown-item command="duplicate"><el-icon><CopyDocument /></el-icon>{{ t('dbList.duplicate') }}</el-dropdown-item>
                  <el-dropdown-item v-if="item.status !== 2" command="publish" divided><el-icon><Top /></el-icon>{{ t('dbList.publish') }}</el-dropdown-item>
                  <el-dropdown-item v-else command="unpublish"><el-icon><Bottom /></el-icon>{{ t('dbList.unpublish') }}</el-dropdown-item>
                  <el-dropdown-item command="delete" divided type="danger"><el-icon><Delete /></el-icon>{{ t('common.delete') }}</el-dropdown-item>
                </el-dropdown-menu>
              </template>
            </el-dropdown>
          </div>
        </div>
      </div>

      <!-- 列表视图（分析板管理） -->
      <el-table v-else v-loading="loading" :data="list" border style="width: 100%">
        <el-table-column label="ID" width="90">
          <template #default="{ row }">
            <span class="mono muted">{{ shortId(row.id) }}</span>
          </template>
        </el-table-column>
        <el-table-column prop="name" :label="t('dbList.boardName')" min-width="220" />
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

    <!-- 版本历史对话框 -->
    <el-dialog v-model="versionDialog" :title="t('dbList.versionHistory')" width="640px" destroy-on-close>
      <el-table :data="versions" border size="small">
        <el-table-column prop="version" :label="t('dbList.version')" width="70" />
        <el-table-column prop="remark" :label="t('dbList.remark')" min-width="160" />
        <el-table-column prop="createBy" :label="t('dbList.publisher')" width="110" />
        <el-table-column prop="createTime" :label="t('dbList.publishTime')" width="170" />
      </el-table>
    </el-dialog>
  </div>

      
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

</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { useI18n } from 'vue-i18n'
import { ElMessage, ElMessageBox } from 'element-plus'
import type { FormInstance, FormRules } from 'element-plus'
import {
  CopyDocument, Delete, Edit, Grid, List, More, MoreFilled, Plus, Refresh, Search, Setting, Star, StarFilled, Top, Bottom, View,
  DataAnalysis, Monitor, PieChart,
} from '@element-plus/icons-vue'
import { addCollaborator, createDashboard, dashboardVersions, deleteDashboard, favoriteDashboard, listCollaborators, myFavoriteDashboards, pageDashboards, publishDashboard, removeCollaborator, rollbackDashboard, saveItem, unfavoriteDashboard, unpublishDashboard, updateDashboard } from '@/api/visual'
import { martModelDetail, pageMartMarket, queryMart } from '@/api/mart'
import type { VisualDashboard, VisualDashboardVersion } from '@/types'
import { getLocale } from '@/i18n'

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
const viewMode = ref<'grid' | 'list'>('grid')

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

const templates = [
  { code: 'bigscreen', name: '数据大屏', icon: 'Monitor', gradient: 'linear-gradient(135deg, #667eea 0%, #764ba2 100%)' },
  { code: 'report', name: '数据报表', icon: 'DataAnalysis', gradient: 'linear-gradient(135deg, #f093fb 0%, #f5576c 100%)' },
  { code: 'mobile', name: '移动看板', icon: 'PieChart', gradient: 'linear-gradient(135deg, #43e97b 0%, #38f9d7 100%)' },
  // —— demo 样例：基于指标/维度语义模型，一键生成可下钻图表 ——
  { code: 'demo_trend', name: '指标趋势样例', icon: 'TrendCharts', gradient: 'linear-gradient(135deg, #f6d365 0%, #fda085 100%)', demo: true, chartType: 'LINE', dimTypePref: 'TIME', canvas: { width: 1440, height: 900 } },
  { code: 'demo_compare', name: '维度分布样例', icon: 'Histogram', gradient: 'linear-gradient(135deg, #84fab0 0%, #8fd3f4 100%)', demo: true, chartType: 'BAR', dimTypePref: 'COMMON', canvas: { width: 1440, height: 900 } },
]

const versionDialog = ref(false)
const versions = ref<VisualDashboardVersion[]>([])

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

function createFromTemplate(tpl: any) {
  if (tpl.demo) {
    createDemoDashboard(tpl)
    return
  }
  const preset = canvasPresets.value.find((p) => {
    if (tpl.code === 'bigscreen') return p.value === '1920x1080'
    if (tpl.code === 'report') return p.value === '1440x900'
    if (tpl.code === 'mobile') return p.value === '375x667'
    return p.value === '1920x1080'
  })
  Object.assign(form, {
    id: undefined,
    name: t(tpl.name) + ' - ' + new Date().toLocaleDateString(getLocale()),
    description: '',
    canvasPreset: preset?.value || '1920x1080',
    canvasWidth: preset?.width || 1920,
    canvasHeight: preset?.height || 1080,
  })
  dialogVisible.value = true
  isEdit.value = false
}

const demoCreating = ref(false)

/** 一键生成基于指标/维度语义模型的 demo 看板 */
async function createDemoDashboard(tpl: any) {
  if (demoCreating.value) return
  demoCreating.value = true
  try {
    // 1. 取第一个已发布且含指标的模型
    const page = await pageMartMarket({ current: 1, size: 20 })
    const model = (page.records || []).find((m) => (m.metricCount || 0) > 0)
    if (!model || !model.id) {
      ElMessage.warning(t('dbList.demoNoModel'))
      return
    }
    if (!model.datasourceId) {
      ElMessage.warning(t('dbList.demoNoSource', { name: model.modelName }))
      return
    }

    // 2. 解析指标与维度
    const detail = await martModelDetail(model.id)
    const metrics = (detail.metrics || []).filter((x) => x.metricCode)
    const dimensions = (detail.dimensions || []).filter((x) => x.dimCode)
    if (!metrics.length) {
      ElMessage.warning(t('dbList.demoNoMetric', { name: model.modelName }))
      return
    }
    const metric = metrics[0]
    const dim = dimensions.find((d) => d.dimType === tpl.dimTypePref) || dimensions[0]
    const grain = dim && dim.dimType === 'TIME' ? 'M' : undefined

    // 3. 生成语义 SQL
    const q = await queryMart({
      modelId: model.id,
      metrics: [{ metricCode: metric.metricCode }],
      dimensions: dim ? [{ dimCode: dim.dimCode, grain }] : [],
      limit: 1000,
    })

    // 4. 创建仪表板并保存组件
    const canvas = tpl.canvas || { width: 1440, height: 900 }
    const dashboardId = await createDashboard({
      name: t(tpl.name) + ' - ' + new Date().toLocaleDateString(getLocale()),
      layout: JSON.stringify({ canvasWidth: canvas.width, canvasHeight: canvas.height }),
      refreshInterval: 60,
      status: 1,
    })

    const dataConfig = {
      mode: 'MODEL',
      modelId: model.id,
      modelName: model.modelName || '',
      dimensions: dim
        ? [{ fieldCode: dim.dimCode, fieldName: dim.dimName || dim.dimCode, dimType: dim.dimType, grain: grain || '', sort: '' }]
        : [],
      metrics: [{ fieldCode: metric.metricCode, fieldName: metric.metricName || metric.metricCode, metricType: metric.metricType, unit: metric.unit }],
      filters: [],
      limit: 1000,
    }
    const styleConfig = JSON.stringify({
      title: { show: true, text: '', fontSize: 15, align: 'left' },
      legend: { show: true, position: 'top' },
      colorTheme: 'default',
      labelShow: false,
      decimalDigits: 2,
    })

    await saveItem({
      dashboardId,
      title: dim
        ? `${metric.metricName || metric.metricCode} × ${dim.dimName || dim.dimCode}`
        : metric.metricName || metric.metricCode,
      chartType: tpl.chartType,
      datasourceId: model.datasourceId,
      querySql: q.sql,
      dataConfig: JSON.stringify(dataConfig),
      styleConfig,
      posX: 60,
      posY: 60,
      width: canvas.width - 120,
      height: canvas.height - 120,
      zIndex: 1,
    })

    ElMessage.success(t('dbList.demoCreated'))
    router.push({ name: 'VisualDashboardEdit', params: { id: dashboardId } })
  } catch (e: any) {
    ElMessage.error(e?.message || t('dbList.demoFailed'))
  } finally {
    demoCreating.value = false
  }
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

async function handleAction(cmd: string, row: VisualDashboard) {
  switch (cmd) {
    case 'edit': openEditor(row); break
    case 'duplicate': {
      const newDash = { ...row, name: row.name + t('dbList.copySuffix'), status: 1 }
      await createDashboard(newDash)
      ElMessage.success(t('dbList.copied'))
      load()
      break
    }
    case 'publish': await handlePublish(row); break
    case 'unpublish': await handleUnpublish(row); break
    case 'delete': await handleDelete(row); break
  }
}

async function openVersions(row: VisualDashboard) {
  versions.value = await dashboardVersions(row.id!)
  versionDialog.value = true
}

function getCardStyle(row: VisualDashboard): Record<string, string> {
  let layout: any = {}
  try { layout = row.layout ? JSON.parse(row.layout) : {} } catch { /* ignore */ }
  return {
    background: `linear-gradient(135deg, #667eea22, #764ba222), #f8fafc`,
  }
}

function formatTime(value?: string): string {
  if (!value) return '-'
  const d = new Date(value)
  const now = new Date()
  const diff = now.getTime() - d.getTime()
  if (diff < 60000) return t('time.justNow')
  if (diff < 3600000) return t('time.minutesAgo', { n: Math.floor(diff / 60000) })
  if (diff < 86400000) return t('time.hoursAgo', { n: Math.floor(diff / 3600000) })
  if (diff < 604800000) return t('time.daysAgo', { n: Math.floor(diff / 86400000) })
  return d.toLocaleDateString(getLocale())
}

onMounted(() => {
  refreshFavorites()
  load()
})
</script>

<style scoped>
.dashboard-list-page {
  min-height: 100vh;
  background: #f8fafc;
  padding: 24px;
}

/* ============ 头部 ============ */
.page-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 32px;
}

.page-title {
  font-size: 28px;
  font-weight: 700;
  color: #1a1d27;
  margin: 0 0 4px 0;
}

.page-subtitle {
  font-size: 14px;
  color: #6b7280;
  margin: 0;
}

/* ============ 快速模板 ============ */
.quick-templates {
  margin-bottom: 32px;
}

.section-title {
  font-size: 18px;
  font-weight: 600;
  color: #1a1d27;
  margin-bottom: 16px;
}

.template-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(180px, 1fr));
  gap: 16px;
}

.template-card {
  background: #fff;
  border: 2px solid #ebeef5;
  border-radius: 12px;
  padding: 20px;
  cursor: pointer;
  transition: all 0.25s;
  text-align: center;
}

.template-card:hover {
  border-color: #4f9df9;
  box-shadow: 0 8px 24px rgba(79, 157, 249, 0.15);
  transform: translateY(-4px);
}

.blank-card { border-style: dashed; }
.blank-card:hover { border-color: #34d399; box-shadow: 0 8px 24px rgba(52, 211, 153, 0.15); }

.tpl-icon {
  width: 64px;
  height: 64px;
  border-radius: 16px;
  display: flex;
  align-items: center;
  justify-content: center;
  margin: 0 auto 12px;
  color: #fff;
}

.blank-icon {
  background: linear-gradient(135deg, #ebeef5, #dcdfe6);
  color: #909399;
}

.tpl-name { display: block; font-size: 15px; font-weight: 600; color: #1a1d27; }

/* ============ 仪表板列表 ============ */
.dashboard-section {
  background: #fff;
  border-radius: 12px;
  padding: 20px;
  box-shadow: 0 2px 12px rgba(0, 0, 0, 0.04);
}

.section-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 16px;
}

.section-tools { display: flex; align-items: center; gap: 12px; }

/* 网格视图 */
.dashboard-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(280px, 1fr));
  gap: 20px;
}

.dashboard-card {
  background: #fff;
  border: 1px solid #ebeef5;
  border-radius: 12px;
  overflow: hidden;
  cursor: pointer;
  transition: all 0.25s;
  position: relative;
}

.dashboard-card:hover {
  border-color: #4f9df9;
  box-shadow: 0 8px 24px rgba(0, 0, 0, 0.08);
  transform: translateY(-2px);
}

.card-thumbnail {
  height: 160px;
  position: relative;
  overflow: hidden;
}

.card-overlay {
  position: absolute;
  inset: 0;
  background: rgba(0, 0, 0, 0.4);
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 12px;
  opacity: 0;
  transition: opacity 0.2s;
}

.dashboard-card:hover .card-overlay { opacity: 1; }

.card-info { padding: 12px 16px; }
.card-title { font-size: 15px; font-weight: 600; color: #1a1d27; margin-bottom: 8px; }
.card-meta { display: flex; align-items: center; gap: 8px; }
.card-time { font-size: 12px; color: #909399; }

.card-actions {
  position: absolute;
  top: 8px;
  right: 8px;
}

/* 列表视图 */
.list-name-cell { display: flex; align-items: center; gap: 12px; }
.list-thumb { width: 48px; height: 32px; border-radius: 4px; background: #f0f2f5; }

/* 分页 */
.pager { margin-top: 20px; justify-content: flex-end; }

/* ============ 响应式 ============ */
@media (max-width: 768px) {
  .dashboard-list-page { padding: 16px; }
  .page-header { flex-direction: column; align-items: flex-start; gap: 16px; }
  .template-grid { grid-template-columns: repeat(2, 1fr); }
  .dashboard-grid { grid-template-columns: 1fr; }
}

.user-chip { display: inline-flex; align-items: center; gap: 6px; }
.user-chip i {
  width: 24px; height: 24px; border-radius: 50%; background: var(--el-color-primary-light-8);
  color: var(--el-color-primary); font-style: normal; font-size: 12px;
  display: inline-flex; align-items: center; justify-content: center;
}
.avatar-stack { display: inline-flex; }
.avatar-stack .avatar {
  width: 24px; height: 24px; border-radius: 50%; background: var(--el-color-success-light-8);
  color: var(--el-color-success); font-size: 12px; margin-left: -6px;
  border: 1px solid #fff; display: inline-flex; align-items: center; justify-content: center;
}
.avatar-stack .avatar.more { background: var(--el-fill-color-dark); color: var(--el-text-color-secondary); }
.code-chip {
  padding: 1px 8px; border-radius: 4px; background: var(--el-fill-color-light);
  font-family: ui-monospace, Menlo, monospace; font-size: 12px;
}

/* —— 视觉打磨 —— */
.scope-tabs { --el-color-primary: #2563eb; }
.section-card { border-radius: 14px; }
.el-table { --el-table-header-bg-color: #f8fafc; --el-table-border-color: var(--el-border-color-lighter, #eef2f7); border-radius: 10px; overflow: hidden; }
.el-table__row:hover > td { background: #f8fbff !important; }
.user-chip i { background: linear-gradient(135deg, var(--el-color-primary-light-7), var(--el-color-primary-light-5)); }
.code-chip { background: #f1f5f9; color: var(--ink-2, #334155); }
.card-fav { color: var(--el-color-warning); }
</style>
