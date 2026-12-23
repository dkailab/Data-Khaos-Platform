<template>
  <div ref="rootEl" class="chart-renderer bi-ui" :class="`theme-${theme || 'light'}`">
    <!-- 标题 -->
    <div v-if="showTitleBar" class="cr-head" :class="`align-${(style.title?.align as string) || 'left'}`">
      <div class="cr-head-text">
        <span class="cr-title" :style="titleStyle">{{ displayTitle }}</span>
        <span v-if="style.title?.subtitle" class="cr-subtitle">{{ style.title.subtitle }}</span>
      </div>
      <slot name="head-extra" />
    </div>

    <div class="chart-body" :class="{ 'has-title': showTitleBar }">
      <!-- 加载中 -->
      <div v-if="loading && !hasData" class="cr-state">
        <div class="cr-skeleton">
          <i v-for="n in 6" :key="n" :style="{ height: skeletonHeights[n - 1] }" />
        </div>
        <span class="cr-state-desc">数据加载中…</span>
      </div>

      <!-- 错误 / 无权限 -->
      <div v-else-if="error" class="cr-state" :class="{ danger: !isPermissionError }">
        <div class="cr-state-icon">
          <el-icon :size="24"><Lock v-if="isPermissionError" /><WarningFilled v-else /></el-icon>
        </div>
        <span class="cr-state-title">{{ isPermissionError ? '当前字段无访问权限' : '查询失败' }}</span>
        <span class="cr-state-desc">{{ error }}</span>
        <div class="cr-state-actions">
          <el-button v-if="!isPermissionError" size="small" plain :icon="Refresh" @click="emit('retry')">重试</el-button>
          <slot name="state-action" />
        </div>
      </div>

      <!-- 空数据 -->
      <div v-else-if="!rows.length" class="cr-state">
        <div class="cr-state-icon soft"><el-icon :size="24"><DataLine /></el-icon></div>
        <span class="cr-state-title">暂无数据</span>
        <span class="cr-state-desc">{{ emptyHint }}</span>
        <slot name="state-action" />
      </div>

      <!-- 明细表 -->
      <div v-else-if="chartType === 'TABLE'" class="table-wrap">
        <div class="cr-table-scroll bi-scroll">
        <table class="cr-table">
          <thead>
            <tr>
              <th v-for="c in columns" :key="c" :class="{ num: isNumericCol(c) }">
                <span class="th-inner">
                  <span v-if="fieldSourceOf(c) === 'PUBLIC'" class="src-dot public" title="公共字段">公</span>
                  {{ columnLabel(c) }}
                </span>
              </th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="(row, ri) in rows" :key="ri">
              <td v-for="c in columns" :key="c" :class="{ num: isNumericCol(c) }" :style="cellTdStyle(row, c)">
                <slot v-if="$slots['table-cell']" name="table-cell" :row="row" :column="c" />
                <template v-else>
                  <span v-if="cellFormat(row, c).bar" class="cr-databar" :style="{ width: (cellFormat(row, c).bar!.ratio * 100) + '%', background: cellFormat(row, c).bar!.color }" />
                  <span class="cr-cell-content">
                    <span v-if="cellFormat(row, c).icon" class="cr-cell-icon" :style="{ color: cellFormat(row, c).icon!.color }">{{ cellFormat(row, c).icon!.glyph }}</span>
                    <span v-if="cellFormat(row, c).tag" class="cr-cell-tag" :style="tagStyle(cellFormat(row, c).tag!.color)">{{ cellFormat(row, c).tag!.text }}</span>
                    <a v-else-if="cellHref(row, c)" class="cr-link" :href="cellHref(row, c) || undefined" @click.stop>{{ formatCell(row[c], c) }}</a>
                    <span v-else :style="{ color: cellFormat(row, c).color }">{{ formatCell(row[c], c) }}</span>
                  </span>
                </template>
              </td>
            </tr>
          </tbody>
        </table>
        </div>
        <div class="table-foot">共 {{ rows.length }} 行</div>
      </div>

      <!-- 指标卡 -->
      <div v-else-if="chartType === 'NUMBER'" class="metric-card" :style="{ justifyContent: metricJustify }">
        <div class="metric-top">
          <span class="metric-name">{{ metricName }}</span>
          <span v-if="metricSubtitle" class="metric-subtitle">{{ metricSubtitle }}</span>
        </div>
        <div class="metric-value-row">
          <span class="metric-value" :class="{ 'is-small': metricDisplay.length > 9 }" :style="{ color: metricColor }">{{ metricDisplay }}</span>
          <span v-if="unitText" class="metric-unit">{{ unitText }}</span>
        </div>
        <div class="metric-foot">
          <template v-if="isCompare && compareValue !== null">
            <span class="metric-delta" :class="compareClass">
              <el-icon :size="12"><component :is="compareArrow" /></el-icon>{{ compareRateText }}
            </span>
            <span class="metric-compare-label">{{ compareLabel }} {{ compareValueText }}</span>
          </template>
          <template v-if="metricTag">
            <span class="metric-tag" :style="tagStyle(metricTag.color)">{{ metricTag.text }}</span>
          </template>
          <template v-if="!isCompare && extraMetrics.length">
            <span v-for="em in extraMetrics" :key="em.code" class="metric-extra">
              <i>{{ em.name }}</i><b>{{ em.text }}</b>
            </span>
          </template>
        </div>
        <div v-if="spark" ref="sparkEl" class="metric-spark" />
      </div>

      <!-- ECharts 图表 -->
      <div v-else ref="chartEl" class="chart-box" />
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import * as echarts from 'echarts'
import { ArrowDownBold, ArrowUpBold, DataLine, Lock, Refresh, WarningFilled } from '@element-plus/icons-vue'
import type { QueryResult, VisualDashboardItem } from '@/types'
import {
  evaluateCellFormat, fieldSource, formatAxisNumber, formatMetricValue, formatValue, paletteColors, parseDataConfig, parseStyle,
  type ChartStyleConfig, type ConditionalFormatRule,
} from './chartConfig'

const props = withDefaults(defineProps<{
  item: VisualDashboardItem
  result: QueryResult | null
  loading?: boolean
  height?: number
  theme?: 'light' | 'dark'
  showTitle?: boolean
  /** 查询/权限错误文案（为空表示正常） */
  error?: string | null
  /** 指标卡为多指标时的紧凑样式 */
  compact?: boolean
  /** 字段编码 → 中文名映射（组件配置未带 fieldName 时兜底） */
  fieldLabels?: Record<string, string>
  /** 表格单元格外链：返回跳转地址则渲染为链接 */
  cellLink?: (row: Record<string, any>, column: string) => string | null
}>(), { showTitle: true, theme: 'light' })

