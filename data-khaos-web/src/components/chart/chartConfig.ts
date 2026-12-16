import type { ChartType, VisualDashboardItem } from '@/types'

/* ==================== 调色板 ==================== */
export interface BiPalette {
  key: string
  label: string
  desc: string
  colors: string[]
}

export const BI_PALETTES: BiPalette[] = [
  { key: 'default', label: '雾蓝', desc: '默认 · 均衡易读', colors: ['#3b73c9', '#3aa88a', '#e0a43a', '#8b6fd1', '#d96b78', '#4ea7c9', '#5c7fa8', '#8fb552'] },
  { key: 'business', label: '商务蓝', desc: '正式 · 汇报场景', colors: ['#1f5fa8', '#3d8bd9', '#6fb3e8', '#9cc9ee', '#2f7d8f', '#63b0a2', '#c8973a', '#8c9db5'] },
  { key: 'tech', label: '科技紫', desc: '大屏 · 现代感', colors: ['#4f46e5', '#7c5cf0', '#a78bfa', '#38bdf8', '#22d3ee', '#6366f1', '#c084fc', '#0ea5e9'] },
  { key: 'warm', label: '暖阳橙', desc: '营销 · 温暖', colors: ['#c2571a', '#e07a2e', '#eea23c', '#f2c14e', '#d9564e', '#b3446c', '#8a5a44', '#d9a441'] },
  { key: 'fresh', label: '清新绿', desc: '运营 · 轻盈', colors: ['#1f8a70', '#3aa88a', '#67c2a2', '#9ad3b8', '#2c86b7', '#5aa9d6', '#8fc76a', '#c3d97e'] },
  { key: 'graphite', label: '石墨灰', desc: '克制 · 黑白打印', colors: ['#2f3b4c', '#4d5d73', '#71829a', '#98a7bc', '#334e68', '#627d98', '#829ab1', '#bcccdc'] },
]

export function paletteColors(style?: ChartStyleConfig | null): string[] {
  if (style?.palette && style.palette.length) return style.palette
  const key = style?.colorTheme || 'default'
  return (BI_PALETTES.find((p) => p.key === key) || BI_PALETTES[0]).colors
}

/* ==================== 条件格式 ==================== */
export type ConditionalType = 'THRESHOLD' | 'COLOR_SCALE' | 'DATA_BAR' | 'ICON_SET' | 'TEXT_TAG'
export type ConditionalSource = 'ALL' | 'PUBLIC' | 'PRIVATE'
export type ConditionalOperator = 'GT' | 'GTE' | 'LT' | 'LTE' | 'EQ' | 'NE' | 'BETWEEN'

export interface ConditionalFormatRule {
  id: string
  name?: string
  type: ConditionalType
  fieldCode?: string
  /** 规则绑定来源：公共池 / 数据集私有 / 全部 */
  source?: ConditionalSource
  operator?: ConditionalOperator
  value?: number
  value2?: number
  color?: string
  color2?: string
  text?: string
  icon?: 'UP' | 'DOWN' | 'FLAG' | 'STAR'
  enabled?: boolean
}

export const CONDITIONAL_TYPE_LABELS: Record<ConditionalType, string> = {
  THRESHOLD: '阈值着色',
  COLOR_SCALE: '色阶',
  DATA_BAR: '数据条',
  ICON_SET: '图标集',
  TEXT_TAG: '文本标注',
}

export const CONDITIONAL_OP_LABELS: Record<ConditionalOperator, string> = {
  GT: '>',
  GTE: '≥',
  LT: '<',
  LTE: '≤',
  EQ: '=',
  NE: '≠',
  BETWEEN: '介于',
}

