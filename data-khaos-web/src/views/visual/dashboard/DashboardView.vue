<template>
  <div class="bi-view bi-ui" :class="[`theme-${theme}`, { 'is-fullscreen': fullscreen }]">
    <!-- ==================== 顶部栏 ==================== -->
    <header class="v-head">
      <div class="v-head-left">
        <button v-if="!isShare" class="bi-icon-btn" title="返回" @click="goBack"><el-icon><ArrowLeft /></el-icon></button>
        <div class="v-logo"><el-icon :size="16"><DataAnalysis /></el-icon></div>
        <div class="v-title-wrap">
          <div class="v-title-row">
            <h1 class="v-title">{{ dashboard.name ? t(dashboard.name) : t('dbView.dashboard') }}</h1>
            <span v-if="viewMode === 'PUBLISHED' || viewMode === 'LEGACY'" class="bi-badge green">
              <i class="dot" />v{{ dashboard.version || 1 }} · {{ t('dbView.published') }}
            </span>
            <span v-else-if="viewMode === 'DRAFT'" class="bi-badge amber">
              草稿预览{{ publishedVersion ? ` · 线上 v${publishedVersion}` : ' · 未上线' }}
            </span>
            <span v-else-if="viewMode === 'VERSION'" class="bi-badge blue">历史快照 · v{{ publishedVersion }}</span>
            <span v-if="isShare" class="bi-badge blue"><el-icon><Share /></el-icon>只读分享</span>
          </div>
          <div class="v-sub">
            <span v-if="publishedAt || dashboard.updateTime">{{ formatTime(publishedAt || dashboard.updateTime) }}</span>
            <span v-if="boards.length">{{ boards.length }} 个标签页</span>
            <span>{{ displayItems.length }} 个组件</span>
            <span v-if="publishNote" class="v-note" :title="publishNote">说明：{{ publishNote }}</span>
          </div>
        </div>
      </div>

      <nav v-if="tabs.length > 1" class="v-tabs">
        <button
          v-for="tab in tabs"
          :key="tab.id"
          class="v-tab"
          :class="{ active: activeTabId === tab.id }"
          @click="activeTabId = tab.id"
        >
          {{ t(tab.name) }}
        </button>
      </nav>

      <div class="v-head-right">
        <el-date-picker
          v-if="dashboardId === ORDER_DASHBOARD_ID"
          v-model="bizDate"
          type="date"
          value-format="YYYY-MM-DD"
          :aria-label="t('dbView.bizDate')"
          :clearable="false"
          size="small"
          style="width: 136px"
        />
        <el-tooltip content="刷新" placement="bottom">
          <button class="bi-icon-btn" @click="refreshAll"><el-icon><Refresh /></el-icon></button>
        </el-tooltip>
        <el-tooltip v-if="(dashboard.refreshInterval || 0) > 0 && viewMode !== 'UNPUBLISHED'" :content="autoRefresh ? '暂停自动刷新' : '恢复自动刷新'" placement="bottom">
          <button class="bi-icon-btn" :class="{ active: !autoRefresh }" @click="toggleAutoRefresh">
            <el-icon><VideoPause v-if="autoRefresh" /><VideoPlay v-else /></el-icon>
          </button>
        </el-tooltip>
        <el-tooltip content="切换深浅色" placement="bottom">
          <button class="bi-icon-btn" @click="toggleTheme">
            <el-icon><Sunny v-if="theme === 'dark'" /><Moon v-else /></el-icon>
          </button>
        </el-tooltip>
        <el-tooltip :content="fullscreen ? '退出全屏' : '全屏'" placement="bottom">
          <button class="bi-icon-btn" @click="toggleFullscreen"><el-icon><FullScreen /></el-icon></button>
        </el-tooltip>
        <span class="v-divider" />
        <button v-if="!isShare && viewMode !== 'UNPUBLISHED'" class="v-btn" :class="{ active: exploring }" @click="toggleExplore">
          <el-icon><MagicStick /></el-icon>{{ exploring ? t('dbView.exitExplore') : t('dbView.explore') }}
        </button>
        <button v-if="!isShare && dashboard.canManage !== false && (viewMode === 'PUBLISHED' || viewMode === 'LEGACY')" class="v-btn" @click="openShare">
          <el-icon><Share /></el-icon>{{ t('dbView.share') }}
        </button>
        <button v-if="!isShare && dashboard.canEdit !== false && viewMode !== 'VERSION' && viewMode !== 'UNPUBLISHED'" class="v-btn primary" @click="goEdit">
          <el-icon><Edit /></el-icon>{{ t('dbView.edit') }}
        </button>
        <button v-if="!isShare && viewMode === 'VERSION'" class="v-btn primary" @click="backToLatest">返回最新版本</button>
        <button v-if="!isShare && viewMode === 'UNPUBLISHED' && dashboard.canEdit === true" class="v-btn primary" @click="goEdit">进入编辑</button>
      </div>
    </header>

    <!-- ==================== 全局筛选条 ==================== -->
    <div v-if="globalFilters.length && viewMode !== 'UNPUBLISHED'" class="v-filterbar">
      <span class="v-filterbar-title"><el-icon><Filter /></el-icon>筛选</span>
      <div v-for="gf in globalFilters" :key="gf.id" class="v-filter">
        <span class="v-filter-label">{{ gf.label || fieldLabel(gf.fieldCode) }}</span>
        <el-date-picker
          v-if="gf.type === 'DATE'"
          v-model="globalFilterValues[gf.id]"
          size="small"
          type="date"
          value-format="YYYY-MM-DD"
          :placeholder="gf.placeholder || '选择日期'"
          :clearable="true"
          style="width: 150px"
          @update:model-value="applyFilters()"
          @change="applyFilters()"
        />
        <el-date-picker
          v-else-if="gf.type === 'DATE_RANGE'"
          v-model="globalFilterValues[gf.id]"
          size="small"
          type="daterange"
          value-format="YYYY-MM-DD"
          range-separator="至"
          start-placeholder="开始日期"
          end-placeholder="结束日期"
          :clearable="true"
          style="width: 240px"
          @update:model-value="applyFilters()"
          @change="applyFilters()"
        />
        <el-select
          v-else-if="gf.type !== 'INPUT'"
          v-model="globalFilterValues[gf.id]"
          size="small"
          clearable
          filterable
          :placeholder="gf.placeholder || '全部'"
          style="width: 148px"
          @change="applyFilters()"
        >
          <el-option v-for="opt in filterOptions(gf)" :key="opt" :label="opt" :value="opt" />
        </el-select>
        <el-input
          v-else
          v-model="globalFilterValues[gf.id]"
          size="small"
          clearable
          style="width: 148px"
          :placeholder="gf.placeholder || '输入关键词'"
          @change="applyFilters()"
        />
      </div>
      <button class="v-btn sm" @click="resetGlobalFilters"><el-icon><RefreshLeft /></el-icon>重置</button>
      <span class="v-filterbar-hint">临时筛选不会改动线上版本</span>
    </div>

    <!-- ==================== 探索模式 ==================== -->
    <div v-if="exploring" class="v-explore-bar">
      <span class="bi-badge purple"><el-icon><MagicStick /></el-icon>探索模式</span>
      <span class="v-explore-tip">{{ t('dbView.exploreTip') }}</span>
      <span class="v-divider" />
      <el-select v-model="exploreField" size="small" filterable placeholder="选择字段" style="width: 132px">
        <el-option v-for="f in exploreFieldOptions" :key="f.fieldCode" :label="f.name" :value="f.fieldCode" />
      </el-select>
      <el-input v-model="exploreValue" size="small" placeholder="筛选值" style="width: 120px" @keyup.enter="addExploreFilter" />
      <button class="v-btn sm" :disabled="!exploreField || !exploreValue.trim()" @click="addExploreFilter">
        <el-icon><Plus /></el-icon>添加临时筛选
      </button>
      <div class="v-chips">
        <span v-for="(ef, i) in exploreFilters" :key="i" class="v-chip explore">
          {{ fieldLabel(ef.fieldCode) }} = {{ ef.value }}
          <i @click="removeExploreFilter(i)">×</i>
        </span>
        <span v-if="linkageFilter" class="v-chip linkage">
          联动 {{ fieldLabel(linkageFilter.field) }} = {{ linkageFilter.value }}
          <i @click="clearLinkage">×</i>
        </span>
      </div>
      <button class="v-link-btn" :disabled="saveExploreLoading" @click="saveExploreAsDashboard">
        <el-icon><FolderAdd /></el-icon>另存为新看板
      </button>
      <button class="v-link-btn" @click="resetExplore"><el-icon><RefreshLeft /></el-icon>{{ t('dbView.resetExplore') }}</button>
    </div>

    <!-- ==================== 未发布状态 ==================== -->
    <div v-if="viewMode === 'UNPUBLISHED'" class="v-unpublished">
      <div class="v-unpublished-icon"><el-icon :size="30"><DataAnalysis /></el-icon></div>
      <h2>看板尚未发布上线</h2>
      <p>查看端只展示最新上线版本。请进入编辑器完成配置并点击「发布上线」。</p>
      <button class="v-btn primary" @click="goEdit"><el-icon><Edit /></el-icon>进入编辑</button>
    </div>

    <!-- ==================== 画布 ==================== -->
    <div v-else ref="canvasWrapperEl" class="v-canvas-wrap bi-scroll">
      <div class="v-stage" :style="stageStyle">
        <div ref="canvasEl" class="v-canvas" :style="canvasStyle">
          <div v-if="!visibleBoardItems.length" class="v-canvas-empty">
            <el-icon :size="30"><Grid /></el-icon>
            <span>该标签页还没有组件</span>
          </div>

          <div
            v-for="item in visibleBoardItems"
            :key="item.id"
            class="v-card"
            :class="{ kpi: item.chartType === 'NUMBER' }"
            :style="getItemStyle(item)"
          >
            <!-- 悬浮操作条 -->
            <div class="v-card-ops" @mousedown.stop>
              <el-tooltip content="刷新" placement="top">
                <button class="bi-icon-btn sm" @click.stop="refreshItem(item)"><el-icon><Refresh /></el-icon></button>
              </el-tooltip>
              <el-tooltip content="组件全屏" placement="top">
                <button class="bi-icon-btn sm" @click.stop="openZoom(item)"><el-icon><FullScreen /></el-icon></button>
              </el-tooltip>
              <el-tooltip v-if="results[item.id || '']?.rows?.length" content="导出 CSV" placement="top">
                <button class="bi-icon-btn sm" @click.stop="exportItemCsv(item)"><el-icon><Download /></el-icon></button>
              </el-tooltip>
              <el-tooltip v-if="results[item.id || '']?.rows?.length" content="导出 Excel" placement="top">
                <button class="bi-icon-btn sm" @click.stop="exportItemExcel(item)"><el-icon><Document /></el-icon></button>
              </el-tooltip>
              <el-tooltip v-if="item.id && results[item.id] && canExportImage(item)" content="导出图片" placement="top">
                <button class="bi-icon-btn sm" @click.stop="exportItemImage(item)"><el-icon><Picture /></el-icon></button>
              </el-tooltip>
              <el-select
                v-if="exploring"
                :model-value="exploreTypes[item.id || ''] || item.chartType"
                size="small"
                class="v-explore-type"
                @update:model-value="(v: ChartType) => setExploreType(item.id || '', v)"
              >
                <el-option v-for="ct in EXPLORE_CHART_TYPES" :key="ct.type" :label="ct.label" :value="ct.type" />
              </el-select>
            </div>

            <!-- 资源缺失提示 -->
            <div v-if="item.id && itemErrors[item.id] && isMissingError(itemErrors[item.id])" class="v-card-missing">
              <ChartRenderer :item="renderItem(item)" :result="null" :loading="false" :error="itemErrors[item.id]" :theme="theme"
                :height="item.height" @retry="refreshItem(item)">
                <template #state-action>
                  <el-button size="small" type="primary" plain @click.stop="goEdit">{{ t('dbView.fixInEditor') }}</el-button>
                </template>
              </ChartRenderer>
            </div>
            <ChartRenderer
              v-else-if="item.id && (results[item.id] || loadingItems[item.id] || itemErrors[item.id])"
              :ref="(el: any) => setChartRef(item.id, el)"
              :item="renderItem(item)"
              :result="results[item.id] || null"
              :loading="!!loadingItems[item.id] && !results[item.id]"
              :error="itemErrors[item.id] || null"
              :height="item.height"
              :theme="theme"
              :field-labels="datasetFieldLabels"
              :cell-link="(row: Record<string, any>, col: string) => publicationHref(item, row, col)"
              @drill="onChartClick(item, $event)"
              @retry="refreshItem(item)"
            />
            <div v-else class="v-card-placeholder">
              <el-icon :size="22"><component :is="getChartIcon(item.chartType)" /></el-icon>
              <span>{{ t('dbView.loading') }}</span>
            </div>
          </div>
        </div>
      </div>
    </div>

    <!-- ==================== 组件全屏 ==================== -->
    <el-dialog v-model="zoomVisible" :title="zoomItem ? displayTitle(zoomItem) : ''" width="78%" top="6vh" destroy-on-close class="v-zoom-dialog">
      <div v-if="zoomItem" class="v-zoom-body">
        <ChartRenderer
          :item="renderItem(zoomItem)"
          :result="zoomItem.id ? results[zoomItem.id] || null : null"
          :loading="!!zoomItem.id && !!loadingItems[zoomItem.id] && !results[zoomItem.id]"
          :error="zoomItem.id ? itemErrors[zoomItem.id] || null : null"
          :height="560"
          :theme="theme"
        />
      </div>
    </el-dialog>

    <!-- ==================== 下钻弹窗 ==================== -->
    <el-dialog v-model="drillDialog" :title="drillTitle" width="820px" top="8vh" destroy-on-close>
      <div v-loading="drillLoading" class="v-drill-body">
        <el-table v-if="drillResult?.rows?.length" :data="drillResult.rows" border size="small" max-height="420">
          <el-table-column v-for="c in drillColumns" :key="c" :prop="c" :label="datasetFieldLabels[c] || c" min-width="120" show-overflow-tooltip />
        </el-table>
        <el-empty v-else-if="!drillLoading" :description="t('dbView.noDetail')" :image-size="60" />
      </div>
      <template #footer>
        <el-button :icon="Document" :disabled="drillLoading || !drillResult" @click="exportDrillExcel">导出 Excel</el-button>
        <el-button :icon="Download" :disabled="drillLoading || !drillResult" :loading="drillExporting" @click="exportDrill">{{ t('dbView.export') }}</el-button>
        <el-button type="primary" @click="drillDialog = false">{{ t('dbView.close') }}</el-button>
      </template>
    </el-dialog>

    <!-- ==================== 分享访问校验 ==================== -->
    <div v-if="isShare && shareGate.visible" class="v-share-gate">
      <div class="v-share-card">
        <div class="v-share-ico"><el-icon :size="28"><Share /></el-icon></div>
        <h2>{{ shareGate.title }}</h2>
        <p>{{ shareGate.message }}</p>
        <template v-if="shareGate.needPassword">
          <div class="v-share-input-row">
            <el-input
              v-model="sharePasswordInput"
              type="password"
              show-password
              placeholder="请输入提取码"
              maxlength="32"
              @keyup.enter="submitSharePassword"
            />
            <button class="v-btn primary" @click="submitSharePassword">查看看板</button>
          </div>
        </template>
      </div>
    </div>

    <!-- 分享管理（仅所有者/管理员） -->
    <ShareDialog v-if="!isShare" v-model="shareDialog" :dashboard-id="dashboardId" :dashboard-name="dashboard.name" />
  </div>
