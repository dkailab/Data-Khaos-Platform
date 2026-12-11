<script setup lang="ts">
import { computed, reactive, ref } from 'vue'
import { ElMessage } from 'element-plus'
import { useI18n } from 'vue-i18n'
import {
  listPublishedDatasets,
  queryDatasetChart,
  type DatasetChartQueryResult,
  type DatasetField,
  type VisualDataset,
} from '@/api/dataset'
import SimpleChart from './SimpleChart.vue'

const { t } = useI18n()

type ChartType = 'TABLE' | 'BAR' | 'LINE' | 'PIE'
interface MetricSel { fieldCode: string; aggType: string }

const datasets = ref<VisualDataset[]>([])
const selectedId = ref('')
const chartType = ref<ChartType>('BAR')
const dimensions = ref<string[]>([])
const metrics = ref<MetricSel[]>([])
const filters = reactive<{ fieldCode: string; operator: string; value: string }[]>([])
const sortField = ref('')
const sortDirection = ref<'ASC' | 'DESC'>('DESC')
const limit = ref(50)
const loading = ref(false)
const result = ref<DatasetChartQueryResult | null>(null)

const dataset = computed(() => datasets.value.find((d) => d.id === selectedId.value))
const fields = computed<DatasetField[]>(() => dataset.value?.fields ?? [])
const dimFields = computed(() => fields.value.filter((f) => f.fieldType === 'DIMENSION'))
const metricFields = computed(() => fields.value.filter((f) => f.fieldType === 'METRIC'))

function pick(ds: VisualDataset) {
  selectedId.value = ds.id ?? ''
  dimensions.value = dimFields.value.slice(0, 1).map((f) => f.fieldCode ?? '')
  metrics.value = metricFields.value
    .slice(0, 2)
    .map((f) => ({ fieldCode: f.fieldCode ?? '', aggType: f.aggType || 'SUM' }))
  sortField.value = metrics.value[0]?.fieldCode ?? ''
  result.value = null
}

async function load() {
  try {
    datasets.value = (await listPublishedDatasets()) ?? []
    if (datasets.value.length) pick(datasets.value[0])
  } catch (e: any) {
    ElMessage.error(e?.message || t('chart.loadFailed'))
  }
}

async function run() {
  if (!selectedId.value) return
  loading.value = true
  try {
    const res = await queryDatasetChart({
      datasetId: selectedId.value,
      dimensions: dimensions.value.filter(Boolean).map((code) => ({ fieldCode: code })),
      metrics: metrics.value.filter((m) => m.fieldCode).map((m) => ({ fieldCode: m.fieldCode, aggType: m.aggType })),
      filters: filters
        .filter((f) => f.fieldCode && f.value !== '')
        .map((f) => ({ fieldCode: f.fieldCode, operator: f.operator, values: [f.value] })),
      sorts: sortField.value ? [{ fieldCode: sortField.value, direction: sortDirection.value }] : [],
      limit: limit.value,
    })
    result.value = res
  } catch (e: any) {
    ElMessage.error(e?.message || t('chart.queryFailed'))
  } finally {
    loading.value = false
  }
}

function exportCsv() {
  if (!result.value) return
  const cols: string[] = result.value.result.columns
    .map((c) => (c.columnName ?? '') as string)
    .filter(Boolean)
  const body = result.value.result.rows.map((row) => cols.map((c) => String((row as Record<string, unknown>)[c] ?? '')).join(',')).join('\n')
  const blob = new Blob([`${cols.join(',')}\n${body}`], { type: 'text/csv;charset=utf-8' })
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  a.href = url
  a.download = `chart-${Date.now()}.csv`
  a.click()
  URL.revokeObjectURL(url)
}

load()
</script>