export function matchCondition(rule: ConditionalFormatRule, val: number): boolean {
  const a = Number(rule.value)
  if (rule.operator === 'BETWEEN') {
    const b = Number(rule.value2)
    if (isNaN(a) || isNaN(b)) return false
    return val >= Math.min(a, b) && val <= Math.max(a, b)
  }
  if (isNaN(a)) return true
  switch (rule.operator || 'GT') {
    case 'GTE': return val >= a
    case 'LT': return val < a
    case 'LTE': return val <= a
    case 'EQ': return val === a
    case 'NE': return val !== a
    default: return val > a
  }
}

export interface CellFormat {
  color?: string
  background?: string
  bar?: { ratio: number; color: string }
  icon?: { glyph: string; color: string }
  tag?: { text: string; color: string }
}

const ICON_GLYPH: Record<string, string> = { UP: '▲', DOWN: '▼', FLAG: '⚑', STAR: '★' }

function hexToRgb(hex: string): [number, number, number] | null {
  const h = hex.replace('#', '')
  if (h.length !== 6) return null
  const n = parseInt(h, 16)
  if (isNaN(n)) return null
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255]
}

export function mixHex(a: string, b: string, t: number): string {
  const ca = hexToRgb(a)
  const cb = hexToRgb(b)
  if (!ca || !cb) return a
  const k = Math.max(0, Math.min(1, t))
  const c = ca.map((v, i) => Math.round(v + (cb[i] - v) * k))
  return `rgb(${c[0]}, ${c[1]}, ${c[2]})`
}

/**
 * 计算单元格/数值命中的条件格式。
 * 只应用字段来源（公共/私有）与规则绑定来源一致的规则，互不覆盖。
 */
export function evaluateCellFormat(
  rules: ConditionalFormatRule[] | undefined,
  fieldCode: string | undefined,
  source: 'PUBLIC' | 'PRIVATE',
  value: unknown,
  bounds?: { min: number; max: number },
): CellFormat {
  const out: CellFormat = {}
  const num = Number(value)
  if (!rules?.length || value == null || value === '' || isNaN(num)) return out
  for (const rule of rules) {
    if (rule.enabled === false) continue
    if (rule.fieldCode && fieldCode && rule.fieldCode !== fieldCode) continue
    const rs = rule.source || 'ALL'
    if (rs !== 'ALL' && rs !== source) continue
    switch (rule.type) {
      case 'THRESHOLD':
        if (matchCondition(rule, num)) out.color = rule.color || '#3b73c9'
        break
      case 'TEXT_TAG':
        if (matchCondition(rule, num)) out.tag = { text: rule.text || '达标', color: rule.color || '#14724f' }
        break
      case 'ICON_SET':
        if (matchCondition(rule, num)) out.icon = { glyph: ICON_GLYPH[rule.icon || 'UP'] || '▲', color: rule.color || '#14724f' }
        break
      case 'DATA_BAR': {
        const min = bounds?.min ?? 0
        const max = bounds?.max ?? 1
        const ratio = max === min ? 0 : Math.max(0.04, Math.min(1, (num - min) / (max - min)))
        out.bar = { ratio, color: rule.color || '#3b73c9' }
        break
      }
      case 'COLOR_SCALE': {
        const min = bounds?.min ?? 0
        const max = bounds?.max ?? 1
        const t = max === min ? 0.5 : Math.max(0, Math.min(1, (num - min) / (max - min)))
        out.background = mixHex(rule.color || '#e7f0ff', rule.color2 || '#215dba', t)
        break
      }
    }
  }
  return out
}