</template>

<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, onMounted, reactive, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import { useRoute, useRouter, type RouteLocationRaw } from 'vue-router'
import { ElMessage } from 'element-plus'
import {
  Aim, ArrowLeft, DataAnalysis, DataLine, Document, Download, Edit, Filter, FolderAdd, FullScreen, Grid, Histogram, Location, MagicStick,
  Moon, Odometer, Operation, Picture, PieChart, Plus, Refresh, RefreshLeft, Share, Sunny, Tickets, TrendCharts, VideoPause, VideoPlay,
} from '@element-plus/icons-vue'
import ChartRenderer from '@/components/chart/ChartRenderer.vue'
import { CHART_TYPE_LIST, buildDatasetQuery, chartTypeLabel, isDatasetConfig, parseDataConfig } from '@/components/chart/chartConfig'
import { listPublishedDatasets, queryDatasetChart } from '@/api/dataset'
import {
  createDashboard, drillItem, drillShareItem, executeItem, executeShareItem, exportOrderDrill, exportShareOrderDrill,
  getShareMeta, getShareView, isOrderDashboardItem, itemDrillRequest, ORDER_DASHBOARD_DATE,
  ORDER_DASHBOARD_ID, saveDraft, viewDashboard, type DashboardPage, type DashboardViewData, type ItemDrillRequest,
} from '@/api/visual'
import { downloadXlsx } from '@/utils/xlsx'
import ShareDialog from './ShareDialog.vue'
import type { ChartType, DashboardBoard, QueryResult, VisualDashboard, VisualDashboardItem, VisualDataset } from '@/types'

