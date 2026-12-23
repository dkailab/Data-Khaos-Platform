import request, { del, get, post, put } from './request'
import type {
  AdhocExecuteResponse,
  AdhocQueryRequest,
  DashboardBoard,
  PageResult,
  QueryResult,
  VisualAdhocHistory,
  VisualAdhocQuery,
  VisualBoard,
  VisualDashboard,
  VisualDashboardItem,
  VisualDashboardVersion,
} from '@/types'

/** 分页查询仪表板 */
export function pageDashboards(params: Record<string, any>) {
  return get<PageResult<VisualDashboard>>('/visual/dashboard/page', params)
}

/** 看板协作成员 */
export interface DashboardCollaborator { id: string; dashboardId: string; userId: string; username?: string; role?: string }
export function listCollaborators(dashboardId: string) {
  return get<DashboardCollaborator[]>(`/visual/dashboard/${dashboardId}/collaborators`)
}
export function addCollaborator(dashboardId: string, username: string, role: 'EDITOR' | 'VIEWER') {
  return post<DashboardCollaborator>(`/visual/dashboard/${dashboardId}/collaborators`, { username, role })
}
export function removeCollaborator(dashboardId: string, userId: string) {
  return del<boolean>(`/visual/dashboard/${dashboardId}/collaborators/${userId}`)
}

/** 收藏 / 取消收藏 */
export function favoriteDashboard(id: string) {
  return post<boolean>(`/visual/dashboard/${id}/favorite`)
}
export function unfavoriteDashboard(id: string) {
  return del<boolean>(`/visual/dashboard/${id}/favorite`)
}
/** 我收藏的看板 ID */
export function myFavoriteDashboards() {
  return get<string[]>('/visual/dashboard/favorite/mine')
}

/** 回收站看板分页 */
export function pageRecycleDashboards(params: Record<string, any>) {
  return get<PageResult<VisualDashboard>>('/visual/dashboard/recycle/page', params)
}
/** 从回收站恢复看板 */
export function restoreDashboard(id: string) {
  return post<void>(`/visual/dashboard/${id}/restore`)
}
/** 彻底删除回收站中的看板 */
export function purgeDashboard(id: string) {
  return del<void>(`/visual/dashboard/${id}/purge`)
}

/** 看板页面（多标签页） */
export interface DashboardPage {
  id: string
  dashboardId: string
  pageName?: string
  pageCode?: string
  sortOrder?: number
  canvasWidth?: number
  canvasHeight?: number
  canvasBg?: string
  status?: number
}

/** 看板查看态：默认只读最新发布快照（draft=true 草稿预览；versionId=历史版本快照） */
export interface DashboardViewData {
  viewMode: 'PUBLISHED' | 'VERSION' | 'DRAFT' | 'LEGACY' | 'UNPUBLISHED'
  dashboard: VisualDashboard
  boards: DashboardBoard[]
  pages: DashboardPage[]
  items: VisualDashboardItem[]
  publishedVersion?: number
  publishedAt?: string
  publishNote?: string
  latestVersion?: number
  shared?: boolean
}

export function viewDashboard(id: string, params?: { draft?: boolean; versionId?: string }) {
  return get<DashboardViewData>(`/visual/dashboard/${id}/view`, params)
}

/** 草稿批量保存（单事务）：看板元信息 + 分析板 + 组件 + 移除项 */
export interface DraftSavePayload {
  name?: string
  description?: string
  layout?: string
  refreshInterval?: number
  projectId?: string
  boards: any[]
  items: any[]
  removedBoardIds?: string[]
  removedItemIds?: string[]
}
export interface DraftSaveResult {
  boards: VisualBoard[]
  items: VisualDashboardItem[]
  boardIdMap: Record<string, string>
  itemIdMap: Record<string, string>
}
export function saveDraft(dashboardId: string, data: DraftSavePayload) {
  return post<DraftSaveResult>(`/visual/dashboard/${dashboardId}/draft`, data)
}

