<template>
  <div class="dl-page bi-ui">
    <!-- 页头 -->
    <header class="dl-head">
      <div class="dl-head-text">
        <h1>分析看板</h1>
        <p>自助式 BI 看板：数据集接入、组件编排、草稿发布与版本追溯</p>
      </div>
      <div class="dl-head-actions">
        <button class="dl-btn" @click="load"><el-icon><Refresh /></el-icon>刷新</button>
        <button class="dl-btn primary" @click="openCreate"><el-icon><Plus /></el-icon>新建看板</button>
      </div>
    </header>

    <!-- 工具栏 -->
    <section class="dl-toolbar">
      <div class="bi-seg">
        <button :class="{ active: query.scope === 'ALL' }" @click="switchScope('ALL')">全部看板</button>
        <button :class="{ active: query.scope === 'OWNED' }" @click="switchScope('OWNED')">我的看板</button>
        <button :class="{ active: query.scope === 'FAVORITE' }" @click="switchScope('FAVORITE')">
          我的收藏<span v-if="favoriteIds.length" class="seg-count">{{ favoriteIds.length }}</span>
        </button>
        <button :class="{ active: query.scope === 'RECYCLE' }" @click="switchScope('RECYCLE')">
          <el-icon><Delete /></el-icon>回收站
        </button>
      </div>
      <div class="dl-toolbar-right">
        <el-input
          v-model="query.keyword"
          placeholder="搜索看板名称…"
          clearable
          style="width: 240px"
          :prefix-icon="Search"
          @keyup.enter="load"
          @clear="load"
        />
        <div class="bi-seg dl-view-toggle">
          <button :class="{ active: viewMode === 'card' }" title="卡片视图" @click="viewMode = 'card'"><el-icon><Grid /></el-icon></button>
          <button :class="{ active: viewMode === 'table' }" title="列表视图" @click="viewMode = 'table'"><el-icon><Tickets /></el-icon></button>
        </div>
      </div>
    </section>

    <!-- 卡片视图 -->
    <section v-if="viewMode === 'card'" v-loading="loading" class="dl-grid">
      <article v-for="row in list" :key="row.id" class="dl-card bi-fade" @click="openCard(row)">
        <div class="dl-card-cover" :class="`tone-${toneOf(row)}`">
          <div class="dl-cover-top">
            <span class="dl-cover-ico"><el-icon :size="22"><DataAnalysis /></el-icon></span>
            <button v-if="!isRecycle" class="dl-star" :class="{ active: isFav(row.id) }" :title="isFav(row.id) ? '取消收藏' : '收藏'" @click.stop="toggleFavorite(row)">
              <el-icon><StarFilled v-if="isFav(row.id)" /><Star v-else /></el-icon>
            </button>
          </div>
          <div class="dl-cover-bottom">
            <span v-if="isRecycle" class="bi-badge gray">已删除</span>
            <span v-else-if="row.status === 2" class="bi-badge green">v{{ row.version || 1 }} · 已上线</span>
            <span v-else class="bi-badge amber">草稿</span>
          </div>
        </div>
        <div class="dl-card-body">
          <div class="dl-card-title-row">
            <h3 class="dl-card-title" :title="row.name">{{ row.name || '未命名看板' }}</h3>
          </div>
          <p class="dl-card-desc">{{ row.description || '暂无描述' }}</p>
          <div class="dl-datasets">
            <span v-for="d in (row.datasets || []).slice(0, 3)" :key="d" class="dl-ds-chip"><el-icon><Coin /></el-icon>{{ d }}</span>
            <span v-if="(row.datasets || []).length > 3" class="dl-ds-more">+{{ (row.datasets || []).length - 3 }}</span>
            <span v-if="!(row.datasets || []).length" class="dl-ds-empty">未绑定数据集</span>
          </div>
          <div class="dl-card-foot">
            <div class="dl-card-people">
              <span class="dl-avatar">{{ initial(displayEditor(row)) }}</span>
              <div class="dl-people-text">
                <span class="dl-editor">{{ displayEditor(row) }}</span>
                <span class="dl-time">{{ formatTime(row.updateTime) }}</span>
              </div>
            </div>
            <div class="dl-card-actions" @click.stop>
              <template v-if="isRecycle">
                <button class="dl-mini-btn" @click="handleRestore(row)"><el-icon><RefreshLeft /></el-icon>恢复</button>
                <button class="dl-mini-btn danger" @click="handlePurge(row)"><el-icon><Delete /></el-icon>彻底删除</button>
              </template>
              <template v-else>
              <button v-if="row.canEdit !== false" class="dl-mini-btn" @click="openEditor(row)"><el-icon><Edit /></el-icon>编辑</button>
              <el-dropdown trigger="click" @command="(cmd: string) => runAction(cmd, row)">
                <button class="bi-icon-btn"><el-icon><MoreFilled /></el-icon></button>
                <template #dropdown>
                  <el-dropdown-menu>
                    <el-dropdown-item command="view"><el-icon><View /></el-icon>查看</el-dropdown-item>
                    <el-dropdown-item v-if="row.canEdit !== false" command="preview"><el-icon><View /></el-icon>预览草稿</el-dropdown-item>
                    <el-dropdown-item command="duplicate"><el-icon><CopyDocument /></el-icon>复制看板</el-dropdown-item>
                    <el-dropdown-item command="history"><el-icon><Clock /></el-icon>版本历史</el-dropdown-item>
                    <el-dropdown-item v-if="row.canManage !== false" command="perm"><el-icon><User /></el-icon>权限协作</el-dropdown-item>
                    <el-dropdown-item v-if="row.canManage !== false && row.status === 2" command="share"><el-icon><Share /></el-icon>分享看板</el-dropdown-item>
                    <el-dropdown-item v-if="row.canManage !== false && row.status !== 2" command="publish" divided><el-icon><Top /></el-icon>发布上线</el-dropdown-item>
                    <el-dropdown-item v-else-if="row.canManage !== false" command="unpublish"><el-icon><Bottom /></el-icon>下线</el-dropdown-item>
                    <el-dropdown-item v-if="row.canManage !== false" command="delete" divided><el-icon><Delete /></el-icon>删除看板</el-dropdown-item>
                  </el-dropdown-menu>
                </template>
              </el-dropdown>
              </template>
            </div>
          </div>
        </div>
      </article>

      <div v-if="!loading && !list.length" class="dl-empty bi-panel">
        <div class="dl-empty-icon"><el-icon :size="28"><DataAnalysis /></el-icon></div>
        <h3>{{ isRecycle ? '回收站是空的' : '还没有看板' }}</h3>
        <p>{{ isRecycle ? '删除的看板会先进入回收站，可在这里恢复或彻底删除。' : '从空白画布开始，添加指标卡、图表和明细表，搭建你的第一个业务看板。' }}</p>
        <button class="dl-btn primary" @click="openCreate"><el-icon><Plus /></el-icon>新建看板</button>
      </div>
    </section>

    <!-- 列表视图 -->
    <section v-else class="dl-table-wrap bi-panel">
      <el-table v-loading="loading" :data="list" style="width: 100%">
        <el-table-column label="看板名称" min-width="220">
          <template #default="{ row }">
            <div class="dl-name-cell" @click="openCard(row)">
              <span class="dl-name-ico"><el-icon><DataAnalysis /></el-icon></span>
              <div class="dl-name-text">
                <span class="dl-name">{{ row.name || '未命名看板' }}</span>
                <span class="dl-desc">{{ row.description || '—' }}</span>
              </div>
            </div>
          </template>
        </el-table-column>
        <el-table-column label="数据集" min-width="180">
          <template #default="{ row }">
            <span v-for="d in (row.datasets || []).slice(0, 2)" :key="d" class="dl-ds-chip small">{{ d }}</span>
            <span v-if="!(row.datasets || []).length" class="dl-muted">—</span>
            <span v-if="(row.datasets || []).length > 2" class="dl-muted">+{{ row.datasets.length - 2 }}</span>
          </template>
        </el-table-column>
        <el-table-column label="状态 / 版本" width="130">
          <template #default="{ row }">
            <span v-if="isRecycle" class="bi-badge gray">回收站</span>
            <span v-else-if="row.status === 2" class="bi-badge green">v{{ row.version || 1 }} · 已上线</span>
            <span v-else class="bi-badge amber">草稿</span>
          </template>
        </el-table-column>
        <el-table-column label="最近编辑" width="150">
          <template #default="{ row }">
            <span class="dl-person"><i>{{ initial(displayEditor(row)) }}</i>{{ displayEditor(row) }}</span>
          </template>
        </el-table-column>
        <el-table-column label="更新时间" width="150">
          <template #default="{ row }"><span class="dl-muted">{{ formatTime(row.updateTime) }}</span></template>
        </el-table-column>
        <el-table-column label="协作成员" width="120">
          <template #default="{ row }">
            <span v-if="(row.collaborators || []).length" class="dl-avatar-stack">
              <i v-for="(c, i) in (row.collaborators || []).slice(0, 3)" :key="c + i">{{ initial(c) }}</i>
              <i v-if="row.collaborators.length > 3" class="more">+{{ row.collaborators.length - 3 }}</i>
            </span>
            <span v-else class="dl-muted">—</span>
          </template>
        </el-table-column>
        <el-table-column label="操作" width="150" fixed="right">
          <template #default="{ row }">
            <div class="dl-row-ops">
              <template v-if="isRecycle">
                <button class="dl-mini-btn" @click.stop="handleRestore(row)">恢复</button>
                <button class="dl-mini-btn danger" @click.stop="handlePurge(row)">彻底删除</button>
              </template>
              <template v-else>
              <button class="bi-icon-btn" :class="{ active: isFav(row.id) }" :title="isFav(row.id) ? '取消收藏' : '收藏'" @click.stop="toggleFavorite(row)">
                <el-icon><StarFilled v-if="isFav(row.id)" /><Star v-else /></el-icon>
              </button>
              <button v-if="row.canEdit !== false" class="bi-icon-btn" title="编辑" @click.stop="openEditor(row)"><el-icon><Edit /></el-icon></button>
              <el-dropdown trigger="click" @command="(cmd: string) => runAction(cmd, row)">
                <button class="bi-icon-btn"><el-icon><MoreFilled /></el-icon></button>
                <template #dropdown>
                  <el-dropdown-menu>
                    <el-dropdown-item command="view">查看</el-dropdown-item>
                    <el-dropdown-item v-if="row.canEdit !== false" command="preview">预览草稿</el-dropdown-item>
                    <el-dropdown-item command="duplicate">复制看板</el-dropdown-item>
                    <el-dropdown-item command="history">版本历史</el-dropdown-item>
                    <el-dropdown-item v-if="row.canManage !== false" command="perm">权限协作</el-dropdown-item>
                    <el-dropdown-item v-if="row.canManage !== false && row.status === 2" command="share">分享看板</el-dropdown-item>
                    <el-dropdown-item v-if="row.canManage !== false && row.status !== 2" command="publish" divided>发布上线</el-dropdown-item>
                    <el-dropdown-item v-else-if="row.canManage !== false" command="unpublish">下线</el-dropdown-item>
                    <el-dropdown-item v-if="row.canManage !== false" command="delete" divided>删除看板</el-dropdown-item>
                  </el-dropdown-menu>
                </template>
              </el-dropdown>
              </template>
            </div>
          </template>
        </el-table-column>
      </el-table>
    </section>

    <div v-if="total > query.size" class="dl-pager">
      <el-pagination
        v-model:current-page="query.current"
        v-model:page-size="query.size"
        :total="total"
        :page-sizes="[12, 24, 48]"
        layout="total, sizes, prev, pager, next"
        background
        @change="load"
      />
    </div>

    <!-- ==================== 版本历史抽屉 ==================== -->
    <el-drawer v-model="historyDialog" :title="`版本历史 · ${historyFor?.name || ''}`" size="600px" append-to-body>
      <div v-if="historyFor" v-loading="historyLoading" class="vh-wrap">
        <div v-if="!historyLoading && !historyRows.length" class="dl-empty slim">
          <div class="dl-empty-icon"><el-icon :size="24"><Clock /></el-icon></div>
          <h3>暂无发布记录</h3>
          <p>在编辑器中点击「发布上线」后，会自动生成不可变版本快照。</p>
        </div>
        <template v-else>
          <div class="vh-list">
            <div
              v-for="(v, idx) in historyRows"
              :key="v.id"
              class="vh-item"
              :class="{ active: activeVersionId === v.id }"
              @click="selectVersion(v)"
            >
              <div class="vh-item-head">
                <span class="vh-no">v{{ v.version }}</span>
                <span v-if="idx === 0 && historyFor.status === 2" class="bi-badge green">最新上线</span>
                <span v-else-if="idx === 0" class="bi-badge amber">最新快照</span>
                <span v-else class="bi-badge gray">历史版本</span>
                <span class="vh-time">{{ formatTime(v.createTime) }}</span>
              </div>
              <div class="vh-meta">
                <span class="dl-person"><i>{{ initial(v.publisherName || v.createBy) }}</i>{{ v.publisherName || v.createBy || '-' }}</span>
              </div>
              <p class="vh-note">{{ v.remark || '（未填写发布说明）' }}</p>
              <div class="vh-ops" @click.stop>
                <button class="dl-mini-btn" @click="viewSnapshot(v)"><el-icon><View /></el-icon>查看快照</button>
                <button class="dl-mini-btn" @click="selectVersion(v)"><el-icon><DataAnalysis /></el-icon>查看变更</button>
                <button v-if="historyFor?.canManage !== false" class="dl-mini-btn primary" @click="rollback(historyFor, v)"><el-icon><RefreshLeft /></el-icon>回滚为草稿</button>
              </div>
            </div>
          </div>

          <!-- 变更对比 -->
          <div v-if="activeVersion" class="vh-diff bi-panel">
            <div class="vh-diff-head">
              <div>
                <h4>版本变更 {{ diffBase ? `v${diffBase.version} → v${activeVersion.version}` : `v${activeVersion.version} 快照` }}</h4>
                <p>发布人 {{ activeVersion.publisherName || activeVersion.createBy || '-' }} · {{ formatTime(activeVersion.createTime) }}</p>
              </div>
              <el-select v-if="diffBaseOptions.length" v-model="diffBaseId" size="small" style="width: 124px">
                <el-option v-for="o in diffBaseOptions" :key="o.id" :label="`对比 v${o.version}`" :value="o.id" />
              </el-select>
            </div>
            <div class="vh-stats">
              <div class="vh-stat"><b>{{ activeVersionStats.items }}</b><span>组件</span></div>
              <div class="vh-stat"><b>{{ activeVersionStats.boards }}</b><span>标签页</span></div>
              <div class="vh-stat"><b>{{ activeVersionStats.pages }}</b><span>页面</span></div>
              <div class="vh-stat"><b>{{ activeVersionStats.canvas }}</b><span>画布</span></div>
            </div>
            <div v-if="!diffBase" class="dl-muted vh-diff-empty">这是首个版本，没有可对比的基线版本。</div>
            <template v-else>
              <div v-if="!diffRows.length" class="vh-same"><el-icon><CircleCheck /></el-icon> 两版配置一致</div>
              <table v-else class="vh-diff-table">
                <thead><tr><th style="width: 140px">对象</th><th style="width: 72px">变更</th><th>说明</th></tr></thead>
                <tbody>
                  <tr v-for="(d, i) in diffRows" :key="i">
                    <td>{{ d.object }}</td>
                    <td><span class="bi-badge" :class="d.kind === 'add' ? 'green' : d.kind === 'remove' ? 'red' : 'blue'">{{ d.kind === 'add' ? '新增' : d.kind === 'remove' ? '删除' : '修改' }}</span></td>
                    <td>{{ d.desc }}</td>
                  </tr>
                </tbody>
              </table>
            </template>
            <p class="vh-rollback-tip"><el-icon><InfoFilled /></el-icon>回滚不会直接覆盖线上：将以所选历史版本为基线生成新草稿，确认调整后再次发布才会生成新版本。</p>
          </div>
        </template>
      </div>
    </el-drawer>

    <!-- ==================== 新建 / 编辑看板 ==================== -->
    <el-dialog v-model="dialogVisible" :title="isEdit ? '编辑看板' : '新建看板'" width="540px" destroy-on-close>
      <el-form ref="formRef" :model="form" :rules="formRules" label-width="86px">
        <el-form-item label="看板名称" prop="name">
          <el-input v-model="form.name" placeholder="如：销售经营分析看板" />
        </el-form-item>
        <el-form-item label="描述">
          <el-input v-model="form.description" type="textarea" :rows="2" placeholder="看板用途与阅读对象（可选）" />
        </el-form-item>
        <el-form-item label="画布尺寸">
          <el-select v-model="form.canvasPreset" style="width: 100%" @change="onPresetChange">
            <el-option v-for="p in canvasPresets" :key="p.value" :label="p.label" :value="p.value" />
          </el-select>
        </el-form-item>
        <el-row :gutter="12">
          <el-col :span="12">
            <el-form-item label="宽度"><el-input-number v-model="form.canvasWidth" :min="375" :max="7680" controls-position="right" style="width: 100%" /></el-form-item>
          </el-col>
          <el-col :span="12">
            <el-form-item label="高度"><el-input-number v-model="form.canvasHeight" :min="300" :max="4320" controls-position="right" style="width: 100%" /></el-form-item>
          </el-col>
        </el-row>
      </el-form>
      <template #footer>
        <el-button @click="dialogVisible = false">取消</el-button>
        <el-button type="primary" :loading="submitting" @click="submit">{{ isEdit ? '保存' : '创建并进入编辑' }}</el-button>
      </template>
    </el-dialog>

    <ShareDialog v-model="shareDialog" :dashboard-id="shareTarget?.id || ''" :dashboard-name="shareTarget?.name" />

    <!-- ==================== 权限协作 ==================== -->
    <el-dialog v-model="collabDialog" title="权限协作" width="580px" append-to-body>
      <div v-if="collabTarget" class="dl-collab">
        <div class="dl-collab-head">
          <span class="dl-collab-name">{{ collabTarget.name }}</span>
          <span class="dl-muted">资源管理员：{{ collabTarget.adminName || '-' }} · 项目空间：{{ collabTarget.projectName || '未关联' }}</span>
        </div>
        <div class="dl-collab-add">
          <el-input v-model="collabUsername" placeholder="输入用户名，如 lisi" style="flex: 1" @keyup.enter="saveCollab" />
          <el-select v-model="collabRole" style="width: 116px">
            <el-option value="EDITOR" label="可编辑" />
            <el-option value="VIEWER" label="仅查看" />
          </el-select>
          <el-button type="primary" :loading="collabSaving" @click="saveCollab">添加成员</el-button>
        </div>
        <el-table :data="collabs" size="small" style="margin-top: 12px">
          <el-table-column label="成员" min-width="160">
            <template #default="{ row }">
              <span class="dl-person"><i>{{ initial(row.username) }}</i>{{ row.username || row.userId }}</span>
            </template>
          </el-table-column>
          <el-table-column label="角色" width="100">
            <template #default="{ row }">
              <span class="bi-badge" :class="row.role === 'EDITOR' ? 'blue' : 'gray'">{{ row.role === 'EDITOR' ? '可编辑' : '仅查看' }}</span>
            </template>
          </el-table-column>
          <el-table-column label="操作" width="80">
            <template #default="{ row }">
              <el-button link type="danger" size="small" @click="removeCollab(row)">移除</el-button>
            </template>
          </el-table-column>
        </el-table>
        <el-empty v-if="!collabs.length" description="暂未添加协作成员" :image-size="56" />
      </div>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage, ElMessageBox } from 'element-plus'