const route = useRoute()
const router = useRouter()
const { t } = useI18n()
const isShare = computed(() => route.name === 'VisualDashboardShare')
const shareToken = computed(() => (route.params.token as string) || '')
const dashboardId = computed(() => (isShare.value ? dashboard.value.id || '' : (route.params.id as string)))

/* 分享访问状态 */
const shareDialog = ref(false)
const sharePassword = ref('')
const sharePasswordInput = ref('')
const shareGate = reactive({ visible: false, title: '', message: '', needPassword: false })

const bizDate = computed({
  get() {
    const day = route.query.bizDate
    return typeof day === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(day) ? day : ORDER_DASHBOARD_DATE
  },
  set(day: string) {
    if (day !== bizDate.value) void router.replace({ query: { ...route.query, bizDate: day }, hash: route.hash })
  },
})

/* ==================== 页面状态 ==================== */
const theme = ref<'light' | 'dark'>('light')
const fullscreen = ref(false)
const viewMode = ref<DashboardViewData['viewMode']>('PUBLISHED')
const dashboard = ref<VisualDashboard>({})
const boards = ref<DashboardBoard[]>([])
const pages = ref<DashboardPage[]>([])
const items = ref<VisualDashboardItem[]>([])
const layoutConfig = ref<Record<string, any>>({})
const activeTabId = ref('')
const publishedVersion = ref<number>()
const publishedAt = ref<string>()
const publishNote = ref<string>()

const canvasWidth = ref(1920)
const canvasHeight = ref(1080)
const canvasBg = ref('var(--bi-bg)')
const scale = ref(1)

const loadingItems = reactive<Record<string, boolean>>({})
const results = reactive<Record<string, QueryResult>>({})
const itemErrors = reactive<Record<string, string>>({})
const itemRequests: Record<string, symbol> = {}
const refreshTimers: Record<string, ReturnType<typeof setInterval>> = {}

/* 数据集元数据（字段白名单：决定全局筛选/联动是否作用于组件） */
const datasetsMeta = ref<VisualDataset[]>([])

/* 全局筛选 */
interface GlobalFilter {
  id: string
  label?: string
  fieldCode: string
  datasetId?: string
  type?: 'SELECT' | 'INPUT' | 'DATE' | 'DATE_RANGE'
  placeholder?: string
  defaultValue?: string | string[]
  options?: string[]
  scope?: string
}
const globalFilters = computed<GlobalFilter[]>(() => Array.isArray(layoutConfig.value.globalFilters) ? layoutConfig.value.globalFilters : [])
const globalFilterValues = reactive<Record<string, any>>({})

/* 探索态（仅当前会话内存，不落库） */
const exploring = ref(false)
const saveExploreLoading = ref(false)
const autoRefresh = ref(true)
const exploreFilters = ref<{ fieldCode: string; value: string }[]>([])
const exploreField = ref('')
const exploreValue = ref('')
const exploreTypes = reactive<Record<string, ChartType>>({})
const EXPLORE_CHART_TYPES = CHART_TYPE_LIST.filter((c) => ['BAR', 'BAR_H', 'LINE', 'AREA', 'PIE', 'TABLE', 'NUMBER'].includes(c.type))

/* 联动 */
const linkageFilter = ref<{ field: string; value: string; sourceItemId: string } | null>(null)

/* 全屏 / 下钻 */
const zoomVisible = ref(false)
const zoomItem = ref<VisualDashboardItem | null>(null)
const drillDialog = ref(false)
const drillLoading = ref(false)
const drillExporting = ref(false)
const drillMeta = ref<{ title: string; column: string; value: string } | null>(null)
const drillTitle = computed(() => (drillMeta.value ? t('dbView.drillTitle', drillMeta.value) : ''))
const drillResult = ref<QueryResult>()
let activeDrill: { id: string; request: ItemDrillRequest } | undefined
const drillColumns = computed(() => (drillResult.value?.columns || []).map((c) => c.columnName ?? ''))

const canvasEl = ref<HTMLDivElement>()
const canvasWrapperEl = ref<HTMLDivElement>()

/* ==================== 标签页 / 画布 ==================== */
const tabs = computed<{ id: string; name: string }[]>(() => {
  if (boards.value.length) return boards.value.filter((b) => b.status !== 0).map((b) => ({ id: b.id, name: b.boardName || b.name || t('dbView.board') }))
  if (pages.value.length > 1) return pages.value.map((p) => ({ id: p.id, name: p.pageName || '页面' }))
  return []
})
const boardItems = computed(() => {
  if (boards.value.length) {
    const list = items.value.filter((i) => i.boardId === activeTabId.value)
    return list.length ? list : (boards.value.length === 1 || !activeTabId.value ? items.value.filter((i) => !i.boardId) : list)
  }
  if (pages.value.length > 1) return items.value.filter((i) => i.pageId === activeTabId.value || !i.pageId)
  return items.value
})
const displayItems = computed(() => items.value)
const visibleBoardItems = computed(() => boardItems.value.filter((i) => i.visible !== 0 && i.id))

/** 按实际组件占用范围裁剪画布（去掉右侧/底部空白），让内容在查看端铺满可视区 */
const contentBounds = computed(() => {
  const list = visibleBoardItems.value
  if (!list.length) {
    return { width: Math.min(canvasWidth.value || 960, 960), height: Math.min(canvasHeight.value || 420, 420) }
  }
  let right = 0
  let bottom = 0
  for (const i of list) {
    right = Math.max(right, (i.posX || 0) + (i.width || 400))
    bottom = Math.max(bottom, (i.posY || 0) + (i.height || 300))
  }
  return { width: Math.max(320, right + 20), height: Math.max(220, bottom + 20) }
})
const canvasStyle = computed(() => ({
  width: `${contentBounds.value.width}px`,
  height: `${contentBounds.value.height}px`,
  backgroundColor: canvasBg.value,
  transform: `scale(${scale.value})`,
  transformOrigin: 'top left',
}))
const stageStyle = computed(() => ({
  width: `${Math.round(contentBounds.value.width * scale.value)}px`,
  height: `${Math.round(contentBounds.value.height * scale.value) + 8}px`,
}))

function computeScale() {
  const wrapperWidth = canvasWrapperEl.value?.clientWidth || 1440
  scale.value = Math.min(1, Math.max(0.18, (wrapperWidth - 40) / Math.max(1, contentBounds.value.width)))
}

function getItemStyle(item: VisualDashboardItem) {
  const isKpi = item.chartType === 'NUMBER'
  return {
    left: `${item.posX || 0}px`,
    top: `${item.posY || 0}px`,
    width: `${item.width || 400}px`,
    height: `${item.height || 300}px`,
    backgroundColor: item.bgColor || 'var(--bi-surface)',
    borderRadius: `${item.borderRadius ?? 12}px`,
    border: `${item.borderWidth ?? 1}px solid ${item.borderColor || 'var(--bi-border)'}`,
    zIndex: item.zIndex || 1,
    ...(isKpi ? {} : {}),
  }
}