/** 受控分享 */
export interface DashboardShare {
  id: string
  dashboardId: string
  token: string
  hasPassword: boolean
  expireAt?: string
  revoked: boolean
  createBy?: string
  creatorName?: string
  createTime?: string
}
export interface ShareMeta {
  valid: boolean
  reason?: string
  dashboardName?: string
  hasPassword: boolean
  expireAt?: string
  creatorName?: string
  publishedVersion?: number
}
export function createShare(data: { dashboardId: string; expireDays?: number; password?: string }) {
  return post<DashboardShare>('/visual/share', data)
}
export function listShares(dashboardId: string) {
  return get<DashboardShare[]>(`/visual/dashboard/${dashboardId}/shares`)
}
export function revokeShare(shareId: string) {
  return del<void>(`/visual/share/${shareId}`)
}
export function getShareMeta(token: string) {
  return get<ShareMeta>(`/visual/share/${token}/meta`)
}
export function getShareView(token: string, password?: string) {
  return get<DashboardViewData>(`/visual/share/${token}/view`, password ? { password } : undefined)
}
export function executeShareItem(token: string, itemId: string, password?: string, filters?: string, bizDate?: string) {
  return post<QueryResult>(`/visual/share/${token}/item/${itemId}/execute`, undefined, { params: { password, filters, bizDate } })
}
export function drillShareItem(token: string, itemId: string, data: ItemDrillRequest, password?: string) {
  return post<QueryResult>(`/visual/share/${token}/item/${itemId}/drill`, data, { params: { password } })
}
export async function exportShareOrderDrill(token: string, itemId: string, data: ItemDrillRequest, password?: string) {
  const response = await request.post<string>(`/visual/share/${token}/item/${itemId}/drill/export`, data, {
    responseType: 'text',
    params: password ? { password } : undefined,
  })
  const contentType = response.headers['content-type']
  if (typeof contentType === 'string' && contentType.startsWith('text/csv')) {
    return response.data.replace(/^\uFEFF/, '')
  }
  throw new Error('导出失败，请重试')
}
export function listDashboardPages(dashboardId: string) {
  return get<DashboardPage[]>(`/visual/dashboard/${dashboardId}/pages`)
}
export function createDashboardPage(dashboardId: string, body: Partial<DashboardPage>) {
  return post<DashboardPage>(`/visual/dashboard/${dashboardId}/pages`, body)
}
export function updateDashboardPage(dashboardId: string, pageId: string, body: Partial<DashboardPage>) {
  return put<DashboardPage>(`/visual/dashboard/${dashboardId}/pages/${pageId}`, body)
}
export function deleteDashboardPage(dashboardId: string, pageId: string) {
  return del<boolean>(`/visual/dashboard/${dashboardId}/pages/${pageId}`)
}

/** 仪表板详情 */
export function getDashboard(id: string) {
  return get<VisualDashboard>(`/visual/dashboard/${id}`)
}

/** 新增仪表板（返回新仪表板ID） */
export function createDashboard(data: VisualDashboard) {
  return post<string>('/visual/dashboard', data)
}

/** 复制看板（另存为副本，返回新看板ID） */
export function duplicateDashboard(id: string) {
  return post<string>(`/visual/dashboard/${id}/duplicate`)
}

/** 修改仪表板（注意后端为 PUT 无路径ID） */
export function updateDashboard(data: VisualDashboard) {
  return put<void>('/visual/dashboard', data)
}

/** 删除仪表板（级联删除组件） */
export function deleteDashboard(id: string) {
  return del<void>(`/visual/dashboard/${id}`)
}

/** 仪表板组件列表 */
export function listDashboardItems(dashboardId: string) {
  return get<VisualDashboardItem[]>(`/visual/dashboard/${dashboardId}/items`)
}

/** 新增/修改组件（有 id 则更新） */
export function saveItem(data: VisualDashboardItem) {
  return post<void>('/visual/item', data)
}

/** 删除组件 */
export function deleteItem(id: string) {
  return del<void>(`/visual/item/${id}`)
}

/** 执行组件查询（可选传分析板独立筛选 JSON） */
export function executeItem(id: string, filters?: string, bizDate?: string) {
  const params = { filters, bizDate }
  return post<QueryResult>(`/visual/item/${id}/execute`, undefined, { params })
}

export const ORDER_DASHBOARD_ID = 'dash_pr2_region_gmv'
export const ORDER_DASHBOARD_DATE = '2026-11-18'

export function isOrderDashboardItem(item: VisualDashboardItem) {
  return item.dashboardId === ORDER_DASHBOARD_ID && /^it_pr2_0[1-5]$/.test(item.id ?? '')
}

export interface ItemDrillRequest {
  column: string
  value: string
  filters?: string
  bizDate?: string
  publicationId?: string
}

export function itemDrillRequest(item: VisualDashboardItem, result: QueryResult | undefined, selection: ItemDrillRequest) {
  if (!isOrderDashboardItem(item)) return selection
  const row = result?.rows?.find((entry) => String(entry[selection.column]) === selection.value)
  return {
    ...selection,
    bizDate: typeof row?.stat_date === 'string' ? row.stat_date : undefined,
    publicationId: typeof row?.publication_id === 'string' ? row.publication_id : undefined,
  }
}