const emit = defineEmits<{
  (e: 'drill', payload: { column: string; value: string }): void
  (e: 'retry'): void
}>()

const rootEl = ref<HTMLDivElement>()
const chartEl = ref<HTMLDivElement>()
const sparkEl = ref<HTMLDivElement>()
let chart: echarts.ECharts | null = null
let sparkChart: echarts.ECharts | null = null
let ro: ResizeObserver | null = null

const chartType = computed(() => props.item.chartType || 'TABLE')
const style = computed<ChartStyleConfig>(() => parseStyle(props.item.styleConfig))
const dataConfig = computed(() => parseDataConfig(props.item))
const rows = computed(() => props.result?.rows || [])
const columns = computed(() => (props.result?.columns || []).map((c) => c.columnName).filter((n): n is string => !!n))
const hasData = computed(() => rows.value.length > 0)

const displayTitle = computed(() => style.value.title?.text || props.item.title || '')
const showTitleBar = computed(() =>
  props.showTitle !== false && chartType.value !== 'NUMBER' && style.value.title?.show !== false && !!displayTitle.value,
)
const titleStyle = computed(() => ({
  fontSize: `${Number(style.value.title?.fontSize || 14)}px`,
  color: style.value.title?.color || undefined,
}))
const emptyHint = computed(() => {
  const mode = dataConfig.value?.mode
  if (mode === 'DATASET' || mode === 'MODEL') return '当前筛选条件下没有可展示的记录'
  if (!props.item.datasourceId && !props.item.querySql && !rows.value.length) return '组件尚未绑定数据，请在编辑页配置数据集'
  return '请调整筛选条件或稍后重试'
})
const isPermissionError = computed(() => /权限|无权|forbidden|403/i.test(props.error || ''))
const skeletonHeights = [46, 72, 58, 88, 66, 94]

/* ==================== 字段 / 列 ==================== */
function numericColumns(): string[] {
  return columns.value.filter((c) => rows.value.some((r) => r[c] != null && r[c] !== '' && !isNaN(Number(r[c]))))
}
const xCol = computed(() => {
  const dc = dataConfig.value
  return dc.xAxisColumn
    || dc.dimensions?.[0]?.fieldCode
    || props.item.config && safeJson(props.item.config).xAxisColumn
    || columns.value[0] || ''
})
const metricCols = computed<string[]>(() => {
  const dc = dataConfig.value
  const fromCfg = (dc.metrics || []).map((m: any) => m.fieldCode).filter((c: string) => c && columns.value.includes(c))
  if (fromCfg.length) return fromCfg
  const legacy = props.item.config ? safeJson(props.item.config) : {}
  if (legacy.valueColumn && columns.value.includes(legacy.valueColumn)) {
    return [legacy.valueColumn, ...(legacy.valueColumn2 && columns.value.includes(legacy.valueColumn2) ? [legacy.valueColumn2] : [])]
  }
  const nums = numericColumns().filter((c) => c !== xCol.value)
  return nums.length ? nums : numericColumns()
})
const seriesCol = computed(() => {
  const dc = dataConfig.value
  return dc.seriesColumn
    || dc.dimensions?.[1]?.fieldCode
    || (props.item.config ? safeJson(props.item.config).seriesColumn : '')
    || columns.value.find((c) => c !== xCol.value && !metricCols.value.includes(c))
    || ''
})
function safeJson(text: string): Record<string, any> {
  try { const v = JSON.parse(text); return v && typeof v === 'object' ? v : {} } catch { return {} }
}
function num(v: any): number | null {
  if (v == null || v === '') return null
  const n = Number(v)
  return isNaN(n) ? null : n
}
function fieldSourceOf(code: string): 'PUBLIC' | 'PRIVATE' {
  return fieldSource(dataConfig.value, code)
}
function columnLabel(code: string): string {
  const dc = dataConfig.value
  const hit = [...(dc.dimensions || []), ...(dc.metrics || [])].find((f: any) => f.fieldCode === code)
  return hit?.fieldName || hit?.alias || props.fieldLabels?.[code] || code
}
function cellHref(row: Record<string, any>, col: string): string | null {
  return props.cellLink ? props.cellLink(row, col) : null
}
function isNumericCol(code: string): boolean {
  return metricCols.value.includes(code) || (!dataConfig.value.dimensions?.some((d: any) => d.fieldCode === code) && numericColumns().includes(code))
}
function formatCell(v: unknown, col: string): string {
  if (v == null || v === '') return '-'
  if (isNumericCol(col)) {
    const n = Number(v)
    if (!isNaN(n)) return formatValue(n, style.value)
  }
  return String(v)
}

/* ==================== 条件格式 ==================== */
const rules = computed<ConditionalFormatRule[]>(() => style.value.conditionalFormats || [])
const colBounds = computed<Record<string, { min: number; max: number }>>(() => {
  const out: Record<string, { min: number; max: number }> = {}
  for (const c of columns.value) {
    const vals = rows.value.map((r) => num(r[c])).filter((n): n is number => n !== null)
    if (vals.length) out[c] = { min: Math.min(...vals), max: Math.max(...vals) }
  }
  return out
})
function cellFormat(row: Record<string, any>, col: string) {
  return evaluateCellFormat(rules.value, col, fieldSourceOf(col), row[col], colBounds.value[col])
}
function cellTdStyle(row: Record<string, any>, col: string) {
  const f = cellFormat(row, col)
  return f.background ? { background: f.background } : undefined
}
function tagStyle(color: string) {
  return { color, background: color + '1f', borderColor: color + '33' }
}
function applySeriesRules(series: any[], metricCode: string) {
  const list = rules.value.filter((r) => r.enabled !== false && r.type === 'THRESHOLD' && (!r.fieldCode || r.fieldCode === metricCode))
  if (!list.length) return
  const src = fieldSourceOf(metricCode)
  for (const s of series) {
    if (!Array.isArray(s.data)) continue
    s.data = s.data.map((item: any) => {
      const v = typeof item === 'object' && item !== null ? num(item.value) : num(item)
      if (v === null) return item
      let color: string | undefined
      for (const r of list) {
        if ((r.source || 'ALL') !== 'ALL' && r.source !== src) continue
        const a = Number(r.value)
        let hit = false
        if (r.operator === 'BETWEEN') hit = v >= Math.min(a, Number(r.value2)) && v <= Math.max(a, Number(r.value2))
        else if (r.operator === 'GTE') hit = v >= a
        else if (r.operator === 'LT') hit = v < a
        else if (r.operator === 'LTE') hit = v <= a
        else if (r.operator === 'EQ') hit = v === a
        else if (r.operator === 'NE') hit = v !== a
        else if (!isNaN(a)) hit = v > a
        else hit = false
        if (hit && r.color) { color = r.color; break }
      }
      if (!color) return item
      if (typeof item === 'object' && item !== null) return { ...item, itemStyle: { ...(item.itemStyle || {}), color } }
      return { value: item, itemStyle: { color } }
    })
  }
}

