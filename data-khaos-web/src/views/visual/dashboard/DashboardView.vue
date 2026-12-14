<template>
  <div class="bi-dashboard-view" :class="`theme-${theme}`">
    <!-- 顶部栏 -->
    <header v-if="!fullscreen" class="view-header">
      <div class="header-left">
        <div class="header-back" @click="goBack"><el-icon><ArrowLeft /></el-icon></div>
        <div class="header-logo"><el-icon :size="20"><DataAnalysis /></el-icon></div>
        <span class="header-title">{{ dashboard.name ? t(dashboard.name) : t('dbView.dashboard') }}</span>
        <el-tag v-if="dashboard.status === 2" type="success" size="small" effect="plain">v{{ dashboard.version }}</el-tag>
      </div>
      <div class="header-tabs">
        <div
          v-for="board in boards"
          :key="board.id"
          class="tab-item"
          :class="{ active: activeBoardId === board.id }"
          @click="activeBoardId = board.id"
        >
          <el-icon><component :is="board.icon || 'DataAnalysis'" /></el-icon>
          {{ t(board.name) }}
        </div>
      </div>
      <div class="header-right">
        <el-date-picker
          v-if="dashboardId === ORDER_DASHBOARD_ID"
          v-model="bizDate"
          type="date"
          value-format="YYYY-MM-DD"
          :aria-label="t('dbView.bizDate')"
          :clearable="false"
          style="width: 148px"
        />
        <el-button :icon="Refresh" circle size="small" @click="refreshAll" />
        <el-button :icon="theme === 'dark' ? Sunny : Moon" circle size="small" @click="toggleTheme" />
        <el-button :icon="FullScreen" circle size="small" @click="fullscreen = true" />
        <template v-if="dashboard.status === 2">
          <el-tag type="success" size="small" effect="plain">{{ t('dbView.published') }}</el-tag>
          <el-button type="primary" :icon="Share" size="small" @click="shareLink">{{ t('dbView.share') }}</el-button>
        </template>
        <el-tooltip v-else :content="t('dbView.publishToShare')" placement="bottom">
          <el-button type="primary" plain :icon="Edit" size="small" @click="goEdit">{{ t('dbView.edit') }}</el-button>
        </el-tooltip>
        <el-input v-if="exploring" v-model="exploreKeyword" size="small" style="width: 200px"
          :placeholder="t('dbView.explorePlaceholder')" clearable />
        <el-button :type="exploring ? 'warning' : 'default'" plain size="small"
          @click="exploring = !exploring">{{ exploring ? t('dbView.exitExplore') : t('dbView.explore') }}</el-button>
      </div>
    </header>

    <!-- 画布区域 -->
    <el-alert v-if="exploring" type="info" :closable="false" show-icon class="explore-banner">
      {{ t('dbView.exploreTip') }}
      <el-link type="primary" @click="resetExplore">{{ t('dbView.resetExplore') }}</el-link>
    </el-alert>