/** 组件下钻查询（点击图表数据点，按维度列=值下钻） */
export function drillItem(id: string, data: ItemDrillRequest) {
  return post<QueryResult>(`/visual/item/${id}/drill`, data)
}

export async function exportOrderDrill(id: string, data: ItemDrillRequest) {
  const response = await request.post<string>(`/visual/item/${id}/drill/export`, data, { responseType: 'text' })
  const contentType = response.headers['content-type']
  if (typeof contentType === 'string' && contentType.startsWith('text/csv')) {
    return response.data.replace(/^\uFEFF/, '')
  }
  let message = '导出失败，请重试'
  if (typeof contentType === 'string' && contentType.startsWith('application/json')) {
    const error = JSON.parse(response.data) as { msg?: string }
    message = error.msg || message
  }
  throw new Error(message)
}

/** 上线仪表板（生成版本快照） */
export function publishDashboard(id: string, remark?: string) {
  return post<number>(`/visual/dashboard/${id}/publish`, { remark })
}

/** 下线仪表板 */
export function unpublishDashboard(id: string) {
  return post<void>(`/visual/dashboard/${id}/unpublish`)
}

/** 版本列表 */
export function dashboardVersions(id: string) {
  return get<VisualDashboardVersion[]>(`/visual/dashboard/${id}/versions`)
}

/** 版本快照详情 */
export function versionDetail(versionId: string) {
  return get<VisualDashboardVersion>(`/visual/version/${versionId}`)
}

/** 回滚到指定版本 */
export function rollbackDashboard(id: string, versionId: string) {
  return post<void>(`/visual/dashboard/${id}/rollback/${versionId}`)
}

/** 即席分析查询（自动审核 + 表权限 + 参数解析 + 行数上限） */
export function adhocQuery(data: AdhocQueryRequest) {
  return post<AdhocExecuteResponse>('/visual/analysis/execute', data)
}

/** 保存即席查询（新增/更新，传 id 为更新） */
export function saveAdhocQuery(data: Partial<VisualAdhocQuery> & { sql: string; datasourceId: string; name: string }) {
  return post<void>('/visual/analysis/save', data)
}

/** 收藏即席查询列表（当前用户） */
export function listAdhocQueries(params: Record<string, any>) {
  return get<PageResult<VisualAdhocQuery>>('/visual/analysis/saved', params)
}

/** 收藏即席查询详情 */
export function getAdhocQuery(id: string) {
  return get<VisualAdhocQuery>(`/visual/analysis/saved/${id}`)
}

/** 删除收藏即席查询 */
export function deleteAdhocQuery(id: string) {
  return del<void>(`/visual/analysis/saved/${id}`)
}

/** 即席查询执行历史（当前用户） */
export function adhocHistory(params: Record<string, any>) {
  return get<PageResult<VisualAdhocHistory>>('/visual/analysis/history', params)
}

/** 导出即席查询结果为 CSV（二进制下载） */
export async function exportAdhoc(data: AdhocQueryRequest) {
  const resp = await request.post('/visual/analysis/export', data, { responseType: 'text' })
  const csv = (resp as any).data as string
  const blob = new Blob([csv], { type: 'text/csv;charset=utf-8' })
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  a.href = url
  a.download = 'adhoc_result.csv'
  a.click()
  URL.revokeObjectURL(url)
}

/** 将即席查询存为仪表板组件，返回组件ID */
export function saveAdhocAsItem(data: {
  dashboardId: string
  title: string
  chartType: string
  datasourceId: string
  sql: string
  config?: string
}) {
  return post<string>('/visual/analysis/save-as-item', data)
}

/* ==================== 分析板 ==================== */

/** 分析板列表 */
export function listBoards(dashboardId: string) {
  return get<VisualBoard[]>(`/visual/board/${dashboardId}`)
}

/** 新增分析板（返回新分析板ID） */
export function createBoard(data: VisualBoard) {
  return post<string>('/visual/board', data)
}

/** 修改分析板 */
export function updateBoard(data: VisualBoard) {
  return put<void>('/visual/board', data)
}

/** 删除分析板（级联删除组件） */
export function deleteBoard(id: string) {
  return del<void>(`/visual/board/${id}`)
}

/** 复制分析板（含组件） */
export function duplicateBoard(id: string) {
  return post<string>(`/visual/board/${id}/duplicate`)
}