/* ==================== 样式配置 ==================== */
export interface ChartStyleConfig {
  title?: { show?: boolean; text?: string; align?: 'left' | 'center' | 'right'; fontSize?: number; subtitle?: string; color?: string }
  legend?: { show?: boolean; position?: 'top' | 'bottom' | 'left' | 'right' }
  colorTheme?: string
  palette?: string[]
  labelShow?: boolean
  labelPosition?: string
  valueFormat?: 'NONE' | 'WAN' | 'YI' | 'PERCENT'
  decimalDigits?: number
  thousand?: boolean
  showGrid?: boolean
  axisRotate?: number
  xAxis?: { show?: boolean; rotate?: number; name?: string }
  yAxis?: { show?: boolean; name?: string }
  bgColor?: string
  borderRadius?: number
  borderWidth?: number
  borderColor?: string
  conditionalFormats?: ConditionalFormatRule[]
  pageSize?: number
  // 指标卡
  metricName?: string
  metricSubtitle?: string
  unit?: string
  metricMode?: 'basic' | 'compare'
  compareMode?: 'prev' | 'ref'
  compareLabel?: string
  reverseColor?: boolean
  spark?: boolean
  sparkColumn?: string
  // 兼容旧配置字段
  showLegend?: boolean
  legendPosition?: string
  showLabel?: boolean
  decimals?: number
  /** 图表类型扩展选项 */
  barMode?: 'group' | 'stack'
  showSymbol?: boolean
  [key: string]: any
}

export function parseStyle(raw?: string | null): ChartStyleConfig {
  if (!raw) return {}
  try {
    const cfg = JSON.parse(raw)
    if (!cfg || typeof cfg !== 'object') return {}
    const s: ChartStyleConfig = { ...cfg }
    s.title = { show: true, align: 'left', fontSize: 14, ...(cfg.title || {}) }
    if (!cfg.legend && (cfg.showLegend != null || cfg.legendPosition)) {
      s.legend = { show: cfg.showLegend !== false, position: (cfg.legendPosition as any) || 'top' }
    } else {
      s.legend = { show: true, position: 'top', ...(cfg.legend || {}) }
    }
    if (s.labelShow == null && cfg.showLabel != null) s.labelShow = cfg.showLabel
    if (s.decimalDigits == null && cfg.decimals != null) s.decimalDigits = cfg.decimals
    if (s.axisRotate == null && cfg.axisRotate != null) s.axisRotate = cfg.axisRotate
    if (!s.colorTheme) s.colorTheme = 'default'
    if (!s.valueFormat) s.valueFormat = 'NONE'
    s.decimalDigits = Number(s.decimalDigits ?? 2)
    s.thousand = s.thousand !== false
    s.showGrid = s.showGrid !== false
    return s
  } catch {
    return {}
  }
}

export function parseDataConfig(item?: VisualDashboardItem | null): Record<string, any> {
  if (!item?.dataConfig) return {}
  try {
    const v = JSON.parse(item.dataConfig)
    return v && typeof v === 'object' ? v : {}
  } catch {
    return {}
  }
}

/** 是否数据集聚合模式（兼容早期没有 mode 字段、仅有 datasetId 的配置） */
export function isDatasetConfig(dc: Record<string, any> | null | undefined): boolean {
  if (!dc || typeof dc !== 'object') return false
  return dc.mode === 'DATASET' || ((!dc.mode || dc.mode === 'dataset') && !!dc.datasetId)
}

export function isDatasetItem(item?: VisualDashboardItem | null): boolean {
  return isDatasetConfig(parseDataConfig(item))
}

/** 读取字段来源（公共池 / 数据集私有） */
export function fieldSource(dataConfig: Record<string, any> | null | undefined, fieldCode?: string): 'PUBLIC' | 'PRIVATE' {
  if (!dataConfig || !fieldCode) return 'PRIVATE'
  const list = [...(dataConfig.dimensions || []), ...(dataConfig.metrics || [])]
  const hit = list.find((f: any) => f.fieldCode === fieldCode)
  return hit?.source === 'PUBLIC' ? 'PUBLIC' : 'PRIVATE'
}