/* ==================== 指标卡 ==================== */
const metricName = computed(() => style.value.metricName || displayTitle.value || columnLabel(metricCols.value[0] || '') || '指标')
const metricSubtitle = computed(() => style.value.metricSubtitle || '')
const unitText = computed(() => style.value.unit || '')
const isCompare = computed(() => style.value.metricMode === 'compare')
const spark = computed(() => !!style.value.spark)
const metricJustify = computed(() => (props.compact ? 'center' : 'center'))

const orderedRows = computed(() => {
  const x = xCol.value
  if (!x) return rows.value
  return [...rows.value].sort((a, b) => {
    const va = Date.parse(String(a[x] ?? ''))
    const vb = Date.parse(String(b[x] ?? ''))
    if (!isNaN(va) && !isNaN(vb)) return va - vb
    return String(a[x] ?? '').localeCompare(String(b[x] ?? ''))
  })
})
const mainMetricCol = computed(() => metricCols.value[0] || numericColumns()[0] || '')
const metricRawValue = computed<number | null>(() => {
  const col = mainMetricCol.value
  if (!col) return null
  const list = orderedRows.value
  const row = list.length > 1 && dataConfig.value.dimensions?.length ? list[list.length - 1] : list[0]
  return num(row?.[col])
})
const metricDisplay = computed(() => (metricRawValue.value === null ? '--' : formatMetricValue(metricRawValue.value, style.value)))

const compareValue = computed<number | null>(() => {
  if (!isCompare.value) return null
  const col = mainMetricCol.value
  if (!col) return null
  const list = orderedRows.value
  const latest = num(list[list.length - 1]?.[col])
  if (latest === null) return null
  if (style.value.compareMode === 'ref' && style.value.valueColumn2) {
    return num(list[list.length - 1]?.[style.value.valueColumn2])
  }
  if (list.length > 1) return num(list[list.length - 2]?.[col])
  return null
})
const compareRate = computed<number | null>(() => {
  const latest = metricRawValue.value
  const base = compareValue.value
  if (latest === null || base === null || !base) return null
  return ((latest - base) / Math.abs(base)) * 100
})
const compareLabel = computed(() => style.value.compareLabel || (style.value.compareMode === 'ref' ? '同比' : '环比'))
const compareValueText = computed(() => (compareValue.value === null ? '--' : formatMetricValue(compareValue.value, style.value)))
const compareRateText = computed(() => {
  const r = compareRate.value
  return r === null ? '--' : (r >= 0 ? '+' : '') + r.toFixed(2) + '%'
})
const compareClass = computed(() => {
  const r = compareRate.value
  if (r === null) return ''
  const up = r >= 0
  const greenUp = !style.value.reverseColor
  return up === greenUp ? 'metric-up' : 'metric-down'
})
const compareArrow = computed(() => (compareRate.value !== null && compareRate.value < 0 ? ArrowDownBold : ArrowUpBold))

/** 指标卡命中阈值规则时着色 */
const metricRuleFormat = computed(() => evaluateCellFormat(rules.value, mainMetricCol.value, fieldSourceOf(mainMetricCol.value), metricRawValue.value))
const metricColor = computed(() => metricRuleFormat.value.color || 'var(--bi-ink)')
const metricTag = computed(() => metricRuleFormat.value.tag || null)

const extraMetrics = computed(() => {
  if (metricCols.value.length < 2) return []
  const row = rows.value[0] || {}
  return metricCols.value.slice(1, 4).map((code) => {
    const v = num(row[code])
    return { code, name: columnLabel(code), text: v === null ? '--' : formatMetricValue(v, { ...style.value, valueFormat: 'NONE' }) }
  })
})

/* ==================== 主题色 ==================== */
function readCssVar(name: string, fallback: string): string {
  if (!rootEl.value) return fallback
  return getComputedStyle(rootEl.value).getPropertyValue(name).trim() || fallback
}
function themeColors() {
  return {
    ink: readCssVar('--bi-ink', '#1e293b'),
    ink2: readCssVar('--bi-ink-2', '#43536e'),
    ink3: readCssVar('--bi-ink-3', '#7a89a1'),
    border: readCssVar('--bi-border', '#e2e8f2'),
    surface: readCssVar('--bi-surface', '#ffffff'),
    surface2: readCssVar('--bi-surface-2', '#f8fafd'),
    primary: readCssVar('--bi-primary', '#215dba'),
  }
}
function baseTooltip(trigger: 'axis' | 'item'): any {
  const t = themeColors()
  return {
    trigger,
    confine: true,
    backgroundColor: t.surface,
    borderColor: t.border,
    borderWidth: 1,
    padding: [8, 12],
    textStyle: { color: t.ink, fontSize: 12 },
    extraCssText: 'border-radius:8px;box-shadow:0 8px 24px -10px rgba(20,39,78,.28);',
    axisPointer: trigger === 'axis' ? { type: 'line', lineStyle: { color: t.border, width: 1 } } : undefined,
  }
}
function legendOption(show: boolean, position: string | undefined, colors = themeColors()): any {
  if (!show) return { show: false }
  const pos = position || 'top'
  const base: any = {
    show: true, type: 'scroll', icon: 'roundRect', itemWidth: 10, itemHeight: 10, itemGap: 14,
    textStyle: { color: colors.ink3, fontSize: 11 }, pageIconColor: colors.ink3, pageTextStyle: { color: colors.ink3 },
  }
  if (pos === 'bottom') return { ...base, bottom: 2, left: 'center' }
  if (pos === 'left') return { ...base, left: 4, top: 'middle', orient: 'vertical' }
  if (pos === 'right') return { ...base, right: 4, top: 'middle', orient: 'vertical' }
  return { ...base, top: 2, left: 'center' }
}
function gridOption(legendPos: string | undefined, hasLegend: boolean, extraBottom = 0, extraLeft = 0, extraRight = 0) {
  const top = hasLegend && (legendPos || 'top') === 'top' ? 34 : 14
  const bottom = (hasLegend && legendPos === 'bottom' ? 32 : 12) + extraBottom
  const left = (hasLegend && legendPos === 'left' ? 78 : 10) + extraLeft
  const right = (hasLegend && legendPos === 'right' ? 88 : 16) + extraRight
  return { left, right, top, bottom, containLabel: true }
}
function axisLabelOptions(cats: string[], rotateOverride?: number) {
  const t = themeColors()
  const tooLong = cats.some((c) => String(c).length > 7)
  const customRotate = style.value.axisRotate != null && style.value.axisRotate !== -1 ? style.value.axisRotate : undefined
  const rotate = rotateOverride ?? customRotate ?? style.value.xAxis?.rotate ?? (cats.length > 8 || tooLong ? 30 : 0)
  return {
    color: t.ink3, fontSize: 11, interval: 'auto' as const, rotate,
    formatter: (v: string) => (String(v).length > 10 ? String(v).slice(0, 9) + '…' : String(v)),
  }
}
function valueAxis() {
  const t = themeColors()
  if (style.value.showGrid === false) return { type: 'value' as const, axisLabel: { color: t.ink3, fontSize: 11, formatter: formatAxisNumber }, splitLine: { show: false } }
  return {
    type: 'value' as const,
    axisLabel: { color: t.ink3, fontSize: 11, formatter: formatAxisNumber },
    splitLine: { lineStyle: { color: t.border, type: 'dashed' as const } },
  }
}
function categoryAxis(cats: string[], rotateOverride?: number) {
  const t = themeColors()
  return {
    type: 'category' as const,
    data: cats,
    axisLine: { lineStyle: { color: t.border } },
    axisTick: { show: false },
    axisLabel: axisLabelOptions(cats, rotateOverride),
  }
}
function labelConfig(position = 'top') {
  if (!style.value.labelShow) return { show: false }
  return {
    show: true, position, fontSize: 11, color: themeColors().ink2, fontWeight: 500,
    formatter: (p: any) => formatValue(Array.isArray(p.value) ? p.value[p.value.length - 1] : p.value, style.value, Math.min(2, Number(style.value.decimalDigits ?? 2))),
  }
}