<div ref="canvasWrapperEl" class="view-canvas-wrapper">
      <div ref="canvasEl" class="view-canvas" :style="canvasStyle">
        <div v-if="showGrid" class="grid-bg" :style="gridStyle" />
        <div
          v-for="item in (exploring && exploreKeyword.trim()
            ? visibleBoardItems.filter((it: any) => String(it.title || '').toLowerCase().includes(exploreKeyword.trim().toLowerCase()))
            : visibleBoardItems)"
          :key="item.id"
          class="canvas-item"
          :style="getItemStyle(item)"
        >
          <div class="item-header" :class="{ 'has-title': item.title }">
            <span class="item-title-text">{{ displayTitle(item) }}</span>
          </div>
          <div class="item-body">
            <ChartRenderer
              v-if="item.id && results[item.id]"
              :item="item"
              :result="results[item.id]"
              :loading="loadingItems[item.id]"
              :theme="theme"
              @drill="onDrill(item, $event)"
            >
              <template #table-cell="{ row, column }">
                <RouterLink v-if="publicationLink(item, row, column)" :to="publicationLink(item, row, column)!" class="dk-link">
                  {{ row[column] }}
                </RouterLink>
                <template v-else>{{ row[column] }}</template>
              </template>
            </ChartRenderer>
            <div v-else class="item-placeholder">
              <el-icon :size="28"><DataAnalysis /></el-icon>
              <span>{{ item.id && itemErrors[item.id] ? itemErrors[item.id] : t('dbView.loading') }}</span>
              <el-link v-if="item.id && itemErrors[item.id] && isMissingError(itemErrors[item.id])"
                type="primary" @click="goEdit">{{ t('dbView.fixInEditor') }}</el-link>
            </div>
          </div>
        </div>
      </div>
    </div>

    <!-- 下钻弹窗 -->
    <el-dialog v-model="drillDialog" :title="drillTitle" width="800px" top="8vh" destroy-on-close>
      <div v-loading="drillLoading" style="min-height: 200px">
        <el-table v-if="drillResult?.rows?.length" :data="drillResult.rows" border size="small" max-height="400">
          <el-table-column v-for="c in drillColumns" :key="c" :prop="c" :label="c" min-width="120" />
        </el-table>
        <el-empty v-else-if="!drillLoading" :description="t('dbView.noDetail')" :image-size="60" />
      </div>
      <template #footer>
        <el-button :icon="Download" :disabled="drillLoading || !drillResult" :loading="drillExporting" @click="exportDrill">{{ t('dbView.export') }}</el-button>
        <el-button type="primary" @click="drillDialog = false">{{ t('dbView.close') }}</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, onMounted, reactive, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import { RouterLink, useRoute, useRouter, type RouteLocationRaw } from 'vue-router'
import { ElMessage } from 'element-plus'
import { ArrowLeft, DataAnalysis, Download, Edit, FullScreen, Moon, Refresh, Share, Sunny } from '@element-plus/icons-vue'
import ChartRenderer from '@/components/chart/ChartRenderer.vue'
import { queryDatasetChart } from '@/api/dataset'
import {
  drillItem, executeItem, exportOrderDrill, getDashboard, isOrderDashboardItem, itemDrillRequest,
  listBoards, listDashboardItems, ORDER_DASHBOARD_DATE, ORDER_DASHBOARD_ID, type ItemDrillRequest,
} from '@/api/visual'
import type { ChartType, DashboardBoard, QueryResult, VisualDashboard, VisualDashboardItem } from '@/types'

const route = useRoute()
const router = useRouter()
const { t } = useI18n()
const dashboardId = ref(route.params.id as string)
const bizDate = computed({
  get() {
    const day = route.query.bizDate
    return typeof day === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(day) ? day : ORDER_DASHBOARD_DATE
  },
  set(day: string) {
    if (day !== bizDate.value) {
      void router.replace({ query: { ...route.query, bizDate: day }, hash: route.hash })
    }
  },
})

const dashboard = ref<VisualDashboard>({})
const boards = ref<DashboardBoard[]>([])
const activeBoardId = ref('')
const items = ref<VisualDashboardItem[]>([])
const loading = ref(false)
const exploring = ref(false)
const exploreKeyword = ref('')
function resetExplore() {
  exploring.value = false
  exploreKeyword.value = ''
}
const fullscreen = ref(false)
const theme = ref<'light' | 'dark'>('light')
const showGrid = ref(false)

const canvasWidth = ref(1920)
const canvasHeight = ref(1080)
const canvasBg = ref('#f5f7fa')

const loadingItems = reactive<Record<string, boolean>>({})
const results = reactive<Record<string, QueryResult>>({})
const itemErrors = reactive<Record<string, string>>({})
const itemRequests: Record<string, symbol> = {}
const refreshTimers: Record<string, ReturnType<typeof setInterval>> = {}

