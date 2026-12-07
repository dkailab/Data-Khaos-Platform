<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue'
import { ElMessage } from 'element-plus'
import { useI18n } from 'vue-i18n'
import { askQuestion, listChatQueries, pageChatRecords } from '@/api/chat'
import type { ChatAnswer, ChatQaRecord, RegisteredChatQuery } from '@/types'

const { t } = useI18n()

const question = ref('')
const asking = ref(false)
const answer = ref<ChatAnswer | null>(null)
const queries = ref<RegisteredChatQuery[]>([])
const records = ref<ChatQaRecord[]>([])
const recordTotal = ref(0)
const historyLoading = ref(false)

const form = reactive({
  current: 1,
  size: 10,
})

const examples = [
  '2026年11月18日订单成交额是多少，按地区展示',
  '2026年11月17日订单成交额是多少',
]

const statusType: Record<string, 'success' | 'warning' | 'danger' | 'info'> = {
  OK: 'success',
  CLARIFY: 'warning',
  NOT_REGISTERED: 'info',
  NO_DATA: 'warning',
  NO_PERMISSION: 'danger',
  UPSTREAM_ERROR: 'danger',
}

async function submit(text?: string) {
  const content = (text ?? question.value).trim()
  if (!content) {
    ElMessage.warning(t('chat.inputRequired'))
    return
  }
  asking.value = true
  try {
    answer.value = await askQuestion(content)
    await loadHistory()
  } catch (e: any) {
    ElMessage.error(e?.message || t('chat.askFailed'))
  } finally {
    asking.value = false
  }
}

async function loadHistory() {
  historyLoading.value = true
  try {
    const page = await pageChatRecords({ current: form.current, size: form.size })
    records.value = page.records ?? []
    recordTotal.value = page.total ?? 0
  } catch (e: any) {
    ElMessage.error(e?.message || t('chat.historyFailed'))
  } finally {
    historyLoading.value = false
  }
}

function formatAmount(value?: number | string | null): string {
  if (value === null || value === undefined || value === '') return '-'
  const num = Number(value)
  return Number.isFinite(num) ? num.toFixed(2) : String(value)
}

onMounted(async () => {
  loadHistory()
  try {
    queries.value = (await listChatQueries()) ?? []
  } catch {
    // 登记表不可用时不影响提问（后端会返回明确状态）
  }
})
</script>