/* ==================== 图表 option ==================== */
function buildCartesian(kind: 'BAR' | 'BAR_H' | 'STACK_BAR' | 'LINE' | 'AREA' | 'COMBO'): echarts.EChartsOption {
  const colors = paletteColors(style.value)
  const t = themeColors()
  const x = xCol.value
  const mets = metricCols.value.length ? metricCols.value : ['']
  const s = seriesCol.value && seriesCol.value !== x ? seriesCol.value : ''
  const legendShow = style.value.legend?.show !== false && (!!s || mets.length > 1)
  const legendPos = style.value.legend?.position
  const horizontal = kind === 'BAR_H'
  const isLine = kind === 'LINE' || kind === 'AREA'
  const isStack = kind === 'STACK_BAR'
  const isCombo = kind === 'COMBO'

  const cats: string[] = []
  const seen = new Set<string>()
  for (const r of rows.value) {
    const k = String(r[x] ?? '')
    if (!seen.has(k)) { seen.add(k); cats.push(k) }
  }

  const series: any[] = []
  let seriesIndex = 0
  const pushSeries = (name: string, color: string, data: (number | null)[], opts: { line?: boolean; area?: boolean; stack?: boolean; yAxisIndex?: number; metricCode?: string } = {}) => {
    const useLine = opts.line ?? isLine
    const useArea = opts.area ?? (kind === 'AREA')
    const item: any = {
      name,
      type: useLine ? 'line' : 'bar',
      data,
      yAxisIndex: opts.yAxisIndex || 0,
      barMaxWidth: 30,
      barGap: '18%',
      stack: opts.stack || isStack ? 'total' : undefined,
      smooth: useLine ? 0.35 : undefined,
      symbol: useLine ? 'circle' : undefined,
      symbolSize: useLine ? 6 : undefined,
      showSymbol: useLine ? style.value.showSymbol !== false : undefined,
      lineStyle: useLine ? { width: 2.5, color } : undefined,
      emphasis: { focus: 'series' as const },
      itemStyle: useLine
        ? { color, borderWidth: useArea ? 0 : 2 }
        : {
            color: new echarts.graphic.LinearGradient(horizontal ? 0 : 0, horizontal ? 0 : 0, horizontal ? 1 : 0, horizontal ? 0 : 1, [
              { offset: 0, color: horizontal ? color + 'cc' : color },
              { offset: 1, color: horizontal ? color : color + '88' },
            ]),
            borderRadius: horizontal ? [0, 4, 4, 0] : [4, 4, 0, 0],
          },
      label: labelConfig(useLine ? 'top' : (horizontal ? 'right' : 'top')),
      areaStyle: useArea
        ? { opacity: 0.2, color: new echarts.graphic.LinearGradient(0, 0, 0, 1, [{ offset: 0, color }, { offset: 1, color: color + '00' }]) }
        : undefined,
    }
    if (opts.metricCode) applySeriesRules([item], opts.metricCode)
    series.push(item)
    seriesIndex++
  }

  if (s) {
    // 维度2 作为系列拆分；每个系列使用主指标
    const v = mets[0]
    const groups = new Map<string, Map<string, number | null>>()
    for (const r of rows.value) {
      const g = String(r[s] ?? '')
      if (!groups.has(g)) groups.set(g, new Map())
      groups.get(g)!.set(String(r[x] ?? ''), num(r[v]))
    }
    let gi = 0
    for (const [g, map] of groups) {
      const data = cats.map((c) => (map.has(c) ? map.get(c)! : null))
      const line = isCombo && gi === 1
      pushSeries(g, colors[gi % colors.length], data, { metricCode: v, line, yAxisIndex: isCombo && gi === 1 ? 1 : 0 })
      gi++
    }
  } else if (isCombo && mets.length > 1) {
    const [m1, m2] = mets
    const d1 = rows.value.map((r) => num(r[m1]))
    const d2 = rows.value.map((r) => num(r[m2]))
    if (d1.some((v) => v !== null)) pushSeries(columnLabel(m1), colors[0], d1, { metricCode: m1, line: false })
    if (d2.some((v) => v !== null)) pushSeries(columnLabel(m2), colors[1], d2, { metricCode: m2, line: true, yAxisIndex: 1 })
  } else {
    let mi = 0
    for (const m of mets) {
      const data = rows.value.map((r) => num(r[m]))
      if (!data.some((v) => v !== null)) continue
      pushSeries(columnLabel(m), colors[mi % colors.length], data, { metricCode: m })
      mi++
    }
  }

  const valueAxes: any[] = [valueAxis()]
  if (isCombo && mets.length > 1) {
    valueAxes.push({ ...valueAxis(), splitLine: { show: false }, axisLabel: { ...valueAxis().axisLabel, formatter: formatAxisNumber } })
  }
  const grid = gridOption(legendPos, legendShow, 0, 0, isCombo && mets.length > 1 ? 6 : 0)
  return {
    color: colors,
    animationDuration: 420,
    tooltip: {
      ...baseTooltip('axis'),
      valueFormatter: (v: unknown) => formatValue(v, style.value),
    },
    legend: legendOption(legendShow, legendPos, t),
    grid,
    xAxis: horizontal ? valueAxis() : categoryAxis(cats),
    yAxis: horizontal ? { ...categoryAxis(cats), inverse: true } : (valueAxes.length > 1 ? valueAxes : valueAxes[0]),
    series,
  }
}