const drillDialog = ref(false)
const drillLoading = ref(false)
const drillExporting = ref(false)
const drillMeta = ref<{ title: string; column: string; value: string } | null>(null)
// 下钻标题跟随语言切换，同时用作 CSV 文件名。
const drillTitle = computed(() => (drillMeta.value ? t('dbView.drillTitle', drillMeta.value) : ''))
const drillResult = ref<QueryResult>()
let activeDrill: { id: string; request: ItemDrillRequest } | undefined
const drillColumns = computed(() => (drillResult.value?.columns || []).map((c) => c.columnName ?? ''))

const canvasEl = ref<HTMLDivElement>()
const canvasWrapperEl = ref<HTMLDivElement>()

const canvasStyle = computed(() => ({
  width: `${canvasWidth.value}px`,
  height: `${canvasHeight.value}px`,
  backgroundColor: canvasBg.value,
  position: 'relative' as const,
}))

const gridStyle = computed(() => ({
  backgroundSize: '10px 10px',
  backgroundImage: `linear-gradient(to right, rgba(0,0,0,0.04) 1px, transparent 1px), linear-gradient(to bottom, rgba(0,0,0,0.04) 1px, transparent 1px)`,
}))

const boardItems = computed(() => {
  // 未使用分析板的看板直接平铺全部组件
  if (boards.value.length === 0) return items.value
  return items.value.filter((i) => i.boardId === activeBoardId.value)
})
const visibleBoardItems = computed(() => boardItems.value.filter((i) => i.visible !== 0))

function getItemStyle(item: VisualDashboardItem) {
  return {
    left: `${item.posX || 0}px`,
    top: `${item.posY || 0}px`,
    width: `${item.width || 400}px`,
    height: `${item.height || 300}px`,
    backgroundColor: item.bgColor || 'var(--card-bg, #ffffff)',
    borderRadius: `${item.borderRadius ?? 6}px`,
    border: `${item.borderWidth ?? 1}px solid var(--card-border, #e4e7ed)`,
    zIndex: item.zIndex || 1,
    position: 'absolute' as const,
    overflow: 'hidden',
    display: 'flex',
    flexDirection: 'column' as const,
  }
}

const publicationLinks = computed(() => {
  const links = new Map<string, { publicationAssetId?: string; runEvidenceColumn?: string }>()
  for (const item of items.value) {
    if (!item.id || !item.config) continue
    try {
      const config = JSON.parse(item.config)
      if (typeof config?.publicationAssetId === 'string') links.set(item.id, config)
    } catch {
      // Older items may contain non-JSON configuration.
    }
  }
  return links
})

function publicationLink(item: VisualDashboardItem, row: Record<string, unknown>, column: string): RouteLocationRaw | undefined {
  const config = publicationLinks.value.get(item.id || '')
  if (!config?.publicationAssetId) return
  const date = row.stat_date || row.biz_date
  const id = config.runEvidenceColumn === column ? row[column] : undefined
  const evidenceField = ['stat_date', 'publication_id', 'quality_snapshot_id'].includes(column)
  if ((!id && !evidenceField) || typeof date !== 'string') return
  return {
    name: 'AssetDetail',
    params: { tableId: config.publicationAssetId },
    query: { tab: 'publication', bizDate: date, runId: typeof id === 'string' ? id : undefined },
  }
}

const ORDER_TITLE_SUFFIX = '（最近业务日）'

function displayTitle(item: VisualDashboardItem) {
  if (item.id === 'it_pr2_03') return t('dbView.trendTitle')
  // 订单看板的标题在数据里带「（最近业务日）」后缀，先去掉后缀再翻译，
  // 否则语言包里查不到整串，英文界面会回落成中文。
  const raw = item.title || ''
  const title = isOrderDashboardItem(item) ? raw.replace(ORDER_TITLE_SUFFIX, '') : raw
  return title ? t(title) : getDefaultTitle(item.chartType)
}