function renderItem(item: VisualDashboardItem): VisualDashboardItem {
  const override = item.id ? exploreTypes[item.id] : undefined
  return override && override !== item.chartType ? { ...item, chartType: override } : item
}

function formatTime(value?: string) {
  if (!value) return ''
  const d = new Date(value)
  if (isNaN(d.getTime())) return value
  const pad = (n: number) => String(n).padStart(2, '0')
  return `更新于 ${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`
}

/* ==================== 标题 / 图标 ==================== */
const ORDER_TITLE_SUFFIX = '（最近业务日）'
function displayTitle(item: VisualDashboardItem) {
  if (item.id === 'it_pr2_03') return t('dbView.trendTitle')
  const raw = item.title || ''
  const title = isOrderDashboardItem(item) ? raw.replace(ORDER_TITLE_SUFFIX, '') : raw
  return title ? t(title) : chartTypeLabel(item.chartType)
}
function getChartIcon(type?: string) {
  const map: Record<string, any> = {
    BAR: Histogram, BAR_H: Operation, STACK_BAR: Histogram, LINE: DataLine, PIE: PieChart, AREA: TrendCharts,
    SCATTER: Grid, HEATMAP: Grid, GAUGE: Odometer, TREEMAP: Grid, BOXPLOT: Histogram, MAP: Location,
    TABLE: Tickets, NUMBER: Odometer, FUNNEL: Filter, RADAR: Aim, COMBO: DataAnalysis,
  }
  return map[type || 'TABLE'] || Grid
}

/* ==================== 数据集字段工具 ==================== */
function datasetFields(datasetId?: string) {
  return datasetsMeta.value.find((d) => d.id === datasetId)?.fields || []
}
function fieldLabel(code?: string): string {
  if (!code) return ''
  for (const ds of datasetsMeta.value) {
    const hit = (ds.fields || []).find((f) => f.fieldCode === code)
    if (hit?.fieldName) return hit.fieldName
  }
  for (const item of items.value) {
    const dc = parseDataConfig(item)
    const hit = [...(dc.dimensions || []), ...(dc.metrics || [])].find((f: any) => f.fieldCode === code)
    if (hit?.fieldName) return hit.fieldName
  }
  return code
}
function itemHasField(item: VisualDashboardItem, code: string): boolean {
  const dc = parseDataConfig(item)
  if (!isDatasetConfig(dc)) return false
  const fields = datasetFields(dc.datasetId)
  if (fields.some((f) => f.fieldCode === code)) return true
  return [...(dc.dimensions || []), ...(dc.metrics || [])].some((f: any) => f.fieldCode === code)
}