function buildPie(): echarts.EChartsOption {
  const colors = paletteColors(style.value)
  const name = xCol.value || seriesCol.value
  const v = metricCols.value[0] || ''
  const data = rows.value.map((r) => ({ name: String(r[name] ?? ''), value: num(r[v]) ?? 0 }))
  const legendShow = style.value.legend?.show !== false
  const pos = style.value.legend?.position || 'bottom'
  const legendSpec = legendOption(legendShow, pos)
  return {
    color: colors,
    animationDuration: 420,
    tooltip: {
      ...baseTooltip('item'),
      formatter: (p: any) => `${p.marker}${p.name}<br/><b>${formatValue(p.value, style.value)}</b>&nbsp;&nbsp;${p.percent}%`,
    },
    legend: { ...legendSpec, ...(pos === 'bottom' || pos === 'top' ? {} : {}) },
    series: [
      {
        name: columnLabel(v) || displayTitle.value,
        type: 'pie',
        radius: ['52%', '76%'],
        center: legendShow && pos === 'bottom' ? ['50%', '44%'] : legendShow && pos === 'right' ? ['38%', '50%'] : legendShow && pos === 'left' ? ['62%', '50%'] : ['50%', '50%'],
        avoidLabelOverlap: true,
        padAngle: 2,
        itemStyle: { borderRadius: 5, borderColor: themeColors().surface, borderWidth: 2 },
        label: style.value.labelShow ? { formatter: '{b}\n{d}%', color: themeColors().ink2, fontSize: 11, lineHeight: 16 } : { show: false },
        labelLine: style.value.labelShow ? { length: 8, length2: 6, lineStyle: { color: themeColors().border } } : { show: false },
        emphasis: { scaleSize: 5, label: { show: true, fontWeight: 600 } },
        data,
      },
    ],
  }
}

function buildFunnel(): echarts.EChartsOption {
  const colors = paletteColors(style.value)
  const name = xCol.value || seriesCol.value
  const v = metricCols.value[0] || ''
  const data = rows.value
    .map((r) => ({ name: String(r[name] ?? ''), value: num(r[v]) ?? 0 }))
    .sort((a, b) => b.value - a.value)
  return {
    color: colors,
    animationDuration: 420,
    tooltip: { ...baseTooltip('item'), formatter: (p: any) => `${p.marker}${p.name}<br/><b>${formatValue(p.value, style.value)}</b>` },
    legend: legendOption(style.value.legend?.show !== false, style.value.legend?.position, themeColors()),
    series: [
      {
        type: 'funnel',
        left: '8%', right: '8%', top: style.value.legend?.show !== false ? 34 : 14, bottom: 12,
        minSize: '22%', gap: 3, sort: 'descending',
        label: { show: true, position: 'inside', color: '#fff', fontSize: 11, fontWeight: 600 },
        itemStyle: { borderColor: themeColors().surface, borderWidth: 1 },
        emphasis: { label: { fontSize: 12 } },
        data,
      },
    ],
  }
}

function buildRadar(): echarts.EChartsOption {
  const colors = paletteColors(style.value)
  const x = xCol.value
  const v = metricCols.value[0] || ''
  const data = rows.value.map((r) => num(r[x]) ?? 0)
  const maxVal = Math.max(...rows.value.map((r) => num(r[v]) ?? 0), 1)
  return {
    color: colors,
    tooltip: { ...baseTooltip('item') },
    radar: {
      indicator: rows.value.map((r) => ({ name: String(r[x] ?? ''), max: maxVal * 1.15 })),
      radius: '64%', center: ['50%', '52%'], splitNumber: 4,
      axisName: { color: themeColors().ink3, fontSize: 11 },
      splitLine: { lineStyle: { color: themeColors().border } },
      splitArea: { areaStyle: { color: ['transparent', themeColors().surface2] } },
      axisLine: { lineStyle: { color: themeColors().border } },
    },
    series: [
      {
        type: 'radar',
        data: [{ value: data, name: columnLabel(v), areaStyle: { opacity: 0.18 }, lineStyle: { width: 2 }, symbolSize: 4 }],
      },
    ],
  }
}

function buildScatter(): echarts.EChartsOption {
  const colors = paletteColors(style.value)
  const x = xCol.value
  const y = metricCols.value[0] || ''
  const s = seriesCol.value && seriesCol.value !== x ? seriesCol.value : ''
  const series: any[] = []
  if (s) {
    const groups = new Map<string, any[]>()
    for (const r of rows.value) {
      const key = String(r[s] ?? '')
      if (!groups.has(key)) groups.set(key, [])
      groups.get(key)!.push([num(r[x]), num(r[y]), String(r[s] ?? '')])
    }
    let i = 0
    for (const [key, data] of groups) series.push({ name: key, type: 'scatter', symbolSize: 9, data, itemStyle: { opacity: 0.85, color: colors[i++ % colors.length] } })
  } else {
    series.push({ type: 'scatter', symbolSize: 9, itemStyle: { opacity: 0.85 }, data: rows.value.map((r) => [num(r[x]), num(r[y])]) })
  }
  return {
    color: colors,
    tooltip: baseTooltip('item'),
    legend: legendOption(!!s && style.value.legend?.show !== false, style.value.legend?.position, themeColors()),
    grid: gridOption(style.value.legend?.position, !!s && style.value.legend?.show !== false),
    xAxis: { ...valueAxis(), name: x, nameTextStyle: { color: themeColors().ink3, fontSize: 11 } },
    yAxis: { ...valueAxis(), name: y, nameTextStyle: { color: themeColors().ink3, fontSize: 11 } },
    series,
  }
}