/** 读取组件内所有带来源的字段 */
export function listFieldsWithSource(dataConfig: Record<string, any> | null | undefined): { fieldCode: string; fieldName: string; kind: 'DIMENSION' | 'METRIC'; source: 'PUBLIC' | 'PRIVATE' }[] {
  if (!dataConfig) return []
  const out: { fieldCode: string; fieldName: string; kind: 'DIMENSION' | 'METRIC'; source: 'PUBLIC' | 'PRIVATE' }[] = []
  for (const d of dataConfig.dimensions || []) {
    if (d?.fieldCode) out.push({ fieldCode: d.fieldCode, fieldName: d.fieldName || d.alias || d.fieldCode, kind: 'DIMENSION', source: d.source === 'PUBLIC' ? 'PUBLIC' : 'PRIVATE' })
  }
  for (const m of dataConfig.metrics || []) {
    if (m?.fieldCode) out.push({ fieldCode: m.fieldCode, fieldName: m.fieldName || m.alias || m.fieldCode, kind: 'METRIC', source: m.source === 'PUBLIC' ? 'PUBLIC' : 'PRIVATE' })
  }
  return out
}

/* ==================== 数值格式化 ==================== */
function withThousands(text: string): string {
  const [int, frac] = text.split('.')
  return int.replace(/\B(?=(\d{3})+(?!\d))/g, ',') + (frac !== undefined ? '.' + frac : '')
}

/** 完整数值格式（KPI / 标签 / tooltip 使用） */
export function formatValue(value: unknown, style?: ChartStyleConfig | null, decimalsOverride?: number): string {
  if (value == null || value === '') return '-'
  const n = Number(value)
  if (isNaN(n)) return String(value)
  const decimals = decimalsOverride ?? Number(style?.decimalDigits ?? 2)
  const fmt = style?.valueFormat || 'NONE'
  let v = n
  let suffix = ''
  if (fmt === 'WAN') { v = n / 10000; suffix = '万' }
  else if (fmt === 'YI') { v = n / 100000000; suffix = '亿' }
  else if (fmt === 'PERCENT') { v = n * 100; suffix = '%' }
  let text = v.toFixed(Math.max(0, Math.min(6, decimals)))
  if (text.includes('.')) text = text.replace(/\.?0+$/, '')
  if (style?.thousand !== false) text = withThousands(text)
  return text + suffix
}

/** 指标卡等大数字：未配置格式时自动折叠为 万 / 亿，避免撑破卡片 */
export function formatMetricValue(value: number, style?: ChartStyleConfig | null): string {
  const decimals = Number(style?.decimalDigits ?? 2)
  const fmt = style?.valueFormat || 'NONE'
  if (fmt !== 'NONE') return formatValue(value, style, decimals)
  const abs = Math.abs(value)
  if (abs >= 100000000) return formatValue(value / 100000000, { ...style, valueFormat: 'NONE' }, 2) + '亿'
  if (abs >= 1000000) return formatValue(value / 10000, { ...style, valueFormat: 'NONE' }, 1) + '万'
  return formatValue(value, style, decimals)
}

/** 坐标轴刻度：自动折叠万 / 亿 */
export function formatAxisNumber(v: unknown): string {
  const n = Number(v)
  if (isNaN(n)) return String(v ?? '')
  const abs = Math.abs(n)
  if (abs >= 100000000) return (n / 100000000).toFixed(abs % 100000000 === 0 ? 0 : 1) + '亿'
  if (abs >= 10000) return (n / 10000).toFixed(abs % 10000 === 0 ? 0 : 1) + '万'
  if (abs >= 1000) return withThousands(n.toFixed(0))
  return String(Number(n.toFixed(2)))
}

/* ==================== 图表类型清单 ==================== */
export interface ChartTypeMeta {
  type: ChartType
  label: string
  /** Element Plus 图标名称（由调用方按名称解析） */
  icon: string
  group: '基础' | '趋势' | '占比' | '高级' | '表格'
}

