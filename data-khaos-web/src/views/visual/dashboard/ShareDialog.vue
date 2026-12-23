<template>
  <el-dialog
    :model-value="modelValue"
    title="分享看板"
    width="600px"
    append-to-body
    destroy-on-close
    class="bi-share-dialog"
    @update:model-value="emit('update:modelValue', $event)"
  >
    <div class="bi-ui sd-body">
      <div class="sd-head">
        <div class="sd-head-ico"><el-icon :size="18"><Share /></el-icon></div>
        <div>
          <div class="sd-head-title">{{ dashboardName || '看板' }}</div>
          <div class="sd-head-sub">生成只读分享链接：仅展示最新发布版本，登录用户凭链接访问，数据仍按访问者自身的数据权限查询。</div>
        </div>
      </div>

      <div class="sd-form">
        <div class="sd-form-row">
          <label>有效期</label>
          <el-select v-model="expireDays" size="small" style="width: 140px">
            <el-option :value="1" label="1 天" />
            <el-option :value="7" label="7 天" />
            <el-option :value="30" label="30 天" />
            <el-option :value="0" label="长期有效" />
          </el-select>
        </div>
        <div class="sd-form-row">
          <label>提取码</label>
          <el-input
            v-model="password"
            size="small"
            placeholder="可选，4-32 位，不填则无需提取码"
            maxlength="32"
            clearable
            style="width: 240px"
            @keyup.enter="handleCreate"
          />
        </div>
        <el-button type="primary" size="small" :loading="creating" @click="handleCreate">
          <el-icon><Plus /></el-icon>生成分享链接
        </el-button>
      </div>

      <div class="sd-list-head">
        <span>已创建的分享</span>
        <span class="sd-count">{{ shares.length }} 条</span>
      </div>
      <div v-loading="loading" class="sd-list">
        <div v-if="!loading && !shares.length" class="sd-empty">
          <el-icon :size="24"><Link /></el-icon>
          <span>还没有分享链接，点击上方「生成分享链接」创建第一条</span>
        </div>
        <div v-for="s in shares" :key="s.id" class="sd-item" :class="{ disabled: isInactive(s) }">
          <div class="sd-item-main">
            <div class="sd-item-meta">
              <span v-if="isInactive(s)" class="bi-badge gray">{{ isRevoked(s) ? '已取消' : '已过期' }}</span>
              <span v-else class="bi-badge green">有效</span>
              <span v-if="s.hasPassword" class="bi-badge amber"><el-icon><Lock /></el-icon>提取码</span>
              <span class="sd-expire">{{ s.expireAt ? `有效期至 ${formatTime(s.expireAt)}` : '长期有效' }}</span>
            </div>
            <div class="sd-link-text">{{ shareUrl(s) }}</div>
            <div class="sd-item-sub">创建人 {{ s.creatorName || '-' }} · {{ formatTime(s.createTime) }}</div>
          </div>
          <div class="sd-item-ops">
            <button class="sd-mini-btn" :disabled="isInactive(s)" @click="copyLink(s)"><el-icon><CopyDocument /></el-icon>复制</button>
            <button v-if="!isRevoked(s)" class="sd-mini-btn danger" @click="handleRevoke(s)"><el-icon><Delete /></el-icon>取消</button>
          </div>
        </div>
      </div>
    </div>
  </el-dialog>
</template>

<script setup lang="ts">
import { ref, watch } from 'vue'
import { ElMessage, ElMessageBox } from 'element-plus'
import { CopyDocument, Delete, Link, Lock, Plus, Share } from '@element-plus/icons-vue'
import { createShare, listShares, revokeShare, type DashboardShare } from '@/api/visual'

const props = defineProps<{ modelValue: boolean; dashboardId: string; dashboardName?: string }>()
const emit = defineEmits<{ (e: 'update:modelValue', v: boolean): void }>()

const loading = ref(false)
const creating = ref(false)
const shares = ref<DashboardShare[]>([])
const expireDays = ref(7)
const password = ref('')