/* ==================== 全局筛选 / 探索筛选 / 联动 ==================== */
function addDays(dateStr: string, days: number): string {
  const d = new Date(`${dateStr}T00:00:00`)
  if (isNaN(d.getTime())) return dateStr
  d.setDate(d.getDate() + days)
  const p = (n: number) => String(n).padStart(2, '0')
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`
}
function filterOptions(gf: GlobalFilter): string[] {
  const set = new Set<string>(gf.options || [])
  for (const item of items.value) {
    if (!item.id) continue
    const res = results[item.id]
    if (!res?.rows?.length) continue
    if (!(res.columns || []).some((c) => (c.columnName || '') === gf.fieldCode)) continue
    for (const row of res.rows) {
      const v = row[gf.fieldCode]
      if (v != null && v !== '') set.add(String(v))
      if (set.size >= 200) break
    }
  }
  return Array.from(set).sort((a, b) => a.localeCompare(b, 'zh-CN'))
}
const exploreFieldOptions = computed(() => {
  const map = new Map<string, string>()
  for (const item of items.value) {
    const dc = parseDataConfig(item)
    if (!isDatasetConfig(dc)) continue
    for (const d of dc.dimensions || []) if (d.fieldCode && !map.has(d.fieldCode)) map.set(d.fieldCode, d.fieldName || fieldLabel(d.fieldCode))
    for (const f of datasetFields(dc.datasetId)) if (f.fieldType === 'DIMENSION' && f.fieldCode && !map.has(f.fieldCode)) map.set(f.fieldCode, f.fieldName || f.fieldCode)
  }
  return Array.from(map.entries()).map(([fieldCode, name]) => ({ fieldCode, name }))
})

function extraFiltersFor(item: VisualDashboardItem) {
  const out: { fieldCode: string; operator: string; values: string[] }[] = []
  const dc = parseDataConfig(item)
  if (!isDatasetConfig(dc)) return out
  for (const gf of globalFilters.value) {
    if (gf.scope && gf.scope !== 'ALL' && gf.scope !== item.boardId) continue
    if (!itemHasField(item, gf.fieldCode)) continue
    const val = globalFilterValues[gf.id]
    if (gf.type === 'DATE') {
      if (typeof val === 'string' && val) {
        out.push({ fieldCode: gf.fieldCode, operator: 'GTE', values: [val] })
        out.push({ fieldCode: gf.fieldCode, operator: 'LT', values: [addDays(val, 1)] })
      }
      continue
    }
    if (gf.type === 'DATE_RANGE') {
      if (Array.isArray(val) && val.length === 2 && val[0] && val[1]) {
        out.push({ fieldCode: gf.fieldCode, operator: 'GTE', values: [String(val[0])] })
        out.push({ fieldCode: gf.fieldCode, operator: 'LT', values: [addDays(String(val[1]), 1)] })
      }
      continue
    }
    if (val == null || val === '' || Array.isArray(val)) continue
    out.push({ fieldCode: gf.fieldCode, operator: gf.type === 'INPUT' ? 'LIKE' : 'EQ', values: [String(val)] })
  }
  for (const ef of exploreFilters.value) {
    if (!ef.value || !itemHasField(item, ef.fieldCode)) continue
    out.push({ fieldCode: ef.fieldCode, operator: 'LIKE', values: [ef.value] })
  }
  if (linkageFilter.value && item.id !== linkageFilter.value.sourceItemId && itemHasField(item, linkageFilter.value.field)) {
    out.push({ fieldCode: linkageFilter.value.field, operator: 'EQ', values: [linkageFilter.value.value] })
  }
  return out
}

function defaultFilterValue(gf: GlobalFilter) {
  if (gf.type === 'DATE_RANGE') {
    const d = gf.defaultValue
    if (Array.isArray(d)) return d.length === 2 ? [String(d[0]), String(d[1])] : []
    if (typeof d === 'string' && d.includes(',')) return d.split(',').map((x) => x.trim()).filter(Boolean).slice(0, 2)
    return []
  }
  return typeof gf.defaultValue === 'string' ? gf.defaultValue : ''
}
function initGlobalFilterDefaults() {
  for (const gf of globalFilters.value) {
    if (!(gf.id in globalFilterValues)) globalFilterValues[gf.id] = defaultFilterValue(gf)
  }
}
function applyFilters() {
  for (const item of items.value) {
    if (isDatasetConfig(parseDataConfig(item))) void refreshItem(item)
  }
}
function resetGlobalFilters() {
  for (const gf of globalFilters.value) globalFilterValues[gf.id] = defaultFilterValue(gf)
  applyFilters()
}

function toggleExplore() {
  exploring.value = !exploring.value
  if (!exploring.value) resetExplore()
}
function addExploreFilter() {
  const code = exploreField.value
  const value = exploreValue.value.trim()
  if (!code || !value) return
  if (!exploreFilters.value.some((f) => f.fieldCode === code && f.value === value)) exploreFilters.value.push({ fieldCode: code, value })
  exploreValue.value = ''
  applyFilters()
}
function removeExploreFilter(idx: number) {
  exploreFilters.value.splice(idx, 1)
  applyFilters()
}
function setExploreType(itemId: string, type: ChartType) {
  exploreTypes[itemId] = type
}
function clearLinkage() {
  linkageFilter.value = null
  applyFilters()
}
function resetExplore() {
  exploring.value = false
  exploreFilters.value = []
  exploreField.value = ''
  exploreValue.value = ''
  linkageFilter.value = null
  Object.keys(exploreTypes).forEach((k) => delete exploreTypes[k])
  applyFilters()
}

/* ==================== 查询 ==================== */
async function refreshItem(item: VisualDashboardItem) {
  const id = item.id
  if (!id) return
  const dc = parseDataConfig(item)
  const orderItem = isOrderDashboardItem(item)
  if (!isDatasetConfig(dc) && !orderItem && (!item.datasourceId || !item.querySql)) {
    delete results[id]
    itemErrors[id] = t('dbView.missingDataset')
    return
  }
  if (isDatasetConfig(dc) && !dc.datasetId) {
    delete results[id]
    itemErrors[id] = t('dbView.missingDataset')
    return
  }
  const request = Symbol(id)
  itemRequests[id] = request
  loadingItems[id] = true
  delete itemErrors[id]
  try {
    let result: QueryResult
    if (isDatasetConfig(dc)) {
      const res = await queryDatasetChart(buildDatasetQuery(dc, extraFiltersFor(item)))
      result = { columns: res.result.columns, rows: res.result.rows, rowCount: res.result.rows.length }
    } else if (isShare.value) {
      result = await executeShareItem(shareToken.value, id, sharePassword.value || undefined, undefined, orderItem ? bizDate.value : undefined)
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
  return /不存在|已删除|未配置|missing|datasource/i.test(message) && !/权限/.test(message)
}

/* ==================== 联动 / 下钻 ==================== */
function itemConfigOf(item: VisualDashboardItem): Record<string, any> {
  if (!item?.config) return {}
  try {
    const v = JSON.parse(item.config)
    return v && typeof v === 'object' ? v : {}
  } catch { return {} }
}
function itemClickMode(item: VisualDashboardItem): string {
  const cfg = itemConfigOf(item)
  if (cfg.clickMode) return cfg.clickMode
  return isDatasetConfig(parseDataConfig(item)) ? 'LINKAGE' : 'DRILL'
}
function onChartClick(item: VisualDashboardItem, payload: { column: string; value: string }) {
  const mode = itemClickMode(item)
  if (mode === 'NONE') return
  const dc = parseDataConfig(item)
  if (isDatasetConfig(dc)) {
    if (mode === 'DRILL') {
      void openDatasetDrill(item, payload)
      return
    }
    const cur = linkageFilter.value
    if (cur && cur.sourceItemId === item.id && cur.field === payload.column && cur.value === payload.value) {
      linkageFilter.value = null
    } else {
      linkageFilter.value = { field: payload.column, value: payload.value, sourceItemId: item.id || '' }
    }
    for (const other of items.value) {
      if (other.id && other.id !== item.id && isDatasetConfig(parseDataConfig(other))) void refreshItem(other)
    }
    return
  }
  if (mode === 'DRILL') void openDrill(item, payload)
}

/** 数据集组件下钻：按点击维度值查询数据集明细行（最多 200 行） */
async function openDatasetDrill(item: VisualDashboardItem, payload: { column: string; value: string }) {
  if (!item.id) return
  const dc = parseDataConfig(item)
  if (!isDatasetConfig(dc)) return
  if (!payload.column) {
    ElMessage.warning('该图表没有可用于下钻的维度')
    return
  }
  drillMeta.value = { title: displayTitle(item), column: payload.column, value: payload.value }
  drillDialog.value = true
  drillLoading.value = true
  drillResult.value = undefined
  activeDrill = undefined
  try {
    const ds = datasetsMeta.value.find((d) => d.id === dc.datasetId)
    // 下钻明细：把数据集全部字段（维度+数值字段）作为分组列，等价于取原始明细行
    let dims = (ds?.fields || [])
      .filter((f) => f.fieldCode)
      .map((f) => ({ fieldCode: f.fieldCode }))
    if (!dims.length) {
      dims = [...(dc.dimensions || []), ...(dc.metrics || [])]
        .filter((d: any) => d && d.fieldCode)
        .map((d: any) => ({ fieldCode: d.fieldCode }))
    }
    if (!dims.length) {
      drillDialog.value = false
      ElMessage.warning('数据集未定义可下钻字段')
      return
    }
    const base = buildDatasetQuery(dc, extraFiltersFor(item))
    const res = await queryDatasetChart({
      datasetId: String(dc.datasetId),
      dimensions: dims,
      metrics: [],
      filters: [...base.filters, { fieldCode: payload.column, operator: 'EQ', values: [payload.value] }],
      sorts: [],
      limit: 200,
    })
    drillResult.value = { columns: res.result.columns, rows: res.result.rows, rowCount: res.result.rows.length }
  } catch (error: any) {
    ElMessage.error(error instanceof Error ? error.message : t('dbView.readFailed'))
    drillDialog.value = false
  } finally {
    drillLoading.value = false
  }
}

async function openDrill(item: VisualDashboardItem, payload: { column: string; value: string }) {
  if (!item.id) return
  const request = itemDrillRequest(item, results[item.id], payload)
  const drill = { id: item.id, request }
  activeDrill = drill
  drillMeta.value = { title: displayTitle(item), column: payload.column, value: payload.value }
  drillDialog.value = true
  drillLoading.value = true
  drillResult.value = undefined
  try {
    const result = isShare.value
      ? await drillShareItem(shareToken.value, item.id, request, sharePassword.value || undefined)
      : await drillItem(item.id, request)
    if (activeDrill === drill) drillResult.value = result
  } catch {
    if (activeDrill === drill) drillDialog.value = false
  } finally {
    if (activeDrill === drill) drillLoading.value = false
  }
}

/* ==================== 导出 ==================== */
function resultToCSV(result: QueryResult): string {
  if (!result?.columns?.length) return ''
  const cols = result.columns.map((c) => c.columnName ?? '')
  const esc = (v: any) => { if (v == null) return ''; const s = String(v); return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s }
  return [cols.join(','), ...result.rows.map((row) => cols.map((c) => esc(row[c])).join(','))].join('\n')
}
function downloadCSV(content: string, filename: string) {
  const blob = new Blob(['\ufeff' + content], { type: 'text/csv;charset=utf-8;' })
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  a.href = url; a.download = filename; a.click()
  URL.revokeObjectURL(url)
}
function exportItemCsv(item: VisualDashboardItem) {
  const res = item.id ? results[item.id] : undefined
  if (!res) return
  downloadCSV(resultToCSV(res), `${displayTitle(item) || '数据'}.csv`)
}

/** 结果集 → 表头中文别名 + 二维数据 */
function resultToSheetData(result: QueryResult) {
  const cols = (result.columns || []).map((c) => c.columnName ?? '')
  const headers = cols.map((c) => datasetFieldLabels.value[c] || c)
  const rows = (result.rows || []).map((row) => cols.map((c) => row[c] as any))
  return { headers, rows }
}
function exportItemExcel(item: VisualDashboardItem) {
  const res = item.id ? results[item.id] : undefined
  if (!res) return
  const { headers, rows } = resultToSheetData(res)
  const title = displayTitle(item) || '数据'
  downloadXlsx(`${title}.xlsx`, title, headers, rows)
}
function exportDrillExcel() {
  if (!drillResult.value) return
  const cols = drillColumns.value
  const headers = cols.map((c) => datasetFieldLabels.value[c] || c)
  const rows = (drillResult.value.rows || []).map((row) => cols.map((c) => row[c] as any))
  const title = drillMeta.value ? `${drillMeta.value.title}-下钻` : '下钻明细'
  downloadXlsx(`${title}.xlsx`, title, headers, rows)
}

/* 图表实例引用（用于导出 PNG） */
const chartRefs = new Map<string, any>()
function setChartRef(id: string | undefined, el: any) {
  if (!id) return
  if (el) chartRefs.set(id, el)
  else chartRefs.delete(id)
}
function canExportImage(item: VisualDashboardItem) {
  const ct = renderItem(item).chartType
  return ct !== 'TABLE' && ct !== 'NUMBER'
}
function exportItemImage(item: VisualDashboardItem) {
  const id = item.id
  if (!id) return
  const inst = chartRefs.get(id)
  const url: string | null = inst?.getImageDataURL?.() || null
  if (!url) {
    ElMessage.warning('当前图表尚未渲染完成，暂不能导出图片')
    return
  }
  const a = document.createElement('a')
  a.href = url
  a.download = `${displayTitle(item) || '图表'}.png`
  a.click()
}
async function exportDrill() {
  const drill = activeDrill
  if (!drillResult.value) return
  if (!drill?.request.publicationId) {
    downloadCSV(resultToCSV(drillResult.value), `${drillTitle.value}.csv`)
    return
  }
  drillExporting.value = true
  try {
    const csv = isShare.value
      ? await exportShareOrderDrill(shareToken.value, drill.id, drill.request, sharePassword.value || undefined)
      : await exportOrderDrill(drill.id, drill.request)
    if (activeDrill === drill) downloadCSV(csv, `${drillTitle.value}.csv`)
  } catch (error) {
    ElMessage.error(error instanceof Error ? error.message : t('dbView.exportFailed'))
  } finally {
    drillExporting.value = false
  }
}

/* ==================== 订单看板外链 ==================== */
const publicationLinks = computed(() => {
  const links = new Map<string, { publicationAssetId?: string; runEvidenceColumn?: string }>()
  for (const item of items.value) {
    if (!item.id || !item.config) continue
    try {
      const config = JSON.parse(item.config)
      if (typeof config?.publicationAssetId === 'string') links.set(item.id, config)
    } catch { /* 忽略非 JSON 配置 */ }
  }
  return links
})
const datasetFieldLabels = computed<Record<string, string>>(() => {
  const map: Record<string, string> = {}
  for (const ds of datasetsMeta.value) {
    for (const f of ds.fields || []) if (f.fieldCode && f.fieldName) map[f.fieldCode] = f.fieldName
  }
  return map
})
function publicationHref(item: VisualDashboardItem, row: Record<string, unknown>, column: string): string | null {
  const loc = publicationLink(item, row, column)
  if (!loc) return null
  try { return router.resolve(loc).href } catch { return null }
}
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

/* ==================== 加载 ==================== */
function parseLayout(text?: string | null): Record<string, any> {
  if (!text) return {}
  try { const v = JSON.parse(text); return v && typeof v === 'object' ? v : {} } catch { return {} }
}

async function loadAll() {
  clearAllTimers()
  const draft = route.query.preview === 'draft'
  const versionId = typeof route.query.versionId === 'string' ? route.query.versionId : undefined
  try {
    let data: DashboardViewData
    if (isShare.value) {
      const meta = await getShareMeta(shareToken.value)
      if (!meta.valid) {
        shareGate.visible = true
        shareGate.title = '分享链接无法访问'
        shareGate.message = meta.reason || '链接无效或已失效'
        shareGate.needPassword = false
        return
      }
      if (meta.hasPassword && !sharePassword.value) {
        shareGate.visible = true
        shareGate.title = `「${meta.dashboardName || '看板'}」需要提取码`
        shareGate.message = meta.expireAt ? `请输入分享者提供的提取码（有效期至 ${formatShareTime(meta.expireAt)}）` : '请输入分享者提供的提取码查看看板'
        shareGate.needPassword = true
        return
      }
      try {
        data = await getShareView(shareToken.value, sharePassword.value || undefined)
      } catch (error: any) {
        shareGate.visible = true
        shareGate.title = `「${meta.dashboardName || '看板'}」需要提取码`
        shareGate.message = error?.message || '提取码错误，请重新输入'
        shareGate.needPassword = true
        return
      }
      shareGate.visible = false
    } else {
      data = await viewDashboard(dashboardId.value, { draft, versionId })
    }
    viewMode.value = data.viewMode
    dashboard.value = data.dashboard || {}
    boards.value = (data.boards || []).map((b) => ({ ...b, name: b.boardName || b.name || t('dbView.board'), id: b.id }))
    pages.value = data.pages || []
    items.value = data.items || []
    publishedVersion.value = data.publishedVersion
    publishedAt.value = data.publishedAt
    publishNote.value = data.publishNote
    layoutConfig.value = parseLayout(data.dashboard?.layout)
    const firstBoard = boards.value.find((b) => b.status !== 0) || boards.value[0]
    if (firstBoard) {
      activeTabId.value = firstBoard.id
      canvasWidth.value = firstBoard.canvasWidth || Number(layoutConfig.value.canvasWidth) || 1920
      canvasHeight.value = firstBoard.canvasHeight || Number(layoutConfig.value.canvasHeight) || 1080
      canvasBg.value = firstBoard.canvasBg || layoutConfig.value.canvasBg || 'var(--bi-bg)'
    } else if (pages.value.length) {
      activeTabId.value = pages.value[0].id
      canvasWidth.value = pages.value[0].canvasWidth || Number(layoutConfig.value.canvasWidth) || 1920
      canvasHeight.value = pages.value[0].canvasHeight || Number(layoutConfig.value.canvasHeight) || 1080
      canvasBg.value = pages.value[0].canvasBg || layoutConfig.value.canvasBg || 'var(--bi-bg)'
    } else {
      activeTabId.value = ''
      canvasWidth.value = Number(layoutConfig.value.canvasWidth) || 1920
      canvasHeight.value = Number(layoutConfig.value.canvasHeight) || 1080
      canvasBg.value = layoutConfig.value.canvasBg || 'var(--bi-bg)'
    }
    if (canvasBg.value === '#f5f7fa' || canvasBg.value === '#ffffff') canvasBg.value = 'var(--bi-bg)'
    Object.keys(results).forEach((k) => delete results[k])
    Object.keys(itemErrors).forEach((k) => delete itemErrors[k])
    initGlobalFilterDefaults()
    await nextTick()
    computeScale()
    for (const item of items.value) {
      void refreshItem(item)
      startItemAutoRefresh(item)
    }
  } catch (error) {
    ElMessage.error(error instanceof Error ? error.message : t('dbView.readFailed'))
  }
}

function startItemAutoRefresh(item: VisualDashboardItem) {
  const sec = dashboard.value.refreshInterval || 0
  if (sec <= 0 || !item.id) return
  refreshTimers[item.id] = setInterval(() => {
    // 手动暂停或浏览器标签页不可见时跳过本轮刷新
    if (!autoRefresh.value || document.hidden) return
    void refreshItem(item)
  }, sec * 1000)
}
function toggleAutoRefresh() {
  autoRefresh.value = !autoRefresh.value
  ElMessage.success(autoRefresh.value ? '已恢复自动刷新' : '已暂停自动刷新')
}

/** 探索态另存为新看板：把临时图表类型与临时筛选固化到新看板草稿，归属当前用户 */
async function saveExploreAsDashboard() {
  if (isShare.value || !dashboard.value.name) return
  if (viewMode.value === 'UNPUBLISHED' || viewMode.value === 'DRAFT') return
  saveExploreLoading.value = true
  try {
    const baseName = dashboard.value.name.length > 190 ? dashboard.value.name.slice(0, 190) : dashboard.value.name
    const name = `${baseName}（探索）`
    const srcBoards = boards.value.length ? boards.value : [{ id: '__main', boardName: '主页' } as any]
    const boardIdMap = new Map<string, string>()
    const expBoards = srcBoards.map((b, i) => {
      const tempId = `board_exp_${i + 1}`
      if (b.id) boardIdMap.set(b.id, tempId)
      return {
        id: tempId,
        boardName: b.boardName || b.name || `标签页 ${i + 1}`,
        subtitle: (b as any).subtitle,
        icon: b.icon,
        boardType: (b as any).boardType,
        layout: (b as any).layout,
        sortOrder: i,
        status: b.status ?? 1,
      }
    })
    const firstBoardId = expBoards[0]?.id
    const expItems = items.value.map((it, idx) => {
      const dc = parseDataConfig(it)
      const isDs = isDatasetConfig(dc)
      const chartType = (it.id && exploreTypes[it.id]) || it.chartType
      let dataConfig = it.dataConfig
      if (isDs) {
        const next: Record<string, any> = { ...dc }
        if (!Array.isArray(next.filters)) next.filters = []
        for (const ef of exploreFilters.value) {
          if (!ef.value || !itemHasField(it, ef.fieldCode)) continue
          const exists = next.filters.some((f: any) => {
            const code = f.fieldCode || f.field
            const val = Array.isArray(f.values) ? f.values[0] : f.value
            return code === ef.fieldCode && String(val ?? '') === ef.value
          })
          if (!exists) next.filters.push({ fieldCode: ef.fieldCode, operator: 'LIKE', values: [ef.value] })
        }
        dataConfig = JSON.stringify(next)
      }
      return {
        ...it,
        id: `item_exp_${idx + 1}`,
        boardId: (it.boardId && boardIdMap.get(it.boardId)) || firstBoardId,
        pageId: undefined,
        chartType,
        dataConfig,
      }
    })
    const layout = JSON.stringify({
      canvasWidth: canvasWidth.value,
      canvasHeight: canvasHeight.value,
      canvasBg: canvasBg.value === 'var(--bi-bg)' ? '#f3f6fc' : canvasBg.value,
      globalFilters: globalFilters.value.map((gf) => ({ ...gf })),
    })
    const newId = await createDashboard({ name, description: dashboard.value.description, layout })
    if (!newId) throw new Error('创建看板失败')
    await saveDraft(newId, {
      name,
      description: dashboard.value.description,
      layout,
      boards: expBoards,
      items: expItems,
      removedBoardIds: [],
      removedItemIds: [],
    })
    ElMessage.success('已另存为新看板，正在进入编辑')
    void router.push({ name: 'VisualDashboardEdit', params: { id: newId } })
  } catch (e: any) {
    ElMessage.error(e?.message || '另存失败')
  } finally {
    saveExploreLoading.value = false
  }
}
function clearAllTimers() {
  Object.values(refreshTimers).forEach((timer) => clearInterval(timer))
  Object.keys(refreshTimers).forEach((k) => delete refreshTimers[k])
}

async function refreshAll() {
  for (const item of items.value) await refreshItem(item)
  ElMessage.success(t('dbView.refreshDone'))
}

function toggleTheme() { theme.value = theme.value === 'dark' ? 'light' : 'dark' }
function toggleFullscreen() {
  fullscreen.value = !fullscreen.value
  nextTick(() => computeScale())
}
function goBack() { router.back() }
function goEdit() {
  if (isShare.value) return
  router.push({ name: 'VisualDashboardEdit', params: { id: dashboardId.value } })
}
function backToLatest() {
  const query = { ...route.query }
  delete query.versionId
  void router.replace({ query })
}
function openShare() { shareDialog.value = true }
function formatShareTime(v?: string) {
  if (!v) return ''
  const d = new Date(v)
  if (isNaN(d.getTime())) return v
  const p = (n: number) => String(n).padStart(2, '0')
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}`
}
function submitSharePassword() {
  const pwd = sharePasswordInput.value.trim()
  if (!pwd) return
  sharePassword.value = pwd
  sharePasswordInput.value = ''
  void loadAll()
}
function openZoom(item: VisualDashboardItem) {
  zoomItem.value = item
  zoomVisible.value = true
}