<template>
  <section class="page-section">
    <header class="page-header">
      <div>
        <h1>{{ t('chart.title') }}</h1>
        <p>{{ t('chart.subtitle') }}</p>
      </div>
    </header>

    <el-row :gutter="16">
      <el-col :xs="24" :lg="8">
        <el-card shadow="never" class="panel-card">
          <template #header>{{ t('chart.market') }}</template>
          <div v-for="ds in datasets" :key="ds.id"
            class="market-item" :class="{ active: ds.id === selectedId }" @click="pick(ds)">
            <strong>{{ ds.name }}</strong>
            <span class="mono muted">{{ ds.code }}</span>
            <div class="tag-row">
              <el-tag v-for="f in (ds.fields || []).slice(0, 4)" :key="f.fieldCode" size="small"
                :type="f.fieldType === 'METRIC' ? 'success' : 'info'">
                {{ f.fieldName }}
              </el-tag>
              <span v-if="(ds.fields || []).length > 4" class="muted">+{{ (ds.fields || []).length - 4 }}</span>
            </div>
          </div>
        </el-card>
      </el-col>

      <el-col :xs="24" :lg="16">
        <el-card shadow="never" class="panel-card">
          <template #header>{{ t('chart.config') }}</template>
          <el-form label-position="top" :disabled="!dataset">
            <el-form-item :label="t('chart.dataset')">
              <span>{{ dataset?.name }}（{{ dataset?.code }}）</span>
            </el-form-item>

            <el-form-item :label="t('chart.type')">
              <el-radio-group v-model="chartType">
                <el-radio-button v-for="tp in ['TABLE', 'BAR', 'LINE', 'PIE']" :key="tp" :value="tp">{{ tp }}</el-radio-button>
              </el-radio-group>
            </el-form-item>

            <el-form-item :label="t('chart.dimensions')">
              <el-checkbox-group v-model="dimensions">
                <el-checkbox v-for="f in dimFields" :key="f.fieldCode" :value="f.fieldCode">{{ f.fieldName }}</el-checkbox>
              </el-checkbox-group>
            </el-form-item>

            <el-form-item :label="t('chart.metrics')">
              <div v-for="f in metricFields" :key="f.fieldCode" class="metric-line">
                <el-checkbox :model-value="metrics.some((m) => m.fieldCode === f.fieldCode)"
                  @change="(on: boolean) => on ? metrics.push({ fieldCode: f.fieldCode, aggType: f.aggType || 'SUM' }) : metrics.splice(metrics.findIndex((m) => m.fieldCode === f.fieldCode), 1)">
                  {{ f.fieldName }}
                </el-checkbox>
                <el-select v-if="metrics.some((m) => m.fieldCode === f.fieldCode)"
                  :model-value="metrics.find((m) => m.fieldCode === f.fieldCode)?.aggType"
                  size="small" style="width: 120px"
                  @update:model-value="(v: string) => { const m = metrics.find((x) => x.fieldCode === f.fieldCode); if (m) m.aggType = v }">
                  <el-option v-for="agg in ['SUM', 'AVG', 'COUNT', 'COUNT_DISTINCT', 'MAX', 'MIN']" :key="agg" :value="agg" :label="agg" />
                </el-select>
              </div>
            </el-form-item>

            <el-form-item :label="t('chart.filters')">
              <div v-for="(flt, i) in filters" :key="i" class="filter-line">
                <el-select v-model="flt.fieldCode" size="small" :placeholder="t('chart.field')">
                  <el-option v-for="f in fields" :key="f.fieldCode" :value="f.fieldCode" :label="f.fieldName" />
                </el-select>
                <el-select v-model="flt.operator" size="small" style="width: 110px">
                  <el-option v-for="op in ['EQ', 'GT', 'GTE', 'LT', 'LTE', 'IN', 'LIKE']" :key="op" :value="op" :label="op" />
                </el-select>
                <el-input v-model="flt.value" size="small" :placeholder="t('chart.value')" style="width: 160px" />
                <el-button link type="danger" size="small" @click="filters.splice(i, 1)">×</el-button>
              </div>
              <el-button link type="primary" size="small" :disabled="filters.length >= 3"
                @click="filters.push({ fieldCode: '', operator: 'EQ', value: '' })">+ {{ t('chart.addFilter') }}</el-button>
            </el-form-item>

            <el-form-item :label="t('chart.sort')">
              <el-select v-model="sortField" size="small" :placeholder="t('chart.field')">
                <el-option v-for="f in [...dimFields, ...metricFields]" :key="f.fieldCode" :value="f.fieldCode" :label="f.fieldName" />
              </el-select>
              <el-radio-group v-model="sortDirection" size="small">
                <el-radio-button value="DESC">DESC</el-radio-button>
                <el-radio-button value="ASC">ASC</el-radio-button>
              </el-radio-group>
            </el-form-item>

            <el-form-item :label="t('chart.limit')">
              <el-input-number v-model="limit" :min="1" :max="500" />
            </el-form-item>

            <el-button type="primary" :loading="loading" @click="run">{{ t('chart.run') }}</el-button>
            <el-button v-if="result" @click="exportCsv">{{ t('chart.exportCsv') }}</el-button>
          </el-form>
        </el-card>

        <el-card v-if="result" shadow="never" class="panel-card">
          <template #header>
            {{ t('chart.preview') }}
            <el-tag v-if="result.truncated" type="warning" size="small" class="right">{{ t('chart.truncated') }}</el-tag>
          </template>

          <el-table v-if="chartType === 'TABLE'" :data="result.result.rows" size="small" border max-height="420">
            <el-table-column v-for="col in result.result.columns" :key="col.columnName"
              :prop="col.columnName" :label="col.columnName" sortable show-overflow-tooltip />
          </el-table>

          <SimpleChart v-else :type="chartType" :columns="(result.result.columns || []).map((c) => c.columnName).filter(Boolean) as string[]"
            :rows="result.result.rows" />

          <el-collapse class="sql-collapse">
            <el-collapse-item :title="t('chart.sql')" name="sql">
              <pre class="sql-box">{{ result.sql }}</pre>
            </el-collapse-item>
          </el-collapse>
        </el-card>
      </el-col>
    </el-row>
  </section>
</template>

<style scoped>
.panel-card { margin-bottom: 16px; }
.market-item { padding: 10px; border-radius: 8px; cursor: pointer; margin-bottom: 8px; border: 1px solid transparent; }
.market-item:hover { background: var(--el-fill-color-light); }
.market-item.active { border-color: var(--el-color-primary); background: var(--el-color-primary-light-9); }
.tag-row { display: flex; gap: 4px; flex-wrap: wrap; margin-top: 6px; }
.metric-line, .filter-line { display: flex; align-items: center; gap: 8px; margin-bottom: 6px; }
.right { float: right; }
.sql-collapse { margin-top: 12px; }
.sql-box { white-space: pre-wrap; word-break: break-all; font-size: 12px; background: var(--el-fill-color-lighter); padding: 8px; border-radius: 6px; }
.mono { font-family: ui-monospace, Menlo, monospace; font-size: 12px; }
.muted { color: var(--el-text-color-secondary); }
</style>