function getDefaultTitle(type?: string) {
  const map: Record<string, string> = {
    BAR: t('dbView.chartBar'), LINE: t('dbView.chartLine'), PIE: t('dbView.chartPie'),
    AREA: t('dbView.chartArea'), SCATTER: t('dbView.chartScatter'), HEATMAP: t('dbView.chartHeatmap'),
    GAUGE: t('dbView.chartGauge'), TREEMAP: t('dbView.chartTreemap'), BOXPLOT: t('dbView.chartBoxplot'),
    MAP: t('dbView.chartMap'), TABLE: t('dbView.chartTable'), NUMBER: t('dbView.chartNumber'),
    FUNNEL: t('dbView.chartFunnel'), RADAR: t('dbView.chartRadar'),
  }
  return map[type || 'TABLE'] || t('dbView.component')
}

async function loadAll() {
  loading.value = true
  try {
    dashboard.value = await getDashboard(dashboardId.value)
    boards.value = (await listBoards(dashboardId.value) || []).flatMap(board =>
      board.id ? [{ ...board, id: board.id, name: board.boardName || t('dbView.board') }] : [],
    )
    if (boards.value.length) {
      activeBoardId.value = boards.value[0].id
      // 解析画布配置
      const firstBoard = boards.value[0]
      canvasWidth.value = firstBoard.canvasWidth || 1920
      canvasHeight.value = firstBoard.canvasHeight || 1080
      canvasBg.value = firstBoard.canvasBg || '#f5f7fa'
    }
    items.value = (await listDashboardItems(dashboardId.value)) || []
    fitCanvas()
    clearAllTimers()
    for (const item of items.value) {
      await refreshItem(item)
      startItemAutoRefresh(item)
    }
  } finally {
    loading.value = false
  }
}

async function refreshItem(item: VisualDashboardItem) {
  const id = item.id
  const orderItem = isOrderDashboardItem(item)
  const dc = parseDataConfig(item)
  // 数据集聚合组件（图表工作台保存）无 SQL/数据源，走 dataset/query
  if (!id || (dc?.mode !== 'DATASET' && !orderItem && (!item.datasourceId || !item.querySql))) return
  // 历史数据可能缺失 datasetId，直接提示而不是发 datasetId=undefined 的请求
  if (dc?.mode === 'DATASET' && !dc.datasetId) {
    delete results[id]
    itemErrors[id] = t('dbView.missingDataset')
    return
  }
  const request = Symbol(id)
  itemRequests[id] = request
  loadingItems[id] = true
  delete itemErrors[id]
  try {
    let result
    if (dc?.mode === 'DATASET') {
      // 图表工作台保存的组件：按 dataConfig 走数据集聚合查询
      const res = await queryDatasetChart({
        datasetId: String(dc.datasetId),
        dimensions: dc.dimensions ?? [],
        metrics: dc.metrics ?? [],
        filters: dc.filters ?? [],
        sorts: dc.sorts ?? [],
        limit: Number(dc.limit ?? 50),
      })
      result = {
        columns: res.result.columns,
        rows: res.result.rows,
        rowCount: res.result.rows.length,
      }
    } else {
      result = await executeItem(id, undefined, orderItem ? bizDate.value : undefined)
    }
    if (itemRequests[id] === request) results[id] = result
  } catch (error) {
    if (itemRequests[id] === request) {
      delete results[id]
      itemErrors[id] = error instanceof Error ? error.message : t('dbView.readFailed')
    }
  } finally {
    if (itemRequests[id] === request) loadingItems[id] = false
  }
}

function isMissingError(message: string): boolean {
  return /不存在|已删除|数据集|datasource/i.test(message)
}

function parseDataConfig(item: VisualDashboardItem): Record<string, any> | null {
  if (!item.dataConfig) return null
  try {
    const parsed = JSON.parse(item.dataConfig)
    return parsed && typeof parsed === 'object' ? parsed : null
  } catch {
    return null
  }
}

function startItemAutoRefresh(item: VisualDashboardItem) {
  const sec = dashboard.value.refreshInterval || 60
  if (sec <= 0 || !item.id) return
  refreshTimers[item.id] = setInterval(() => refreshItem(item), sec * 1000)
}