function buildHeatmap(): echarts.EChartsOption {
  const colors = paletteColors(style.value)
  const x = xCol.value
  const y = seriesCol.value || columns.value.find((c) => c !== x) || x
  const v = metricCols.value[0] || ''
  const xCats: string[] = []
  const yCats: string[] = []
  for (const r of rows.value) {
    const xv = String(r[x] ?? '')
    const yv = String(r[y] ?? '')
    if (!xCats.includes(xv)) xCats.push(xv)
    if (!yCats.includes(yv)) yCats.push(yv)
  }
  const data = rows.value.map((r) => [xCats.indexOf(String(r[x] ?? '')), yCats.indexOf(String(r[y] ?? '')), num(r[v]) ?? 0])
  const max = Math.max(...data.map((d) => d[2] as number), 1)
  return {
    tooltip: { ...baseTooltip('item'), position: 'top' },
    grid: { left: 10, right: 16, top: 14, bottom: 50, containLabel: true },
    xAxis: { type: 'category', data: xCats, axisLabel: axisLabelOptions(xCats), splitArea: { show: false }, axisTick: { show: false }, axisLine: { lineStyle: { color: themeColors().border } } },
    yAxis: { type: 'category', data: yCats, axisLabel: { color: themeColors().ink3, fontSize: 11 }, splitArea: { show: false }, axisTick: { show: false }, axisLine: { lineStyle: { color: themeColors().border } } },
    visualMap: {
      min: 0, max, calculable: true, orient: 'horizontal', left: 'center', bottom: 2,
      itemWidth: 10, itemHeight: 90, textGap: 6, formatter: (v: any) => formatAxisNumber(v),
      textStyle: { color: themeColors().ink3, fontSize: 10 },
      inRange: { color: [colors[0] + '14', colors[0] + '66', colors[0]] },
    },
    series: [{
      type: 'heatmap', data,
      itemStyle: { borderColor: themeColors().surface, borderWidth: 2, borderRadius: 3 },
      label: { show: !!style.value.labelShow, fontSize: 10, color: themeColors().ink2, formatter: (p: any) => formatValue(p.value?.[2], style.value) },
      emphasis: { itemStyle: { shadowBlur: 8, shadowColor: 'rgba(15,23,42,.25)' } },
    }],
  }
}

function buildGauge(): echarts.EChartsOption {
  const colors = paletteColors(style.value)
  const t = themeColors()
  const v = metricCols.value[0] || ''
  const val = num(rows.value[0]?.[v]) ?? num(rows.value[0]?.[style.value.valueColumn2 || '']) ?? 0
  const max = Math.max(...rows.value.map((r) => num(r[v]) ?? 0), 100)
  const detailFont = Math.max(14, Math.min(30, Math.floor((props.height || 260) * 0.12)))
  return {
    tooltip: baseTooltip('item'),
    series: [
      {
        type: 'gauge',
        max,
        startAngle: 215, endAngle: -35,
        radius: '88%', center: ['50%', '58%'],
        detail: { formatter: () => formatValue(val, style.value), fontSize: detailFont, fontWeight: 700, color: t.ink, offsetCenter: [0, '8%'] },
        title: { show: false },
        data: [{ value: val, name: columnLabel(v) }],
        axisLabel: { color: t.ink3, fontSize: 10, distance: 14 },
        axisTick: { show: false },
        splitLine: { length: 8, lineStyle: { color: t.surface, width: 2 } },
        axisLine: { lineStyle: { width: 12, color: [[1, t.border]] } },
        pointer: { show: false },
        progress: { show: true, width: 12, roundCap: true, itemStyle: { color: colors[0] } },
        anchor: { show: false },
      },
    ],
  }
}

function buildTreemap(): echarts.EChartsOption {
  const colors = paletteColors(style.value)
  const name = xCol.value || seriesCol.value
  const v = metricCols.value[0] || ''
  const data = rows.value.map((r) => ({ name: String(r[name] ?? ''), value: num(r[v]) ?? 0 }))
  return {
    color: colors,
    tooltip: { ...baseTooltip('item'), formatter: (p: any) => `${p.name}<br/><b>${formatValue(p.value, style.value)}</b>` },
    series: [
      {
        type: 'treemap', data, breadcrumb: { show: false }, roam: false, nodeClick: false,
        itemStyle: { borderColor: themeColors().surface, borderWidth: 2, gapWidth: 2, borderRadius: 5 },
        label: { show: true, fontSize: 11, color: '#fff', fontWeight: 500, overflow: 'truncate', width: 80 },
      },
    ],
  }
}

function buildBoxplot(): echarts.EChartsOption {
  const cols = numericColumns()
  const data = cols.map((c) => {
    const vals = rows.value.map((r) => num(r[c])).filter((n): n is number => n !== null).sort((a, b) => a - b)
    return boxSummary(vals)
  })
  return {
    color: paletteColors(style.value),
    tooltip: baseTooltip('item'),
    grid: gridOption(undefined, false),
    xAxis: { ...categoryAxis(cols.map(columnLabel)), axisLabel: axisLabelOptions(cols.map(columnLabel)) },
    yAxis: valueAxis(),
    series: [{ type: 'boxplot', data, itemStyle: { borderWidth: 1.5 }, boxWidth: ['20%', '46%'] }],
  }
}
function boxSummary(arr: number[]): number[] {
  if (!arr.length) return [0, 0, 0, 0, 0]
  const q = (p: number) => {
    const idx = (arr.length - 1) * p
    const lo = Math.floor(idx)
    const hi = Math.ceil(idx)
    return arr[lo] + (arr[hi] - arr[lo]) * (idx - lo)
  }
  return [arr[0], q(0.25), q(0.5), q(0.75), arr[arr.length - 1]]
}

const mapCache: Record<string, boolean> = {}
async function buildMap(): Promise<echarts.EChartsOption | null> {
  try {
    const mapName = (props.item.config ? safeJson(props.item.config).mapName : '') || 'china'
    if (!mapCache[mapName]) {
      const geo = await fetchMapGeo(mapName)
      if (!geo) return null
      echarts.registerMap(mapName, geo)
      mapCache[mapName] = true
    }
    const name = xCol.value || seriesCol.value
    const v = metricCols.value[0] || ''
    const data = rows.value.map((r) => ({ name: String(r[name] ?? ''), value: num(r[v]) ?? 0 }))
    const colors = paletteColors(style.value)
    return {
      tooltip: { ...baseTooltip('item'), formatter: (p: any) => `${p.name}<br/><b>${formatValue(p.value, style.value)}</b>` },
      visualMap: {
        min: 0, max: Math.max(...data.map((d) => d.value), 1), left: 8, bottom: 8, calculable: true,
        itemWidth: 10, itemHeight: 90, textStyle: { color: themeColors().ink3, fontSize: 11 },
        inRange: { color: [colors[0] + '22', colors[0] + '88', colors[0]] },
      },
      series: [{
        type: 'map', map: mapName, roam: true,
        label: { show: false }, itemStyle: { borderColor: themeColors().surface, borderWidth: 1 },
        emphasis: { label: { show: true, fontSize: 10 }, itemStyle: { areaColor: colors[2] } },
        data,
      }],
    }
  } catch {
    return null
  }
}
async function fetchMapGeo(name: string): Promise<any | null> {
  const adcodeMap: Record<string, string> = { china: '100000_full', 中国: '100000_full', 世界: 'world' }
  const code = adcodeMap[name] || name
  // 优先加载随前端发布的离线 GeoJSON（内网可用），缺失时再回退阿里云 DataV
  try {
    const local = await fetch(`/geo/${encodeURIComponent(code)}.json`)
    if (local.ok) return await local.json()
  } catch { /* 本地资源不可用时回退远程 */ }
  const resp = await fetch(`https://geo.datav.aliyun.com/areas_v3/bound/${code}.json`)
  if (!resp.ok) return null
  return resp.json()
}