function isRevoked(s: DashboardShare) {
  return !!s.revoked
}
function isInactive(s: DashboardShare) {
  return !!s.revoked || (!!s.expireAt && new Date(s.expireAt).getTime() < Date.now())
}
function shareUrl(s: DashboardShare) {
  return `${window.location.origin}/visual/share/${s.token}`
}
function formatTime(v?: string) {
  if (!v) return '-'
  const d = new Date(v)
  if (isNaN(d.getTime())) return v
  const p = (n: number) => String(n).padStart(2, '0')
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}`
}

async function load() {
  if (!props.dashboardId) return
  loading.value = true
  try {
    shares.value = (await listShares(props.dashboardId)) || []
  } catch {
    shares.value = []
  } finally {
    loading.value = false
  }
}

watch(
  () => props.modelValue,
  (open) => {
    if (open) {
      password.value = ''
      expireDays.value = 7
      void load()
    }
  },
)

async function handleCreate() {
  if (!props.dashboardId) return
  creating.value = true
  try {
    const created = await createShare({
      dashboardId: props.dashboardId,
      expireDays: expireDays.value > 0 ? expireDays.value : undefined,
      password: password.value.trim() || undefined,
    })
    shares.value.unshift(created)
    password.value = ''
    ElMessage.success('分享链接已生成')
    try {
      await navigator.clipboard.writeText(shareUrl(created))
      ElMessage.success('链接已复制到剪贴板')
    } catch { /* 忽略剪贴板不可用 */ }
  } catch (e: any) {
    ElMessage.error(e?.message || '生成分享链接失败')
  } finally {
    creating.value = false
  }
}

async function copyLink(s: DashboardShare) {
  const url = shareUrl(s)
  try {
    await navigator.clipboard.writeText(url)
  } catch {
    const input = document.createElement('textarea')
    input.value = url
    document.body.appendChild(input)
    input.select()
    document.execCommand('copy')
    document.body.removeChild(input)
  }
  ElMessage.success('链接已复制')
}

async function handleRevoke(s: DashboardShare) {
  try {
    await ElMessageBox.confirm('取消后该分享链接立即失效，已分发的链接将无法打开，确认取消？', '取消分享', { type: 'warning' })
  } catch { return }
  await revokeShare(s.id)
  s.revoked = true
  ElMessage.success('分享链接已取消')
}
</script>

<style scoped>
.sd-body { display: flex; flex-direction: column; gap: 14px; }
.sd-head { display: flex; gap: 10px; align-items: flex-start; }
.sd-head-ico {
  width: 36px; height: 36px; border-radius: 10px; flex: none; display: flex; align-items: center; justify-content: center;
  background: var(--bi-primary-soft); color: var(--bi-primary);
}
.sd-head-title { font-size: 14px; font-weight: 650; color: var(--bi-ink); }
.sd-head-sub { margin-top: 3px; font-size: 12px; line-height: 1.5; color: var(--bi-ink-3); }
.sd-form {
  display: flex; align-items: center; gap: 12px; flex-wrap: wrap; padding: 12px 14px;
  background: var(--bi-surface-2); border: 1px solid var(--bi-border); border-radius: 10px;
}
.sd-form-row { display: flex; align-items: center; gap: 6px; }
.sd-form-row label { font-size: 12px; color: var(--bi-ink-2); white-space: nowrap; }
.sd-list-head { display: flex; align-items: center; justify-content: space-between; font-size: 12.5px; font-weight: 600; color: var(--bi-ink-2); }
.sd-count { font-weight: 400; color: var(--bi-ink-3); font-size: 11.5px; }
.sd-list { display: flex; flex-direction: column; gap: 8px; max-height: 320px; overflow: auto; }
.sd-empty {
  display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 8px; padding: 26px 0;
  color: var(--bi-ink-3); font-size: 12px; background: var(--bi-surface-2); border: 1px dashed var(--bi-border); border-radius: 10px;
}
.sd-item {
  display: flex; align-items: center; justify-content: space-between; gap: 10px; padding: 10px 12px;
  border: 1px solid var(--bi-border); border-radius: 10px; background: var(--bi-surface);
}
.sd-item.disabled { opacity: .62; }
.sd-item-main { min-width: 0; display: flex; flex-direction: column; gap: 4px; }
.sd-item-meta { display: flex; align-items: center; gap: 6px; flex-wrap: wrap; }
.sd-expire { font-size: 11.5px; color: var(--bi-ink-3); }
.sd-link-text {
  font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 11.5px; color: var(--bi-ink-2);
  overflow: hidden; text-overflow: ellipsis; white-space: nowrap;
}
.sd-item-sub { font-size: 11.5px; color: var(--bi-ink-3); }
.sd-item-ops { display: flex; gap: 6px; flex: none; }
.sd-mini-btn {
  display: inline-flex; align-items: center; gap: 4px; height: 28px; padding: 0 10px; border-radius: 8px;
  border: 1px solid var(--bi-border-strong, var(--bi-border)); background: var(--bi-surface); color: var(--bi-ink-2);
  font-size: 12px; cursor: pointer; font-family: inherit; transition: all .15s ease;
}
.sd-mini-btn:hover:not(:disabled) { border-color: var(--bi-primary); color: var(--bi-primary); background: var(--bi-primary-soft); }
.sd-mini-btn:disabled { opacity: .45; cursor: not-allowed; }
.sd-mini-btn.danger:hover { border-color: var(--bi-danger, #dc2626); color: var(--bi-danger, #dc2626); background: rgba(220, 38, 38, .08); }
.sd-body :deep(.el-icon) { vertical-align: -2px; }
</style>