watch(bizDate, () => {
  activeDrill = undefined
  drillDialog.value = false
  drillResult.value = undefined
  for (const item of items.value.filter(isOrderDashboardItem)) {
    if (item.id) delete results[item.id]
    void refreshItem(item)
  }
})
watch(() => [route.query.versionId, route.query.preview], () => { void loadAll() })
watch(() => route.params.token, () => { if (isShare.value) { sharePassword.value = ''; shareGate.visible = false; void loadAll() } })
watch(fullscreen, () => { nextTick(() => computeScale()) })
watch(() => contentBounds.value.width, () => { nextTick(() => computeScale()) })
watch(activeTabId, () => {
  const board = boards.value.find((b) => b.id === activeTabId.value)
  if (board) {
    canvasWidth.value = board.canvasWidth || Number(layoutConfig.value.canvasWidth) || 1920
    canvasHeight.value = board.canvasHeight || Number(layoutConfig.value.canvasHeight) || 1080
    canvasBg.value = board.canvasBg || layoutConfig.value.canvasBg || 'var(--bi-bg)'
  } else {
    const page = pages.value.find((p) => p.id === activeTabId.value)
    if (page) {
      canvasWidth.value = page.canvasWidth || Number(layoutConfig.value.canvasWidth) || 1920
      canvasHeight.value = page.canvasHeight || Number(layoutConfig.value.canvasHeight) || 1080
      canvasBg.value = page.canvasBg || layoutConfig.value.canvasBg || 'var(--bi-bg)'
    }
  }
  nextTick(() => computeScale())
})