<template>
  <section class="page-section">
    <header class="page-header">
      <div>
        <h1>{{ t('chat.title') }}</h1>
        <p>{{ t('chat.subtitle') }}</p>
      </div>
    </header>

    <el-row :gutter="16">
      <el-col :xs="24" :lg="14">
        <el-card shadow="never" class="panel-card">
          <el-form label-position="top">
            <el-form-item :label="t('chat.questionLabel')">
              <el-input
                v-model="question"
                type="textarea"
                :rows="3"
                :placeholder="t('chat.placeholder')"
                @keyup.ctrl.enter="submit()"
              />
            </el-form-item>
            <div class="quick-examples">
              <el-button
                v-for="sample in examples"
                :key="sample"
                size="small"
                text
                @click="submit(sample)"
              >
                {{ sample }}
              </el-button>
            </div>
            <el-button type="primary" :loading="asking" @click="submit()">
              {{ t('chat.ask') }}
            </el-button>
          </el-form>
        </el-card>

        <el-card v-if="answer" shadow="never" class="panel-card result-card">
          <div class="result-head">
            <el-tag :type="statusType[answer.status] ?? 'info'">
              {{ answer.status }}
            </el-tag>
            <span v-if="answer.complete === false" class="truncated-tip">
              {{ t('chat.truncatedTip') }}
            </span>
          </div>

          <p v-if="answer.answerText" class="answer-text">{{ answer.answerText }}</p>
          <p v-else-if="answer.message" class="answer-text muted">{{ answer.message }}</p>

          <template v-if="answer.status === 'OK'">
            <el-descriptions :column="2" border size="small">
              <el-descriptions-item :label="t('chat.amount')">{{ formatAmount(answer.amount) }} {{ answer.unit || '' }}</el-descriptions-item>
              <el-descriptions-item :label="t('chat.bizDate')">{{ answer.bizDate || '-' }}</el-descriptions-item>
              <el-descriptions-item :label="t('chat.metric')">{{ answer.metricName || answer.metricCode || '-' }}</el-descriptions-item>
              <el-descriptions-item :label="t('chat.publishedAt')">{{ answer.publishedAt || '-' }}</el-descriptions-item>
              <el-descriptions-item :label="t('chat.paasVersion')">{{ answer.paasVersion || '-' }}</el-descriptions-item>
              <el-descriptions-item :label="t('chat.publicationId')">
                <span class="mono">{{ answer.publicationId || '-' }}</span>
              </el-descriptions-item>
              <el-descriptions-item :label="t('chat.qualitySnapshotId')">
                <span class="mono">{{ answer.qualitySnapshotId || '-' }}</span>
              </el-descriptions-item>
            </el-descriptions>

            <el-table v-if="answer.rows?.length" :data="answer.rows" size="small" class="rows-table">
              <el-table-column prop="region" :label="t('chat.region')" />
              <el-table-column prop="amount" :label="t('chat.amount')">
                <template #default="{ row }">{{ formatAmount(row.amount) }}</template>
              </el-table-column>
            </el-table>

            <el-link
              v-if="answer.evidenceUrl"
              type="primary"
              :href="answer.evidenceUrl"
              target="_blank"
              rel="noopener"
            >
              {{ t('chat.evidenceLink') }}
            </el-link>
          </template>
        </el-card>
      </el-col>

      <el-col :xs="24" :lg="10">
        <el-card shadow="never" class="panel-card">
          <template #header>{{ t('chat.availableMetrics') }}</template>
          <ul v-if="queries.length" class="metric-list">
            <li v-for="item in queries" :key="item.id">
              <strong>{{ item.queryName }}</strong>
              <span class="mono muted">{{ item.contractPath }}</span>
            </li>
          </ul>
          <el-empty v-else :description="t('chat.noMetrics')" :image-size="60" />
        </el-card>

        <el-card shadow="never" class="panel-card">
          <template #header>{{ t('chat.history') }}</template>
          <el-table v-loading="historyLoading" :data="records" size="small">
            <el-table-column prop="bizDate" :label="t('chat.bizDate')" width="100" />
            <el-table-column prop="status" :label="t('common.status')" width="120">
              <template #default="{ row }">
                <el-tag :type="statusType[row.status] ?? 'info'" size="small">{{ row.status }}</el-tag>
              </template>
            </el-table-column>
            <el-table-column prop="question" :label="t('chat.questionLabel')" show-overflow-tooltip />
          </el-table>
          <el-pagination
            v-model:current-page="form.current"
            :page-size="form.size"
            :total="recordTotal"
            layout="prev, pager, next"
            class="history-pager"
            @current-change="loadHistory"
          />
        </el-card>
      </el-col>
    </el-row>
  </section>
</template>

<style scoped>
.panel-card { margin-bottom: 16px; }
.quick-examples { display: flex; flex-wrap: wrap; gap: 8px; margin-bottom: 12px; }
.result-card .result-head { display: flex; align-items: center; gap: 12px; margin-bottom: 8px; }
.truncated-tip { color: var(--el-color-warning); font-size: 13px; }
.answer-text { font-size: 15px; line-height: 1.7; white-space: pre-wrap; }
.muted { color: var(--el-text-color-secondary); }
.rows-table { margin-top: 12px; }
.metric-list { margin: 0; padding-left: 18px; line-height: 2; }
.mono { font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 12px; }
.history-pager { margin-top: 12px; justify-content: flex-end; }
</style>