import type { FormInstance, FormRules } from 'element-plus'
import {
  Bottom, CircleCheck, Clock, Coin, CopyDocument, DataAnalysis, Delete, Edit, Grid, InfoFilled, MoreFilled, Plus, Refresh,
  RefreshLeft, Search, Star, StarFilled, Tickets, Top, User, View, Share } from '@element-plus/icons-vue'
import {
  addCollaborator, createDashboard, dashboardVersions, deleteDashboard, duplicateDashboard, favoriteDashboard, listCollaborators,
  myFavoriteDashboards, pageDashboards, pageRecycleDashboards, publishDashboard, purgeDashboard, removeCollaborator,
  restoreDashboard, rollbackDashboard, unfavoriteDashboard, unpublishDashboard, updateDashboard, versionDetail,
} from '@/api/visual'
import ShareDialog from './ShareDialog.vue'
import type { VisualDashboard, VisualDashboardVersion } from '@/types'

const router = useRouter()

/* ==================== 列表 ==================== */
const loading = ref(false)
const list = ref<VisualDashboard[]>([])
const total = ref(0)
const favoriteIds = ref<string[]>([])
const viewMode = ref<'card' | 'table'>('card')
const query = reactive<Record<string, any>>({ current: 1, size: 12, keyword: '', scope: 'ALL' })
const isRecycle = computed(() => query.scope === 'RECYCLE')