let resizeObserver: ResizeObserver | null = null
function onKeydown(e: KeyboardEvent) {
  if (e.key === 'Escape' && fullscreen.value) fullscreen.value = false
}

onMounted(async () => {
  try { datasetsMeta.value = (await listPublishedDatasets()) || [] } catch { datasetsMeta.value = [] }
  void loadAll()
  window.addEventListener('resize', computeScale)
  window.addEventListener('keydown', onKeydown)
  if (canvasWrapperEl.value) {
    resizeObserver = new ResizeObserver(computeScale)
    resizeObserver.observe(canvasWrapperEl.value)
  }
})
onBeforeUnmount(() => {
  clearAllTimers()
  window.removeEventListener('resize', computeScale)
  window.removeEventListener('keydown', onKeydown)
  resizeObserver?.disconnect()
  resizeObserver = null
})
</script>

<style scoped>

.bi-view {
  margin: calc(-1 * clamp(12px, 2.5vw, 28px));
  height: calc(100dvh - 57px);
  min-height: 540px;
  display: flex; flex-direction: column;
  background: var(--bi-bg);
  color: var(--bi-ink);
  overflow: hidden;
  position: relative;
}
.bi-view.is-fullscreen {
  position: fixed; inset: 0; z-index: 3000; margin: 0; height: 100dvh;
}