function clearAllTimers() {
  Object.values(refreshTimers).forEach((t) => clearInterval(t))
  Object.keys(refreshTimers).forEach((k) => delete refreshTimers[k])
}

function fitCanvas() {
  if (!canvasWrapperEl.value || !canvasEl.value) return
  const wrapper = canvasWrapperEl.value
  const wScale = wrapper.clientWidth / canvasWidth.value
  const hScale = wrapper.clientHeight / canvasHeight.value
  const scale = Math.min(wScale, hScale, 1) * 0.95
  canvasEl.value.style.transform = `scale(${scale})`
  canvasEl.value.style.transformOrigin = 'top center'
}

async function refreshAll() {
  await loadAll()
  ElMessage.success(t('dbView.refreshDone'))
}

function toggleTheme() {
  theme.value = theme.value === 'dark' ? 'light' : 'dark'
}

function goBack() { router.back() }

async function shareLink() {
  const url = window.location.href
  try {
    await navigator.clipboard.writeText(url)
  } catch {
    const input = document.createElement('input')
    input.value = url
    document.body.appendChild(input)
    input.select()
    document.execCommand('copy')
    document.body.removeChild(input)
  }
  ElMessage.success(t('dbView.linkCopied'))
}

function goEdit() {
  router.push({ name: 'VisualDashboardEdit', params: { id: dashboardId.value } })
}

async function onDrill(item: VisualDashboardItem, payload: { column: string; value: string }) {
  if (!item.id) return
  const request = itemDrillRequest(item, results[item.id], payload)
  const drill = { id: item.id, request }
  activeDrill = drill
  drillMeta.value = { title: displayTitle(item), column: payload.column, value: payload.value }
  drillDialog.value = true
  drillLoading.value = true
  drillResult.value = undefined
  try {
    const result = await drillItem(item.id, request)
    if (activeDrill === drill) drillResult.value = result
  } catch {
    if (activeDrill === drill) drillDialog.value = false
  } finally {
    if (activeDrill === drill) drillLoading.value = false
  }
}

function resultToCSV(result: QueryResult): string {
  if (!result?.columns?.length) return ''
  const cols = result.columns.map((c) => c.columnName ?? '')
  const esc = (v: any) => { if (v == null) return ''; const s = String(v); return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s }
  return [cols.join(','), ...result.rows.map((row) => cols.map((c) => esc(row[c])).join(','))].join('\n')
}

function downloadCSV(content: string, filename: string) {
  const blob = new Blob(['\ufeff' + content], { type: 'text/csv;charset=utf-8;' })
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a'); a.href = url; a.download = filename; a.click()
  URL.revokeObjectURL(url)
}

async function exportDrill() {
  const drill = activeDrill
  if (!drillResult.value || !drill) return
  if (!drill.request.publicationId) {
    downloadCSV(resultToCSV(drillResult.value), `${drillTitle.value}.csv`)
    return
  }
  drillExporting.value = true
  try {
    const csv = await exportOrderDrill(drill.id, drill.request)
    if (activeDrill === drill) downloadCSV(csv, `${drillTitle.value}.csv`)
  } catch (error) {
    ElMessage.error(error instanceof Error ? error.message : t('dbView.exportFailed'))
  } finally {
    drillExporting.value = false
  }
}

watch(bizDate, () => {
  activeDrill = undefined
  drillDialog.value = false
  drillLoading.value = false
  drillResult.value = undefined
  for (const item of items.value.filter(isOrderDashboardItem)) {
    if (item.id) delete results[item.id]
    void refreshItem(item)
  }
})

watch(fullscreen, () => { nextTick(() => fitCanvas()) })
watch(activeBoardId, () => {
  const board = boards.value.find((b) => b.id === activeBoardId.value)
  if (board) {
    canvasWidth.value = board.canvasWidth || 1920
    canvasHeight.value = board.canvasHeight || 1080
    canvasBg.value = board.canvasBg || '#f5f7fa'
    nextTick(() => fitCanvas())
  }
})