export const CHART_TYPE_LIST: ChartTypeMeta[] = [
  { type: 'NUMBER', label: '指标卡', icon: 'Odometer', group: '基础' },
  { type: 'TABLE', label: '明细表', icon: 'Tickets', group: '基础' },
  { type: 'BAR', label: '柱状图', icon: 'Histogram', group: '基础' },
  { type: 'BAR_H', label: '条形图', icon: 'Operation', group: '基础' },
  { type: 'STACK_BAR', label: '堆叠柱', icon: 'Histogram', group: '基础' },
  { type: 'LINE', label: '折线图', icon: 'DataLine', group: '趋势' },
  { type: 'AREA', label: '面积图', icon: 'TrendCharts', group: '趋势' },
  { type: 'COMBO', label: '组合图', icon: 'DataAnalysis', group: '趋势' },
  { type: 'PIE', label: '饼/环图', icon: 'PieChart', group: '占比' },
  { type: 'FUNNEL', label: '漏斗图', icon: 'Filter', group: '占比' },
  { type: 'GAUGE', label: '仪表盘', icon: 'Odometer', group: '高级' },
  { type: 'RADAR', label: '雷达图', icon: 'Aim', group: '高级' },
  { type: 'SCATTER', label: '散点图', icon: 'Grid', group: '高级' },
  { type: 'HEATMAP', label: '热力图', icon: 'Grid', group: '高级' },
  { type: 'TREEMAP', label: '矩形树图', icon: 'Grid', group: '高级' },
  { type: 'BOXPLOT', label: '箱型图', icon: 'Histogram', group: '高级' },
  { type: 'MAP', label: '地图', icon: 'Location', group: '高级' },
]

export function chartTypeLabel(type?: string): string {
  return CHART_TYPE_LIST.find((c) => c.type === type)?.label || '组件'
}

/** 生成兼容旧版 styleConfig 的默认值 */
export function defaultStyleConfig(): ChartStyleConfig {
  return {
    title: { show: true, text: '', align: 'left', fontSize: 14 },
    legend: { show: true, position: 'top' },
    colorTheme: 'default',
    labelShow: false,
    valueFormat: 'NONE',
    decimalDigits: 2,
    thousand: true,
    showGrid: true,
    conditionalFormats: [],
  }
}

/** 组装数据集聚合查询请求：兼容旧配置的 sorts({field,order}) / filters({field,op,value}) 写法 */
export function buildDatasetQuery(dc: Record<string, any>, extraFilters: { fieldCode: string; operator: string; values: string[] }[] = []) {
  const dimensions = (dc.dimensions || [])
    .filter((d: any) => d && d.fieldCode)
    .map((d: any) => ({ fieldCode: d.fieldCode, sort: d.sort || undefined }))
  const metrics = (dc.metrics || [])
    .filter((m: any) => m && m.fieldCode)
    .map((m: any) => ({ fieldCode: m.fieldCode, aggType: m.aggType || 'SUM' }))
  const filters = [...(dc.filters || []), ...extraFilters]
    .map((f: any) => {
      if (!f) return null
      const code = f.fieldCode || f.field
      if (!code) return null
      let values: string[] = Array.isArray(f.values) ? f.values.map((v: any) => String(v)) : []
      if (!values.length && f.value != null && f.value !== '') values = [String(f.value)]
      return { fieldCode: code, operator: String(f.operator || f.op || 'EQ').toUpperCase(), values: values.filter((v) => v !== '') }
    })
    .filter((f): f is { fieldCode: string; operator: string; values: string[] } => !!f && (f.values.length > 0 || ['IS_NULL', 'IS_NOT_NULL'].includes(f.operator)))
  const sorts = (dc.sorts || [])
    .map((srt: any) => {
      if (!srt) return null
      const code = srt.fieldCode || srt.field
      if (!code) return null
      return { fieldCode: code, direction: String(srt.direction || srt.order || 'ASC').toUpperCase() }
    })
    .filter((srt: any): srt is { fieldCode: string; direction: string } => !!srt)
  return {
    datasetId: String(dc.datasetId),
    dimensions,
    metrics,
    filters,
    sorts,
    limit: Number(dc.limit ?? 50),
  }
}
