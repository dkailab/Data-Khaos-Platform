<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import {
  getFlinkOperations, type FlinkAlertNotificationStatus, type FlinkOpenAlert,
  type FlinkOpenAlertType, type FlinkOperationsReading, type FlinkOperationsSnapshot,
} from '@/api/flinkStudio'
import DkButton from '@/paas-ui/DkButton.vue'
import FlinkCheckpointDialog from '@/views/workflow/flink/FlinkCheckpointDialog.vue'
import FlinkMetricsDialog from '@/views/workflow/flink/FlinkMetricsDialog.vue'
import { useRealtimeProject } from './projectContext'

const { project, canRun } = useRealtimeProject()
const snapshot = ref<FlinkOperationsSnapshot>()
const loading = ref(false)
const error = ref('')
const reload = ref(0)
const selectedAlert = ref<FlinkOpenAlert>()

const runLabels = {
  active: '活动运行', running: '引擎运行中', submitting: '提交中',
  reconciling: '待核查', failedLastDay: '近 24 小时失败',
} as const
const alertLabels: Record<FlinkOpenAlertType, string> = {
  OPEN: '检查点失败', PRESSURE_OPEN: '持续反压', KAFKA_OPEN: 'Kafka 积压', WMARK_OPEN: '水位线停滞',
}
const notificationLabels: Record<FlinkAlertNotificationStatus, string> = {
  NOT_CONFIGURED: '未配置', NO_RECORD: '无投递记录', PENDING: '待投递', DELIVERED: '已投递',
}
const formatNumber = new Intl.NumberFormat('zh-CN', { maximumFractionDigits: 1 })
const formatTime = new Intl.DateTimeFormat('zh-CN', {
  timeZone: 'Asia/Shanghai', month: '2-digit', day: '2-digit',
  hour: '2-digit', minute: '2-digit', second: '2-digit', hour12: false,
})
const readings = computed(() => [
  { label: 'Kafka 最大分区积压', reading: snapshot.value?.kafkaLag, divisor: 1, unit: '条' },
  { label: '最大输入水位线滞后', reading: snapshot.value?.watermarkLag, divisor: 1000, unit: '秒' },
])

function readingStatus(reading: FlinkOperationsReading | null | undefined) {
  if (!reading) return '巡检未启用'
  if (reading.value === null) return '近 120 秒无有效样本'
  return `近 120 秒 · ${reading.reportingRuns} 个运行`
}

watch(project, () => { selectedAlert.value = undefined })
watch([project, reload], async ([id], _, onCleanup) => {
  snapshot.value = undefined
  error.value = ''
  loading.value = !!id
  if (!id) return

  const request = new AbortController()
  onCleanup(() => request.abort())
  try {
    const data = await getFlinkOperations(id, request.signal)
    if (!request.signal.aborted) snapshot.value = data
  } catch (cause) {
    if (!request.signal.aborted) error.value = cause instanceof Error ? cause.message : '无法读取项目运维数据'
  } finally {
    if (!request.signal.aborted) loading.value = false
  }
}, { immediate: true })
</script>

<template>
  <section class="dk-panel overview" aria-labelledby="operations-overview-heading">
    <header class="overview-header">
      <h2 id="operations-overview-heading">项目运行概览</h2>
      <time v-if="snapshot" :datetime="snapshot.observedAt" class="muted dk-numeric">
        {{ formatTime.format(new Date(snapshot.observedAt)) }}（北京时间）
      </time>
      <DkButton class="refresh" :loading="loading" @click="reload++">刷新概览</DkButton>
    </header>
    <p v-if="loading" role="status" class="muted">正在读取项目运行概览。</p>
    <el-alert v-else-if="error" type="error" :title="error" :closable="false" show-icon />
    <template v-else-if="snapshot">
      <dl class="overview-metrics">
        <div v-for="(label, key) in runLabels" :key="key" class="metric">
          <dt>{{ label }}</dt>
          <dd class="dk-numeric">{{ formatNumber.format(snapshot.runs[key]) }}</dd>
        </div>
        <div v-for="item in readings" :key="item.label" class="metric">
          <dt>{{ item.label }}</dt>
          <dd class="dk-numeric">
            {{ item.reading?.value != null ? formatNumber.format(item.reading.value / item.divisor) + ' ' + item.unit : '—' }}
          </dd>
          <dd class="muted hint">{{ readingStatus(item.reading) }}</dd>
        </div>
      </dl>
      <div class="overview-alerts">
        <h3>当前告警</h3>
        <p v-if="!snapshot.enabledMonitors.length" class="muted">当前未启用后台巡检。</p>
        <p v-else-if="!snapshot.openAlerts.length" class="muted">已启用的巡检暂无未恢复告警。</p>
        <el-table v-else :data="snapshot.openAlerts" row-key="id" aria-label="当前告警，最多 20 条">
          <el-table-column prop="assetName" label="作业名称" min-width="170" show-overflow-tooltip />
          <el-table-column label="告警" min-width="130">
            <template #default="{ row }">{{ alertLabels[row.type as FlinkOpenAlertType] }}</template>
          </el-table-column>
          <el-table-column prop="runId" label="运行 ID" min-width="160" show-overflow-tooltip />
          <el-table-column label="开启时间" width="150">
            <template #default="{ row }">{{ formatTime.format(new Date(row.openedAt)) }}</template>
          </el-table-column>
          <el-table-column label="站内通知" width="118">
            <template #default="{ row }">{{ notificationLabels[row.notification as FlinkAlertNotificationStatus] }}</template>
          </el-table-column>
          <el-table-column label="操作" width="110">
            <template #default="{ row }"><el-button link type="primary" @click="selectedAlert = row">查看诊断</el-button></template>
          </el-table-column>
        </el-table>
      </div>
    </template>
    <FlinkCheckpointDialog v-if="selectedAlert?.type === 'OPEN'" :project="project" :asset-id="selectedAlert.assetId"
      :run-id="selectedAlert.runId" @close="selectedAlert = undefined" />
    <FlinkMetricsDialog v-else-if="selectedAlert" :project="project" :asset-id="selectedAlert.assetId"
      :run-id="selectedAlert.runId" :can-configure="canRun" @close="selectedAlert = undefined" />
  </section>
</template>

<style scoped>
.overview, .overview-alerts { display: grid; gap: 12px; min-width: 0; }
.overview { padding: 15px; }
.overview-header { display: flex; align-items: center; flex-wrap: wrap; gap: 8px 14px; }
.overview-header h2 { margin: 0; font-size: 17px; }
.overview-alerts h3 { margin: 0; font-size: 15px; }
.overview-header .refresh { margin-inline-start: auto; }
.overview-metrics { display: grid; grid-template-columns: repeat(auto-fit, minmax(138px, 1fr)); gap: 8px; margin: 0; }
.metric { background: var(--dk-soft); border-radius: 6px; padding: 10px 12px; }
.metric dt, .muted { color: var(--dk-muted); }
.metric dd { margin: 4px 0 0; font-size: 19px; font-weight: 600; }
.metric .hint, .overview-header time, .overview p { font-size: 12px; font-weight: 400; }
.overview p { margin: 0; }
</style>