/* ==================== 渲染 ==================== */
async function render() {
  if (chartType.value === 'TABLE') return
  if (chartType.value === 'NUMBER') { void renderSpark(); return }
  await nextTick()
  if (!chartEl.value) return
  if (!chart) chart = echarts.init(chartEl.value)
  let option: echarts.EChartsOption | null = null
  switch (chartType.value) {
    case 'BAR': option = buildCartesian('BAR'); break
    case 'BAR_H': option = buildCartesian('BAR_H'); break
    case 'STACK_BAR': option = buildCartesian('STACK_BAR'); break
    case 'LINE': option = buildCartesian('LINE'); break
    case 'AREA': option = buildCartesian('AREA'); break
    case 'COMBO': option = buildCartesian('COMBO'); break
    case 'PIE': option = buildPie(); break
    case 'FUNNEL': option = buildFunnel(); break
    case 'RADAR': option = buildRadar(); break
    case 'SCATTER': option = buildScatter(); break
    case 'HEATMAP': option = buildHeatmap(); break
    case 'GAUGE': option = buildGauge(); break
    case 'TREEMAP': option = buildTreemap(); break
    case 'BOXPLOT': option = buildBoxplot(); break
    case 'MAP': option = await buildMap(); break
    default: option = buildCartesian('BAR')
  }
  if (option) {
    chart.setOption(option, true)
  } else {
    chart.clear()
  }
  chart.off('click')
  chart.on('click', (params: any) => {
    const p = params as any
    const value = p?.name ?? (Array.isArray(p?.value) ? p.value[0] : p?.value)
    if (value == null || value === '') return
    const cate = ['PIE', 'TREEMAP', 'FUNNEL', 'RADAR'].includes(chartType.value)
    const column = cate ? (xCol.value || seriesCol.value) : xCol.value
    emit('drill', { column, value: String(value) })
  })
}

function resize() {
  chart?.resize()
  sparkChart?.resize()
}

async function renderSpark() {
  await nextTick()
  if (!spark.value || !sparkEl.value) {
    sparkChart?.dispose()
    sparkChart = null
    return
  }
  const col = style.value.sparkColumn || mainMetricCol.value
  const data = orderedRows.value.map((r) => num(r[col])).filter((n): n is number => n !== null)
  if (!sparkChart) sparkChart = echarts.init(sparkEl.value)
  if (!data.length) { sparkChart.clear(); return }
  const up = data[data.length - 1] >= data[0]
  const color = (up !== !!style.value.reverseColor) ? '#3aa88a' : '#d96b78'
  sparkChart.setOption({
    grid: { left: 0, right: 0, top: 3, bottom: 2 },
    xAxis: { type: 'category', show: false, boundaryGap: false, data: data.map((_, i) => i) },
    yAxis: { type: 'value', show: false, min: 'dataMin', max: 'dataMax' },
    tooltip: { ...baseTooltip('axis'), formatter: (p: any) => `${displayTitle.value}<br/><b>${formatValue(p[0]?.value, style.value)}</b>` },
    series: [{
      type: 'line', data, smooth: true, showSymbol: false, lineStyle: { width: 2, color },
      areaStyle: { opacity: 0.18, color: new echarts.graphic.LinearGradient(0, 0, 0, 1, [{ offset: 0, color }, { offset: 1, color: color + '00' }]) },
    }],
  }, true)
}

watch(
  () => [props.result, props.item, props.theme, props.error, props.loading],
  () => { void render() },
  { deep: true },
)

/** 导出当前图表为 PNG（dataURL），供查看页导出图片使用 */
function getImageDataURL(): string | null {
  if (!chart) return null
  try {
    const rawBg = chartEl.value ? getComputedStyle(chartEl.value).backgroundColor : ''
    const bg = rawBg && rawBg !== 'rgba(0, 0, 0, 0)' && rawBg !== 'transparent' ? rawBg : '#ffffff'
    return chart.getDataURL({ type: 'png', pixelRatio: 2, backgroundColor: bg })
  } catch {
    return null
  }
}
defineExpose({ getImageDataURL })

onMounted(() => {
  void render()
  window.addEventListener('resize', resize)
  ro = rootEl.value ? new ResizeObserver(resize) : null
  if (ro) ro.observe(rootEl.value!)
})

onBeforeUnmount(() => {
  window.removeEventListener('resize', resize)
  ro?.disconnect(); ro = null
  chart?.dispose(); chart = null
  sparkChart?.dispose(); sparkChart = null
})
</script>