onMounted(() => {
  loadAll()
  window.addEventListener('resize', fitCanvas)
})

onBeforeUnmount(() => {
  clearAllTimers()
  window.removeEventListener('resize', fitCanvas)
})
</script>

<style scoped>
.bi-dashboard-view {
  --bg: #f5f7fa;
  --card-bg: #ffffff;
  --card-border: #e4e7ed;
  --text-1: #303133;
  --text-2: #606266;
  --text-3: #909399;
  --header-bg: #ffffff;
  --accent: #4f9df9;

  height: 100vh;
  display: flex;
  flex-direction: column;
  background: var(--bg);
  color: var(--text-1);
  overflow: hidden;
}

.bi-dashboard-view.theme-dark {
  --bg: #0f1117;
  --card-bg: #1a1d27;
  --card-border: #2a2f3a;
  --text-1: #e5eaf3;
  --text-2: #a3abb9;
  --text-3: #6b7280;
  --header-bg: #1a1d27;
}

/* Header */
.view-header {
  display: flex;
  align-items: center;
  height: 48px;
  background: var(--header-bg);
  border-bottom: 1px solid var(--card-border);
  padding: 0 12px;
  flex-shrink: 0;
  gap: 12px;
}

.header-left { display: flex; align-items: center; gap: 8px; flex-shrink: 0; }
.header-back { cursor: pointer; padding: 4px; border-radius: 4px; }
.header-back:hover { background: var(--card-border); }
.header-logo { color: var(--accent); }
.header-title { font-size: 15px; font-weight: 600; }

.header-tabs { flex: 1; display: flex; align-items: center; gap: 2px; overflow-x: auto; }
.tab-item {
  display: flex; align-items: center; gap: 6px;
  padding: 6px 14px; border-radius: 6px 6px 0 0;
  font-size: 13px; color: var(--text-2); cursor: pointer;
  border-bottom: 2px solid transparent; white-space: nowrap;
  transition: all 0.15s;
}
.tab-item:hover { background: var(--card-border); }
.tab-item.active { color: var(--accent); border-bottom-color: var(--accent); background: var(--bg); }

.header-right { display: flex; align-items: center; gap: 6px; flex-shrink: 0; }

/* Canvas */
.explore-banner { margin-bottom: 12px; border-radius: 10px; }
.view-canvas-wrapper {
  flex: 1;
  overflow: auto;
  display: flex;
  align-items: flex-start;
  justify-content: center;
  padding: 24px;
}

.view-canvas {
  position: relative;
  background: #fff;
  box-shadow: 0 2px 6px rgba(15,23,42,.05), 0 24px 60px -32px rgba(15,23,42,.25);
  border-radius: 14px;
  flex-shrink: 0;
}

.grid-bg { position: absolute; inset: 0; pointer-events: none; }

.canvas-item {
  box-shadow: 0 1px 2px rgba(15,23,42,.06), 0 10px 24px -16px rgba(15,23,42,.22);
  border-radius: 10px;
  overflow: hidden;
  background: #fff;
  border: 1px solid rgba(15,23,42,.06);
  transition: box-shadow .18s ease, transform .18s ease;
}
.canvas-item:hover { box-shadow: 0 2px 4px rgba(15,23,42,.08), 0 18px 36px -20px rgba(37,99,235,.28); }

.item-header {
  display: flex; align-items: center; gap: 6px;
  padding: 4px 8px; background: var(--card-bg);
  border-bottom: 1px solid var(--card-border);
  flex-shrink: 0; min-height: 28px;
}
.item-title-text { font-size: 12px; font-weight: 500; color: var(--text-2); }

.item-body { flex: 1; min-height: 0; overflow: hidden; }

.item-placeholder {
  width: 100%; height: 100%;
  display: flex; flex-direction: column; align-items: center; justify-content: center;
  gap: 8px; color: var(--text-3); font-size: 12px;
}
</style>