function switchScope(scope: string) {
  query.scope = scope
  query.current = 1
  void load()
}
async function load() {
  loading.value = true
  try {
    const data = isRecycle.value
      ? await pageRecycleDashboards({ current: query.current, size: query.size, keyword: query.keyword })
      : await pageDashboards({ ...query })
    list.value = data.records || []
    total.value = Number(data.total || 0)
  } finally {
    loading.value = false
  }
}
async function refreshFavorites() {
  try { favoriteIds.value = (await myFavoriteDashboards()) ?? [] } catch { favoriteIds.value = [] }
}
function isFav(id?: string) { return !!id && favoriteIds.value.includes(id) }
async function toggleFavorite(row: VisualDashboard) {
  if (!row.id) return
  if (isFav(row.id)) await unfavoriteDashboard(row.id)
  else await favoriteDashboard(row.id)
  await refreshFavorites()
  if (query.scope === 'FAVORITE') void load()
}

/* ==================== 展示辅助 ==================== */
const TONES = ['blue', 'teal', 'violet', 'amber', 'rose']
function toneOf(row: VisualDashboard): string {
  const s = row.id || row.name || ''
  let h = 0
  for (let i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) % 9973
  return TONES[h % TONES.length]
}
function initial(name?: string): string {
  return name ? String(name).trim().charAt(0).toUpperCase() : '?'
}
function displayEditor(row: VisualDashboard): string {
  const v = row.lastEditor && row.lastEditor !== '-' ? row.lastEditor : (row.createByName || row.adminName || '-')
  return v || '-'
}
function formatTime(value?: string): string {
  if (!value) return '—'
  const d = new Date(value)
  if (isNaN(d.getTime())) return value
  const pad = (n: number) => String(n).padStart(2, '0')
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`
}

/* ==================== 导航 ==================== */
function openEditor(row: VisualDashboard) {
  if (row.canEdit === false) {
    ElMessage.warning('你没有编辑该看板的权限')
    return
  }
  void router.push({ name: 'VisualDashboardEdit', params: { id: row.id } })
}
function openView(row: VisualDashboard, draft = false) {
  const { href } = router.resolve({ name: 'VisualDashboardView', params: { id: row.id }, query: draft ? { preview: 'draft' } : {} })
  window.open(href, '_blank')
}
function openCard(row: VisualDashboard) {
  if (isRecycle.value) return
  if (row.status === 2 || row.canEdit === false) openView(row)
  else openEditor(row)
}
function runAction(cmd: string, row: VisualDashboard) {
  if (cmd === 'edit') openEditor(row)
  else if (cmd === 'view') openView(row)
  else if (cmd === 'preview') openView(row, true)
  else if (cmd === 'duplicate') void handleDuplicate(row)
  else if (cmd === 'share') openShare(row)
  else if (cmd === 'perm') void openCollab(row)
  else if (cmd === 'history') void openHistory(row)
  else if (cmd === 'publish') void handlePublish(row)
  else if (cmd === 'unpublish') void handleUnpublish(row)
  else if (cmd === 'delete') void handleDelete(row)
}

/* ==================== 新建 / 编辑 ==================== */
const dialogVisible = ref(false)
const submitting = ref(false)
const isEdit = ref(false)
const formRef = ref<FormInstance>()
const form = reactive<any>({ name: '', description: '', canvasPreset: '1920x1080', canvasWidth: 1920, canvasHeight: 1080 })
const formRules = computed<FormRules>(() => ({ name: [{ required: true, message: '请输入看板名称', trigger: 'blur' }] }))
const canvasPresets = [
  { label: 'PC 看板 1920×1080', value: '1920x1080', width: 1920, height: 1080 },
  { label: '宽屏看板 1920×1200', value: '1920x1200', width: 1920, height: 1200 },
  { label: '标准报表 1440×900', value: '1440x900', width: 1440, height: 900 },
  { label: '数据大屏 3840×2160', value: '3840x2160', width: 3840, height: 2160 },
  { label: '移动端 375×667', value: '375x667', width: 375, height: 667 },
]
function onPresetChange(val: string) {
  const p = canvasPresets.find((x) => x.value === val)
  if (p) { form.canvasWidth = p.width; form.canvasHeight = p.height }
}
function openCreate() {
  isEdit.value = false
  Object.assign(form, { id: undefined, name: '', description: '', canvasPreset: '1920x1080', canvasWidth: 1920, canvasHeight: 1080 })
  dialogVisible.value = true
}
async function submit() {
  await formRef.value?.validate()
  submitting.value = true
  try {
    const payload = {
      name: form.name,
      description: form.description,
      layout: JSON.stringify({ canvasWidth: form.canvasWidth, canvasHeight: form.canvasHeight, canvasBg: '#f3f6fc', globalFilters: [] }),
      refreshInterval: 60,
      status: 1,
    }
    if (isEdit.value && form.id) {
      await updateDashboard({ id: form.id, ...payload })
      ElMessage.success('已保存')
      dialogVisible.value = false
      void load()
    } else {
      const id = await createDashboard(payload)
      ElMessage.success('看板已创建')
      dialogVisible.value = false
      void router.push({ name: 'VisualDashboardEdit', params: { id } })
    }
  } catch (e: any) {
    ElMessage.error(e?.message || '操作失败')
  } finally {
    submitting.value = false
  }
}

async function handleDuplicate(row: VisualDashboard) {
  if (!row.id) return
  try {
    const id = await duplicateDashboard(row.id)
    ElMessage.success(`已创建「${row.name || '看板'}」副本`)
    void load()
    if (id) void router.push({ name: 'VisualDashboardEdit', params: { id } })
  } catch (e: any) {
    ElMessage.error(e?.message || '复制失败')
  }
}

/* ==================== 发布 / 下线 / 删除 ==================== */
async function handlePublish(row: VisualDashboard) {
  let remark = ''
  try {
    const res = await ElMessageBox.prompt('填写本次发布说明（可选）', `发布「${row.name}」`, {
      confirmButtonText: '确认发布', cancelButtonText: '取消', inputType: 'textarea',
    })
    remark = res.value || ''
  } catch { return }
  submitting.value = true
  try {
    const v = await publishDashboard(row.id!, remark)
    ElMessage.success(`已发布，版本号 v${v}`)
    void load()
  } finally { submitting.value = false }
}
async function handleUnpublish(row: VisualDashboard) {
  try {
    await ElMessageBox.confirm(`确认下线看板「${row.name}」？下线后查看端将不再展示该看板。`, '下线看板', { type: 'warning' })
  } catch { return }
  await unpublishDashboard(row.id!)
  ElMessage.success('已下线')
  void load()
}
async function handleDelete(row: VisualDashboard) {
  try {
    await ElMessageBox.confirm(`确认删除看板「${row.name}」？删除后会移入回收站，可在回收站中恢复或彻底删除。`, '删除看板', { type: 'warning' })
  } catch { return }
  await deleteDashboard(row.id!)
  ElMessage.success('已移入回收站')
  void load()
}
async function handleRestore(row: VisualDashboard) {
  if (!row.id) return
  try {
    await restoreDashboard(row.id)
    ElMessage.success(`已恢复看板「${row.name || ''}」`)
    void load()
  } catch (e: any) {
    ElMessage.error(e?.message || '恢复失败')
  }
}
async function handlePurge(row: VisualDashboard) {
  if (!row.id) return
  try {
    await ElMessageBox.confirm(`确认彻底删除看板「${row.name}」？其组件、标签页与历史版本将被永久清除，且不可恢复。`, '彻底删除看板', { type: 'warning', confirmButtonText: '彻底删除' })
  } catch { return }
  try {
    await purgeDashboard(row.id)
    ElMessage.success('已彻底删除')
    void load()
  } catch (e: any) {
    ElMessage.error(e?.message || '彻底删除失败')
  }
}

/* ==================== 版本历史 / 快照 / diff ==================== */
const historyDialog = ref(false)
const historyLoading = ref(false)
const historyFor = ref<VisualDashboard | null>(null)
const historyRows = ref<VisualDashboardVersion[]>([])
const activeVersionId = ref('')
const diffBaseId = ref('')
const versionCache = ref<Record<string, VisualDashboardVersion>>({})

async function openHistory(row: VisualDashboard) {
  historyFor.value = row
  historyDialog.value = true
  historyLoading.value = true
  historyRows.value = []
  activeVersionId.value = ''
  versionCache.value = {}
  try {
    historyRows.value = (await dashboardVersions(row.id!)) ?? []
    if (historyRows.value.length) await selectVersion(historyRows.value[0])
  } finally {
    historyLoading.value = false
  }
}
const activeVersion = computed(() => historyRows.value.find((v) => v.id === activeVersionId.value) || null)
const diffBaseOptions = computed(() => {
  if (!activeVersion.value) return []
  return historyRows.value.filter((v) => (v.version || 0) < (activeVersion.value!.version || 0))
})
const diffBase = computed(() => diffBaseOptions.value.find((v) => v.id === diffBaseId.value) || null)

async function ensureVersionDetail(v: VisualDashboardVersion): Promise<VisualDashboardVersion> {
  if (v.id && versionCache.value[v.id]) return versionCache.value[v.id]
  const full = await versionDetail(v.id!)
  if (full.id) versionCache.value[full.id] = full
  return full
}
async function selectVersion(v: VisualDashboardVersion) {
  activeVersionId.value = v.id || ''
  const older = historyRows.value.find((x) => (x.version || 0) < (v.version || 0))
  diffBaseId.value = older?.id || ''
  const full = await ensureVersionDetail(v)
  const idx = historyRows.value.findIndex((x) => x.id === v.id)
  if (idx >= 0) historyRows.value[idx] = { ...historyRows.value[idx], itemsJson: full.itemsJson, boardsJson: full.boardsJson, pagesJson: full.pagesJson, layout: full.layout }
  if (diffBaseId.value) {
    const baseRow = historyRows.value.find((x) => x.id === diffBaseId.value)
    if (baseRow) await ensureVersionDetail(baseRow)
  }
}
function viewSnapshot(v: VisualDashboardVersion) {
  if (!historyFor.value?.id) return
  const { href } = router.resolve({ name: 'VisualDashboardView', params: { id: historyFor.value.id }, query: { versionId: v.id } })
  window.open(href, '_blank')
}
function parseArr(json?: string): any[] {
  if (!json) return []
  try { const v = JSON.parse(json); return Array.isArray(v) ? v : [] } catch { return [] }
}
const activeVersionStats = computed(() => {
  const v = activeVersion.value
  const layout = (() => { try { return JSON.parse(v?.layout || '{}') } catch { return {} } })()
  return {
    items: parseArr(v?.itemsJson).length,
    boards: parseArr(v?.boardsJson).length,
    pages: parseArr(v?.pagesJson).length,
    canvas: `${layout.canvasWidth || 1920}×${layout.canvasHeight || 1080}`,
  }
})
interface DiffRow { object: string; kind: 'add' | 'remove' | 'modify'; desc: string }
const diffRows = computed<DiffRow[]>(() => {
  const cur = activeVersion.value
  const base = diffBase.value
  if (!cur || !base) return []
  const rows: DiffRow[] = []
  const curItems = parseArr(cur.itemsJson)
  const baseItems = parseArr(base.itemsJson)
  const curMap = new Map<string, any>(curItems.map((i: any) => [i.id, i]))
  const baseMap = new Map<string, any>(baseItems.map((i: any) => [i.id, i]))
  for (const [id, it] of curMap) {
    const old: any = baseMap.get(id)
    const title = it.title || it.chartType || '组件'
    if (!old) {
      rows.push({ object: title, kind: 'add', desc: `新增 ${it.chartType || '组件'}「${title}」` })
      continue
    }
    const changes: string[] = []
    if (old.title !== it.title) changes.push(`标题「${old.title || '-'}」→「${it.title || '-'}」`)
    if (old.chartType !== it.chartType) changes.push(`图表类型 ${old.chartType} → ${it.chartType}`)
    if ((old.dataConfig || '') !== (it.dataConfig || '')) changes.push('数据配置（维度/指标/筛选）')
    if ((old.styleConfig || '') !== (it.styleConfig || '')) changes.push('样式/条件格式')
    if (old.posX !== it.posX || old.posY !== it.posY || old.width !== it.width || old.height !== it.height) changes.push('位置或尺寸')
    if ((old.visible ?? 1) !== (it.visible ?? 1)) changes.push(it.visible === 0 ? '组件隐藏' : '组件显示')
    if (old.boardId !== it.boardId) changes.push('所属标签页调整')
    if (changes.length) rows.push({ object: title, kind: 'modify', desc: changes.join('，') })
  }
  for (const [id, it] of baseMap) {
    if (!curMap.has(id)) rows.push({ object: it.title || '组件', kind: 'remove', desc: '组件已从看板移除' })
  }
  const curBoards = parseArr(cur.boardsJson)
  const baseBoards = parseArr(base.boardsJson)
  const cb = new Map<string, any>(curBoards.map((b: any) => [b.id, b]))
  const bb = new Map<string, any>(baseBoards.map((b: any) => [b.id, b]))
  for (const [id, b] of cb) {
    const old: any = bb.get(id)
    if (!old) rows.push({ object: b.boardName || '标签页', kind: 'add', desc: '新增标签页' })
    else if (old.boardName !== b.boardName) rows.push({ object: b.boardName || '标签页', kind: 'modify', desc: `标签页改名「${old.boardName}」→「${b.boardName}」` })
    else if ((old.status ?? 1) !== (b.status ?? 1)) rows.push({ object: b.boardName || '标签页', kind: 'modify', desc: b.status === 0 ? '标签页已隐藏' : '标签页取消隐藏' })
  }
  for (const [id, b] of bb) if (!cb.has(id)) rows.push({ object: b.boardName || '标签页', kind: 'remove', desc: '标签页已移除' })
  if ((cur.layout || '') !== (base.layout || '')) {
    const curFilters = (() => { try { return JSON.parse(cur.layout || '{}').globalFilters || [] } catch { return [] } })()
    const baseFilters = (() => { try { return JSON.parse(base.layout || '{}').globalFilters || [] } catch { return [] } })()
    if (JSON.stringify(curFilters) !== JSON.stringify(baseFilters)) rows.push({ object: '全局筛选', kind: 'modify', desc: `全局筛选器 ${baseFilters.length} 个 → ${curFilters.length} 个` })
  }
  return rows
})

async function rollback(row: VisualDashboard, v: VisualDashboardVersion) {
  try {
    await ElMessageBox.confirm(
      `将以 v${v.version} 为基线生成新草稿（不会直接改动线上版本），确认回滚吗？`,
      '回滚为草稿', { type: 'warning', confirmButtonText: '回滚为草稿', cancelButtonText: '取消' },
    )
  } catch { return }
  await rollbackDashboard(row.id!, v.id!)
  ElMessage.success(`已基于 v${v.version} 生成草稿，请进入编辑器调整后重新发布`)
  historyDialog.value = false
  void load()
}

/* ==================== 分享 / 权限协作 ==================== */
const shareDialog = ref(false)
const shareTarget = ref<VisualDashboard | null>(null)
function openShare(row: VisualDashboard) {
  shareTarget.value = row
  shareDialog.value = true
}
const collabDialog = ref(false)
const collabTarget = ref<VisualDashboard | null>(null)
const collabUsername = ref('')
const collabRole = ref<'EDITOR' | 'VIEWER'>('EDITOR')
const collabSaving = ref(false)
const collabs = ref<any[]>([])
async function openCollab(row: VisualDashboard) {
  collabTarget.value = row
  collabUsername.value = ''
  collabs.value = (await listCollaborators(row.id!)) ?? []
  collabDialog.value = true
}
async function saveCollab() {
  if (!collabUsername.value.trim() || !collabTarget.value?.id) return
  collabSaving.value = true
  try {
    await addCollaborator(collabTarget.value.id, collabUsername.value.trim(), collabRole.value)
    collabs.value = (await listCollaborators(collabTarget.value.id)) ?? []
    collabUsername.value = ''
    void load()
  } catch (e: any) {
    ElMessage.error(e?.message || '添加失败')
  } finally {
    collabSaving.value = false
  }
}
async function removeCollab(row: any) {
  if (!collabTarget.value?.id) return
  await removeCollaborator(collabTarget.value.id, row.userId)
  collabs.value = collabs.value.filter((c) => c.userId !== row.userId)
  void load()
}

onMounted(() => {
  void refreshFavorites()
  void load()
})
</script>

<style scoped>

.dl-page { display: flex; flex-direction: column; gap: 16px; }

/* ==================== 页头 ==================== */
.dl-head { display: flex; align-items: flex-end; justify-content: space-between; gap: 16px; }
.dl-head-text h1 { margin: 0 0 4px; font-size: 22px; font-weight: 700; letter-spacing: -0.3px; color: var(--bi-ink); }
.dl-head-text p { margin: 0; font-size: 13px; color: var(--bi-ink-3); }
.dl-head-actions { display: flex; align-items: center; gap: 8px; }
.dl-btn {
  display: inline-flex; align-items: center; gap: 5px; height: 34px; padding: 0 14px; border-radius: 9px;
  border: 1px solid var(--bi-border-strong); background: var(--bi-surface); color: var(--bi-ink-2);
  font-size: 13px; font-weight: 550; cursor: pointer; font-family: inherit; transition: all .15s ease;
}
.dl-btn:hover { border-color: var(--bi-primary); color: var(--bi-primary); background: var(--bi-primary-soft); }
.dl-btn.primary { background: var(--bi-primary); border-color: var(--bi-primary); color: #fff; box-shadow: 0 4px 12px -6px rgba(33, 93, 186, .55); }
.dl-btn.primary:hover { background: var(--bi-primary-hover); border-color: var(--bi-primary-hover); color: #fff; }

/* ==================== 工具栏 ==================== */
.dl-toolbar { display: flex; align-items: center; justify-content: space-between; gap: 12px; flex-wrap: wrap; }
.dl-toolbar-right { display: flex; align-items: center; gap: 8px; }
.seg-count { font-size: 10.5px; background: var(--bi-primary); color: #fff; border-radius: 8px; padding: 0 5px; height: 16px; line-height: 16px; margin-left: 4px; }
.dl-view-toggle > button { padding: 0 8px; }

/* ==================== 卡片 ==================== */
.dl-grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(286px, 1fr)); gap: 16px; min-height: 200px; }
.dl-card {
  display: flex; flex-direction: column; background: var(--bi-surface); border: 1px solid var(--bi-border);
  border-radius: 14px; overflow: hidden; cursor: pointer; box-shadow: var(--bi-shadow-1);
  transition: transform .16s ease, box-shadow .16s ease, border-color .16s ease;
}
.dl-card:hover { transform: translateY(-2px); box-shadow: var(--bi-shadow-2); border-color: var(--bi-border-strong); }

.dl-card-cover {
  position: relative; height: 104px; padding: 12px 14px; display: flex; flex-direction: column; justify-content: space-between;
  overflow: hidden;
}
.dl-cover-top { position: relative; z-index: 1; display: flex; align-items: flex-start; justify-content: space-between; }
.dl-cover-bottom { position: relative; z-index: 1; display: flex; align-items: center; }
.dl-cover-bottom .bi-badge { background: rgba(255, 255, 255, .93); box-shadow: 0 2px 6px rgba(15, 23, 42, .12); }
.dl-card-cover::after {
  content: ''; position: absolute; right: -24px; bottom: -46px; width: 130px; height: 130px; border-radius: 50%;
  background: rgba(255, 255, 255, .16); pointer-events: none;
}
.dl-card-cover::before {
  content: ''; position: absolute; right: 54px; bottom: -30px; width: 66px; height: 66px; border-radius: 50%;
  background: rgba(255, 255, 255, .13); pointer-events: none;
}
.dl-card-cover.tone-blue { background: linear-gradient(135deg, #2f6ac4, #5b93dd); }
.dl-card-cover.tone-teal { background: linear-gradient(135deg, #187a8c, #3f9dae); }
.dl-card-cover.tone-violet { background: linear-gradient(135deg, #5b46b8, #8a74dc); }
.dl-card-cover.tone-amber { background: linear-gradient(135deg, #b97a24, #dea04a); }
.dl-card-cover.tone-rose { background: linear-gradient(135deg, #b04d64, #d38092); }
.dl-cover-ico {
  width: 42px; height: 42px; border-radius: 12px; display: flex; align-items: center; justify-content: center;
  background: rgba(255, 255, 255, .2); color: #fff; backdrop-filter: blur(2px); position: relative; z-index: 1;
}
.dl-star {
  width: 28px; height: 28px; border-radius: 8px; border: none;
  background: rgba(255, 255, 255, .2); color: #fff; cursor: pointer;
  display: inline-flex; align-items: center; justify-content: center; opacity: .88; transition: all .15s ease;
}
.dl-card:hover .dl-star, .dl-star.active { opacity: 1; }
.dl-star:hover { background: rgba(255, 255, 255, .36); transform: scale(1.05); }
.dl-star.active { color: #ffe17a; background: rgba(255, 255, 255, .28); }

.dl-card-body { padding: 13px 14px 12px; display: flex; flex-direction: column; gap: 8px; flex: 1; }
.dl-card-title-row { display: flex; align-items: center; gap: 6px; }
.dl-card-title { margin: 0; font-size: 14.5px; font-weight: 650; color: var(--bi-ink); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.dl-card-desc { margin: 0; font-size: 12px; color: var(--bi-ink-3); line-height: 1.5; min-height: 18px; display: -webkit-box; -webkit-line-clamp: 1; -webkit-box-orient: vertical; overflow: hidden; }
.dl-datasets { display: flex; align-items: center; gap: 5px; flex-wrap: wrap; min-height: 22px; }
.dl-ds-chip {
  display: inline-flex; align-items: center; gap: 3px; height: 22px; padding: 0 7px; border-radius: 6px;
  background: var(--bi-surface-3); color: var(--bi-ink-2); font-size: 11px; max-width: 128px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis;
}
.dl-ds-chip.small { height: 20px; font-size: 10.5px; margin-right: 4px; }
.dl-ds-more { font-size: 11px; color: var(--bi-ink-3); }
.dl-ds-empty { font-size: 11px; color: var(--bi-ink-3); }

.dl-card-foot { display: flex; align-items: center; justify-content: space-between; gap: 8px; padding-top: 10px; border-top: 1px solid var(--bi-border); margin-top: auto; }
.dl-card-people { display: flex; align-items: center; gap: 7px; min-width: 0; }
.dl-avatar { width: 26px; height: 26px; border-radius: 50%; display: inline-flex; align-items: center; justify-content: center; background: var(--bi-primary-soft); color: var(--bi-primary); font-size: 11.5px; font-weight: 700; flex: none; }
.dl-people-text { display: flex; flex-direction: column; min-width: 0; line-height: 1.25; }
.dl-editor { font-size: 12px; font-weight: 550; color: var(--bi-ink-2); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; max-width: 100px; }
.dl-time { font-size: 10.5px; color: var(--bi-ink-3); white-space: nowrap; }
.dl-card-actions { display: flex; align-items: center; gap: 2px; }
.dl-mini-btn {
  display: inline-flex; align-items: center; gap: 3px; height: 26px; padding: 0 8px; border-radius: 7px;
  border: 1px solid transparent; background: transparent; color: var(--bi-ink-2); font-size: 11.5px; font-weight: 550;
  cursor: pointer; font-family: inherit; transition: all .14s ease;
}
.dl-mini-btn:hover { background: var(--bi-primary-soft); color: var(--bi-primary); }
.dl-mini-btn.primary { background: var(--bi-primary-soft); color: var(--bi-primary); }
.dl-mini-btn.primary:hover { background: var(--bi-primary); color: #fff; }

.dl-empty { grid-column: 1 / -1; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 8px; padding: 52px 20px; text-align: center; }
.dl-empty.slim { border: none; box-shadow: none; padding: 26px 10px; }
.dl-empty-icon { width: 56px; height: 56px; border-radius: 16px; background: var(--bi-primary-soft); color: var(--bi-primary); display: flex; align-items: center; justify-content: center; margin-bottom: 4px; }
.dl-empty h3 { margin: 0; font-size: 15px; font-weight: 650; color: var(--bi-ink); }
.dl-empty p { margin: 0 0 8px; font-size: 12.5px; color: var(--bi-ink-3); max-width: 360px; line-height: 1.6; }

/* ==================== 列表视图 ==================== */
.dl-table-wrap { padding: 6px 14px 12px; overflow: hidden; }
.dl-table-wrap :deep(.el-table) { border-radius: 10px; }
.dl-name-cell { display: flex; align-items: center; gap: 9px; cursor: pointer; }
.dl-name-ico { width: 30px; height: 30px; border-radius: 8px; background: var(--bi-primary-soft); color: var(--bi-primary); display: inline-flex; align-items: center; justify-content: center; flex: none; }
.dl-name-text { display: flex; flex-direction: column; min-width: 0; line-height: 1.35; }
.dl-name { font-size: 13px; font-weight: 600; color: var(--bi-ink); }
.dl-desc { font-size: 11.5px; color: var(--bi-ink-3); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; max-width: 260px; }
.dl-person { display: inline-flex; align-items: center; gap: 5px; font-size: 12.5px; color: var(--bi-ink-2); }
.dl-person i { width: 22px; height: 22px; border-radius: 50%; background: var(--bi-primary-soft); color: var(--bi-primary); font-style: normal; font-size: 11px; font-weight: 700; display: inline-flex; align-items: center; justify-content: center; flex: none; }
.dl-avatar-stack { display: inline-flex; padding-left: 4px; }
.dl-avatar-stack i { width: 22px; height: 22px; border-radius: 50%; background: var(--bi-teal-soft); color: var(--bi-teal); font-style: normal; font-size: 10.5px; font-weight: 700; display: inline-flex; align-items: center; justify-content: center; margin-left: -5px; border: 2px solid var(--bi-surface); }
.dl-avatar-stack i.more { background: var(--bi-surface-3); color: var(--bi-ink-3); }
.dl-row-ops { display: flex; align-items: center; gap: 2px; }
.dl-muted { font-size: 12px; color: var(--bi-ink-3); }
.dl-pager { display: flex; justify-content: flex-end; }

/* ==================== 版本历史抽屉 ==================== */
.vh-wrap { display: flex; flex-direction: column; gap: 14px; }
.vh-list { display: flex; flex-direction: column; gap: 8px; }
.vh-item { border: 1px solid var(--bi-border); border-radius: 11px; padding: 11px 12px; cursor: pointer; background: var(--bi-surface); transition: all .15s ease; }
.vh-item:hover { border-color: var(--bi-border-strong); }
.vh-item.active { border-color: var(--bi-primary); box-shadow: 0 0 0 2px var(--bi-primary-ring); }
.vh-item-head { display: flex; align-items: center; gap: 8px; }
.vh-no { font-size: 14px; font-weight: 700; color: var(--bi-ink); font-variant-numeric: tabular-nums; }
.vh-time { margin-left: auto; font-size: 11px; color: var(--bi-ink-3); }
.vh-meta { margin-top: 5px; }
.vh-note { margin: 6px 0 8px; font-size: 12px; color: var(--bi-ink-2); line-height: 1.5; }
.vh-ops { display: flex; gap: 4px; flex-wrap: wrap; }
.vh-diff { padding: 12px 14px; box-shadow: none; }
.vh-diff-head { display: flex; align-items: flex-start; justify-content: space-between; gap: 8px; margin-bottom: 10px; }
.vh-diff-head h4 { margin: 0 0 2px; font-size: 13px; font-weight: 650; color: var(--bi-ink); }
.vh-diff-head p { margin: 0; font-size: 11.5px; color: var(--bi-ink-3); }
.vh-stats { display: grid; grid-template-columns: repeat(4, 1fr); gap: 6px; margin-bottom: 10px; }
.vh-stat { background: var(--bi-surface-2); border-radius: 8px; padding: 7px 8px; display: flex; flex-direction: column; gap: 1px; }
.vh-stat b { font-size: 13px; font-weight: 650; color: var(--bi-ink); font-variant-numeric: tabular-nums; }
.vh-stat span { font-size: 10.5px; color: var(--bi-ink-3); }
.vh-diff-empty { padding: 8px 2px; }
.vh-same { display: flex; align-items: center; gap: 5px; font-size: 12px; color: var(--bi-success); padding: 6px 0; }
.vh-diff-table { width: 100%; border-collapse: collapse; font-size: 12px; }
.vh-diff-table th { text-align: left; font-weight: 600; font-size: 11px; color: var(--bi-ink-3); padding: 6px 6px; border-bottom: 1px solid var(--bi-border); }
.vh-diff-table td { padding: 7px 6px; border-bottom: 1px solid var(--bi-border); color: var(--bi-ink-2); vertical-align: top; line-height: 1.5; }
.vh-diff-table tr:last-child td { border-bottom: none; }
.vh-rollback-tip { display: flex; gap: 5px; align-items: flex-start; margin: 10px 0 0; padding: 8px 10px; border-radius: 8px; background: var(--bi-warning-soft); color: var(--bi-warning); font-size: 11.5px; line-height: 1.55; }

/* ==================== 协作弹窗 ==================== */
.dl-collab-head { display: flex; flex-direction: column; gap: 2px; margin-bottom: 12px; }
.dl-collab-name { font-size: 14px; font-weight: 650; color: var(--bi-ink); }
.dl-collab-add { display: flex; align-items: center; gap: 8px; }

@media (max-width: 768px) {
  .dl-head { flex-direction: column; align-items: flex-start; }
  .dl-toolbar-right { width: 100%; flex-wrap: wrap; }
}

.dl-mini-btn.danger { color: var(--bi-danger, #dc2626); border-color: rgba(220, 38, 38, .28); }
.dl-mini-btn.danger:hover { background: rgba(220, 38, 38, .08); border-color: var(--bi-danger, #dc2626); }
</style>