/* ==================== 顶部栏 ==================== */
.v-head {
  display: flex; align-items: center; gap: 16px;
  height: 60px; padding: 0 16px 0 10px; flex-shrink: 0;
  background: var(--bi-header-bg);
  border-bottom: 1px solid var(--bi-border);
}
.v-head-left { display: flex; align-items: center; gap: 10px; min-width: 0; }
.v-logo {
  width: 32px; height: 32px; border-radius: 9px; flex: none;
  display: flex; align-items: center; justify-content: center;
  background: linear-gradient(135deg, var(--bi-primary), #4b85d8); color: #fff;
  box-shadow: 0 4px 10px -4px rgba(33, 93, 186, .45);
}
.v-title-wrap { display: flex; flex-direction: column; min-width: 0; gap: 1px; }
.v-title-row { display: flex; align-items: center; gap: 8px; min-width: 0; }
.v-title { margin: 0; font-size: 15px; font-weight: 650; color: var(--bi-ink); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; max-width: 280px; letter-spacing: -0.1px; }
.v-sub { display: flex; align-items: center; gap: 10px; font-size: 11.5px; color: var(--bi-ink-3); white-space: nowrap; overflow: hidden; }
.v-sub span + span::before { content: '·'; margin-right: 10px; color: var(--bi-border-strong); }
.v-note { max-width: 220px; overflow: hidden; text-overflow: ellipsis; }

.v-tabs { flex: 1; display: flex; align-items: center; justify-content: center; gap: 4px; overflow-x: auto; min-width: 0; scrollbar-width: none; }
.v-tabs::-webkit-scrollbar { display: none; }
.v-tab {
  border: none; background: transparent; cursor: pointer; font-family: inherit;
  height: 32px; padding: 0 14px; border-radius: 8px; font-size: 13px; color: var(--bi-ink-2);
  white-space: nowrap; transition: all .15s ease; position: relative;
}
.v-tab:hover { background: var(--bi-surface-3); color: var(--bi-ink); }
.v-tab.active { background: var(--bi-primary-soft); color: var(--bi-primary); font-weight: 650; }

.v-head-right { display: flex; align-items: center; gap: 6px; flex-shrink: 0; }
.v-divider { width: 1px; height: 20px; background: var(--bi-border); margin: 0 4px; flex: none; }
.v-btn {
  display: inline-flex; align-items: center; gap: 5px; height: 30px; padding: 0 11px;
  border-radius: 8px; border: 1px solid var(--bi-border-strong); background: var(--bi-surface);
  color: var(--bi-ink-2); font-size: 12.5px; font-weight: 550; cursor: pointer; white-space: nowrap; font-family: inherit;
  transition: all .15s ease;
}
.v-btn:hover { border-color: var(--bi-primary); color: var(--bi-primary); background: var(--bi-primary-soft); }
.v-btn.primary { background: var(--bi-primary); border-color: var(--bi-primary); color: #fff; }
.v-btn.primary:hover { background: var(--bi-primary-hover); border-color: var(--bi-primary-hover); color: #fff; }
.v-btn.active { background: var(--bi-purple-soft); border-color: transparent; color: var(--bi-purple); }
.v-btn.sm { height: 28px; padding: 0 9px; font-size: 12px; }
.v-btn:disabled { opacity: .45; cursor: not-allowed; }
.v-link-btn { border: none; background: transparent; color: var(--bi-primary); cursor: pointer; font-size: 12.5px; display: inline-flex; align-items: center; gap: 4px; font-family: inherit; padding: 4px 6px; border-radius: 6px; }
.v-link-btn:hover { background: var(--bi-primary-soft); }
.dot { width: 6px; height: 6px; border-radius: 50%; background: currentColor; display: inline-block; }

/* ==================== 筛选条 / 探索条 ==================== */
.v-filterbar {
  display: flex; align-items: center; gap: 14px; flex-wrap: wrap;
  padding: 9px 20px; background: var(--bi-surface-2); border-bottom: 1px solid var(--bi-border);
  flex-shrink: 0;
}
.v-filterbar-title { display: inline-flex; align-items: center; gap: 5px; font-size: 12px; font-weight: 650; color: var(--bi-ink-2); }
.v-filter { display: inline-flex; align-items: center; gap: 7px; }
.v-filter-label { font-size: 12px; color: var(--bi-ink-3); white-space: nowrap; }
.v-filterbar-hint { font-size: 11.5px; color: var(--bi-ink-3); margin-left: auto; opacity: .85; }

.v-explore-bar {
  display: flex; align-items: center; gap: 10px; flex-wrap: wrap;
  padding: 8px 20px; background: var(--bi-purple-soft); border-bottom: 1px solid var(--bi-purple);
  flex-shrink: 0; position: relative;
}
.v-explore-bar::before { content: ''; position: absolute; left: 0; top: 0; bottom: 0; width: 3px; background: var(--bi-purple); }
.v-explore-tip { font-size: 12px; color: var(--bi-ink-2); }
.v-chips { display: flex; align-items: center; gap: 6px; flex-wrap: wrap; }
.v-chip { display: inline-flex; align-items: center; gap: 4px; padding: 2px 8px; border-radius: 6px; font-size: 11.5px; font-weight: 550; }
.v-chip.explore { background: var(--bi-surface); color: var(--bi-purple); border: 1px solid rgba(106, 69, 194, .25); }
.v-chip.linkage { background: var(--bi-primary-soft); color: var(--bi-primary); border: 1px solid rgba(33, 93, 186, .25); }
.v-chip i { font-style: normal; cursor: pointer; opacity: .65; margin-left: 2px; }
.v-chip i:hover { opacity: 1; }

/* ==================== 画布 ==================== */
.v-canvas-wrap {
  flex: 1; overflow: auto; padding: 18px 12px 32px;
  background:
    radial-gradient(circle at 1px 1px, var(--bi-border) 1px, transparent 0) 0 0 / 22px 22px,
    var(--bi-bg);
}
.v-stage { margin: 0 auto; position: relative; }
.v-canvas { position: relative; border-radius: 14px; box-shadow: var(--bi-shadow-1); }

.v-canvas-empty {
  position: absolute; inset: 0; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 10px;
  color: var(--bi-ink-3); font-size: 13px;
}

.v-card {
  position: absolute; overflow: hidden; display: flex; flex-direction: column;
  transition: box-shadow .18s ease, border-color .18s ease;
  box-shadow: var(--bi-shadow-1);
}
.v-card:hover { box-shadow: var(--bi-shadow-2); border-color: var(--bi-border-strong); }
.v-card.kpi { border-radius: 12px; }

.v-card-ops {
  position: absolute; top: 8px; right: 8px; z-index: 6;
  display: flex; align-items: center; gap: 2px;
  opacity: 0; transform: translateY(-2px); transition: opacity .15s ease, transform .15s ease;
  background: color-mix(in srgb, var(--bi-surface) 88%, transparent);
  border: 1px solid var(--bi-border); border-radius: 8px; padding: 2px;
  backdrop-filter: blur(4px);
}
.v-card:hover .v-card-ops { opacity: 1; transform: translateY(0); }
.bi-icon-btn.sm { width: 24px; height: 24px; border-radius: 6px; font-size: 12px; }
.v-explore-type { width: 86px; }
.v-explore-type :deep(.el-select__wrapper) { min-height: 24px; padding: 0 6px; font-size: 11.5px; }

.v-card-placeholder {
  height: 100%; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 8px;
  color: var(--bi-ink-3); font-size: 12.5px;
}
.v-card-missing { height: 100%; }
.v-link { color: var(--bi-primary); font-weight: 550; text-decoration: none; }
.v-link:hover { text-decoration: underline; }

/* ==================== 未发布 ==================== */
.v-unpublished {
  flex: 1; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 10px; padding: 40px;
  text-align: center;
}
.v-unpublished-icon {
  width: 64px; height: 64px; border-radius: 18px; display: flex; align-items: center; justify-content: center;
  background: var(--bi-primary-soft); color: var(--bi-primary); margin-bottom: 6px;
}
.v-unpublished h2 { margin: 0; font-size: 18px; font-weight: 650; color: var(--bi-ink); }
.v-unpublished p { margin: 0 0 10px; color: var(--bi-ink-3); font-size: 13px; }

/* ==================== 弹窗 ==================== */
.v-zoom-body { height: 62vh; min-height: 360px; border: 1px solid var(--bi-border); border-radius: 12px; overflow: hidden; background: var(--bi-surface); }
.v-drill-body { min-height: 200px; }

@media (max-width: 1100px) {
  .v-head { height: auto; flex-wrap: wrap; padding: 8px 12px; gap: 8px; }
  .v-tabs { order: 3; flex-basis: 100%; justify-content: flex-start; }
  .v-sub { display: none; }
  .v-filterbar-hint { display: none; }
}

/* ==================== 分享访问门禁 ==================== */
.v-share-gate {
  position: absolute; inset: 54px 0 0 0; z-index: 20; display: flex; align-items: center; justify-content: center;
  background: var(--bi-bg); padding: 24px;
}
.v-share-card {
  width: min(440px, 100%); padding: 32px 28px 28px; border-radius: 16px; text-align: center;
  background: var(--bi-surface); border: 1px solid var(--bi-border); box-shadow: 0 18px 48px -24px rgba(15, 23, 42, .28);
  display: flex; flex-direction: column; align-items: center; gap: 10px;
}
.v-share-ico {
  width: 56px; height: 56px; border-radius: 16px; display: flex; align-items: center; justify-content: center;
  background: var(--bi-primary-soft); color: var(--bi-primary);
}
.v-share-card h2 { margin: 4px 0 0; font-size: 17px; font-weight: 650; color: var(--bi-ink); }
.v-share-card p { margin: 0; font-size: 12.5px; line-height: 1.6; color: var(--bi-ink-3); }
.v-share-input-row { width: 100%; display: flex; gap: 8px; margin-top: 8px; }
.v-share-input-row .el-input { flex: 1; }

/* ==================== 窄屏适配 ==================== */
.bi-view :deep(.el-dialog) { max-width: 94vw; }
@media (max-width: 768px) {
  .v-head { height: auto; min-height: 54px; flex-wrap: wrap; padding: 8px 10px; gap: 8px; }
  .v-head-left { flex: 1; min-width: 0; }
  .v-title { max-width: 46vw; }
  .v-head-right { flex-wrap: wrap; gap: 4px; }
  .v-tabs { order: 5; width: 100%; overflow-x: auto; }
  .v-filterbar { flex-wrap: nowrap; overflow-x: auto; }
  .v-filter { flex: none; }
  .v-explore-bar { flex-wrap: wrap; overflow-x: auto; }
  .v-share-gate { inset: 54px 0 0 0; padding: 12px; }
}
</style>