<style scoped>
.chart-renderer {
  width: 100%; height: 100%; position: relative;
  display: flex; flex-direction: column;
  padding: 12px 14px 10px;
  color: var(--bi-ink, #1e293b);
  min-height: 0;
}

/* ---------- 标题 ---------- */
.cr-head {
  display: flex; align-items: flex-start; justify-content: space-between; gap: 8px;
  flex-shrink: 0; padding: 0 2px 10px;
}
.cr-head.align-center { justify-content: center; text-align: center; }
.cr-head.align-right { text-align: right; }
.cr-head-text { display: flex; flex-direction: column; gap: 2px; min-width: 0; }
.cr-title {
  font-weight: 650; letter-spacing: -0.1px; color: var(--bi-ink, #1e293b);
  overflow: hidden; text-overflow: ellipsis; white-space: nowrap; line-height: 1.35;
}
.cr-subtitle { font-size: 11.5px; color: var(--bi-ink-3, #7a89a1); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }

.chart-body { flex: 1; min-height: 0; position: relative; }
.chart-box { width: 100%; height: 100%; animation: cr-fade .28s ease both; }
@keyframes cr-fade { from { opacity: 0; transform: translateY(3px); } to { opacity: 1; transform: translateY(0); } }

/* ---------- 状态 ---------- */
.cr-state {
  height: 100%; display: flex; flex-direction: column; align-items: center; justify-content: center;
  gap: 6px; text-align: center; padding: 14px; color: var(--bi-ink-3, #7a89a1); font-size: 12px;
}
.cr-state-icon {
  width: 42px; height: 42px; border-radius: 12px; display: flex; align-items: center; justify-content: center;
  background: var(--bi-danger-soft, #fcecef); color: var(--bi-danger, #ab3741); margin-bottom: 2px;
}
.cr-state-icon.soft { background: var(--bi-surface-3, #eef3fa); color: var(--bi-ink-3, #7a89a1); }
.cr-state-title { font-size: 13px; font-weight: 600; color: var(--bi-ink-2, #43536e); }
.cr-state-desc { font-size: 11.5px; color: var(--bi-ink-3, #7a89a1); max-width: 92%; overflow: hidden; text-overflow: ellipsis; display: -webkit-box; -webkit-line-clamp: 3; -webkit-box-orient: vertical; }
.cr-state-actions { display: flex; gap: 8px; margin-top: 4px; }

.cr-skeleton { display: flex; align-items: flex-end; gap: 8px; height: 56px; margin-bottom: 6px; }
.cr-skeleton i {
  display: block; width: 12px; border-radius: 4px 4px 2px 2px;
  background: linear-gradient(90deg, var(--bi-surface-3, #eef3fa), var(--bi-border, #e2e8f2), var(--bi-surface-3, #eef3fa));
  background-size: 200% 100%; animation: cr-shimmer 1.3s ease infinite;
}
@keyframes cr-shimmer { 0% { background-position: 200% 0; } 100% { background-position: -200% 0; } }

/* ---------- 表格 ---------- */
.table-wrap { height: 100%; display: flex; flex-direction: column; overflow: hidden; border: 1px solid var(--bi-border, #e2e8f2); border-radius: 9px; background: var(--bi-surface, #fff); position: relative; }
.cr-table-scroll { flex: 1; min-height: 0; overflow: auto; position: relative; }
.cr-table { width: 100%; border-collapse: separate; border-spacing: 0; font-size: 12.5px; }
.cr-table thead th {
  position: sticky; top: 0; z-index: 2; text-align: left; font-weight: 600; font-size: 11.5px;
  color: var(--bi-ink-3, #7a89a1); background: var(--bi-surface-2, #f8fafd);
  padding: 9px 12px; border-bottom: 1px solid var(--bi-border, #e2e8f2); white-space: nowrap;
}
.cr-table th.num, .cr-table td.num { text-align: right; }
.th-inner { display: inline-flex; align-items: center; gap: 5px; }
.src-dot { display: inline-flex; align-items: center; justify-content: center; width: 15px; height: 15px; border-radius: 4px; font-size: 9px; font-weight: 700; }
.src-dot.public { background: var(--bi-purple-soft, #f0ebff); color: var(--bi-purple, #6a45c2); }
.cr-table tbody td {
  padding: 9px 12px; border-bottom: 1px solid var(--bi-border, #e2e8f2); color: var(--bi-ink-2, #43536e);
  position: relative; white-space: nowrap; font-variant-numeric: tabular-nums;
}
.cr-table tbody tr:last-child td { border-bottom: none; }
.cr-table tbody tr:nth-child(even) td { background-color: color-mix(in srgb, var(--bi-surface-2, #f8fafd) 70%, transparent); }
.cr-table tbody tr:hover td { background-color: var(--bi-primary-soft, #e7f0ff); }
.cr-cell-content { position: relative; z-index: 1; display: inline-flex; align-items: center; gap: 5px; }
.cr-cell-icon { font-size: 10px; line-height: 1; }
.cr-databar {
  position: absolute; left: 0; top: 3px; bottom: 3px; border-radius: 4px; opacity: 0.16; pointer-events: none;
}
.cr-link { color: var(--bi-primary, #215dba); font-weight: 550; text-decoration: none; }
.cr-link:hover { text-decoration: underline; }
.cr-cell-tag { display: inline-block; padding: 1px 8px; border-radius: 5px; border: 1px solid transparent; font-size: 11.5px; font-weight: 600; }
.table-foot {
  flex-shrink: 0; padding: 5px 12px; text-align: right; font-size: 11px;
  color: var(--bi-ink-3, #7a89a1); background: var(--bi-surface-2, #f8fafd); border-top: 1px solid var(--bi-border, #e2e8f2);
}

/* ---------- 指标卡 ---------- */
.metric-card { height: 100%; display: flex; flex-direction: column; justify-content: center; padding: 6px 6px 4px; overflow: hidden; position: relative; }
.metric-card::before {
  content: ''; position: absolute; right: -30px; top: -40px; width: 120px; height: 120px; border-radius: 50%;
  background: radial-gradient(circle, var(--bi-primary-soft, #e7f0ff) 0%, transparent 70%);
  opacity: .85; pointer-events: none;
}
.metric-card > * { position: relative; z-index: 1; }
.metric-top { display: flex; align-items: center; gap: 8px; margin-bottom: 6px; }
.metric-name { font-size: 12.5px; font-weight: 550; color: var(--bi-ink-2, #43536e); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; display: inline-flex; align-items: center; gap: 6px; }
.metric-name::before { content: ''; width: 6px; height: 6px; border-radius: 2px; background: var(--bi-primary, #215dba); opacity: .7; flex: none; }
.metric-subtitle { font-size: 11px; color: var(--bi-ink-3, #7a89a1); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.metric-value-row { display: flex; align-items: baseline; gap: 5px; line-height: 1; }
.metric-value {
  font-size: clamp(26px, 2.4vw, 38px); font-weight: 700; color: var(--bi-ink, #1e293b);
  letter-spacing: -0.6px; font-variant-numeric: tabular-nums; line-height: 1.12; overflow-wrap: anywhere;
}
.metric-value.is-small { font-size: clamp(20px, 1.9vw, 28px); }
.metric-unit { font-size: 12.5px; color: var(--bi-ink-3, #7a89a1); font-weight: 500; }
.metric-foot { display: flex; align-items: center; flex-wrap: wrap; gap: 6px 8px; margin-top: 8px; font-size: 11.5px; min-height: 18px; }
.metric-delta {
  display: inline-flex; align-items: center; gap: 2px; padding: 1px 6px; border-radius: 5px;
  font-weight: 650; font-variant-numeric: tabular-nums;
}
.metric-delta.metric-up { color: var(--bi-success, #14724f); background: var(--bi-success-soft, #e7f6ee); }
.metric-delta.metric-down { color: var(--bi-danger, #ab3741); background: var(--bi-danger-soft, #fcecef); }
.metric-compare-label { color: var(--bi-ink-3, #7a89a1); }
.metric-tag { padding: 1px 7px; border-radius: 5px; font-size: 11px; font-weight: 600; border: 1px solid transparent; }
.metric-extra { display: inline-flex; align-items: baseline; gap: 4px; color: var(--bi-ink-3, #7a89a1); }
.metric-extra i { font-style: normal; }
.metric-extra b { color: var(--bi-ink-2, #43536e); font-weight: 600; font-variant-numeric: tabular-nums; }
.metric-spark { height: 32px; margin-top: 6px; width: 100%; }
</style>