import { createRouter, createWebHistory } from 'vue-router'
import type { RouteRecordRaw } from 'vue-router'
import { watch } from 'vue'
import { pinia } from '@/stores'
import { useUserStore } from '@/stores/user'
import { i18n, translate } from '@/i18n'

const routes: RouteRecordRaw[] = [
  {
    path: '/login',
    name: 'Login',
    component: () => import('@/views/login/Login.vue'),
    meta: { title: '登录' },
  },
  {
    path: '/',
    component: () => import('@/layouts/Layout.vue'),
    redirect: '/dashboard',
    children: [
      {
        path: 'dashboard',
        name: 'Dashboard',
        component: () => import('@/views/dashboard/Dashboard.vue'),
        meta: { title: '数据门户' },
      },
      {
        path: 'assets',
        name: 'AssetCatalog',
        component: () => import('@/views/assets/AssetCatalog.vue'),
        meta: { title: '数据地图' },
      },
      {
        path: 'assets/tables/:tableId',
        name: 'AssetDetail',
        component: () => import('@/views/assets/AssetDetail.vue'),
        meta: { title: '资产详情' },
      },
      {
        path: 'project-workspace',
        name: 'ProjectWorkspace',
        component: () => import('@/views/workspace/ProjectWorkspace.vue'),
        meta: { title: '项目空间' },
      },
      // 系统管理
      {
        path: 'system/user',
        name: 'SystemUser',
        component: () => import('@/views/system/user/UserList.vue'),
        meta: { title: '用户管理' },
      },
      {
        path: 'system/role',
        name: 'SystemRole',
        component: () => import('@/views/system/role/RoleList.vue'),
        meta: { title: '角色管理' },
      },
      {
        path: 'system/menu',
        name: 'SystemMenu',
        component: () => import('@/views/system/menu/MenuList.vue'),
        meta: { title: '菜单管理' },
      },
      {
        path: 'system/org',
        name: 'SystemOrg',
        component: () => import('@/views/system/org/OrgList.vue'),
        meta: { title: '组织管理' },
      },
      {
        path: 'system/module-config',
        name: 'ModuleConfig',
        component: () => import('@/views/system/moduleconfig/ModuleConfigList.vue'),
        meta: { title: '门户模块配置' },
      },
      // 权限管理
      {
        path: 'permission/policy-row',
        name: 'RowPolicy',
        component: () => import('@/views/permission/row-policy/RowPolicyList.vue'),
        meta: { title: '行权限策略' },
      },
      {
        path: 'permission/policy-column',
        name: 'ColumnPolicy',
        component: () => import('@/views/permission/column-policy/ColumnPolicyList.vue'),
        meta: { title: '列权限策略' },
      },
      {
        path: 'permission/table',
        name: 'TablePermission',
        component: () => import('@/views/permission/table/TablePermissionList.vue'),
        meta: { title: '表权限' },
      },
      {
        path: 'permission/project-group',
        name: 'ProjectGroupManage',
        component: () => import('@/views/permission/project-group/ProjectGroupManage.vue'),
        meta: { title: '项目组管理' },
      },
      // 审批中心
      {
        path: 'approval/apply',
        name: 'ApprovalApply',
        component: () => import('@/views/approval/apply/ApplyList.vue'),
        meta: { title: '我的申请' },
      },
      {
        path: 'approval/todo',
        name: 'ApprovalTodo',
        component: () => import('@/views/approval/todo/TodoList.vue'),
        meta: { title: '待办审批' },
      },
      // 数据源配置
      {
        path: 'datasource/list',
        name: 'DatasourceList',
        component: () => import('@/views/datasource/list/DatasourceList.vue'),
        meta: { title: '数据源配置' },
      },
      // 数据管道
      {
        path: 'pipeline/task',
        name: 'PipelineTask',
        component: () => import('@/views/pipeline/task/TaskList.vue'),
        meta: { title: '数据同步任务' },
      },
      // 元数据中心
      {
        path: 'metadata/list',
        name: 'MetadataList',
        component: () => import('@/views/metadata/list/MetadataList.vue'),
        meta: { title: '元数据管理' },
      },
      {
        path: 'metadata/structure',
        name: 'MetadataStructure',
        component: () => import('@/views/metadata/structure/Structure.vue'),
        meta: { title: '库表结构' },
      },
      {
        path: 'metadata/lineage',
        name: 'MetadataLineage',
        component: () => import('@/views/metadata/lineage/Lineage.vue'),
        meta: { title: '血缘关系' },
      },
      {
        path: 'metadata/search',
        name: 'MetadataSearch',
        redirect: to => ({ name: 'AssetCatalog', query: to.query }),
        meta: { title: '元数据搜索' },
      },
      // 数据治理
      {
        path: 'govern/dict',
        name: 'GovernDict',
        component: () => import('@/views/govern/dict/DictList.vue'),
        meta: { title: '数据字典管理' },
      },
      {
        path: 'govern/standard',
        name: 'GovernStandard',
        component: () => import('@/views/govern/standard/StandardList.vue'),
        meta: { title: '数据标准配置' },
      },
      // 数据集市
      {
        path: 'mart/market',
        name: 'MartMarket',
        component: () => import('@/views/mart/market/Market.vue'),
        meta: { title: '模型市场' },
      },
      {
        path: 'mart/market/:id',
        name: 'MartMarketDetail',
        component: () => import('@/views/mart/market/ModelDetail.vue'),
        meta: { title: '模型详情' },
      },
      {
        path: 'mart/model',
        name: 'MartModel',
        component: () => import('@/views/mart/model/ModelList.vue'),
        meta: { title: '模型管理' },
      },
      {
        path: 'mart/metric',
        name: 'MartMetric',
        component: () => import('@/views/mart/metric/MetricList.vue'),
        meta: { title: '指标管理' },
      },
      {
        path: 'mart/dimension',
        name: 'MartDimension',
        component: () => import('@/views/mart/dimension/DimensionList.vue'),
        meta: { title: '维度管理' },
      },
      // SQL 查询
      {
        path: 'query/query',
        name: 'QueryWorkbench',
        component: () => import('@/views/query/query/QueryWorkbench.vue'),
        meta: { title: '查询工作台' },
      },
      // OneSQL 增强编辑器
      {
        path: 'query/onesql',
        name: 'OnesqlWorkbench',
        component: () => import('@/views/query/onesql/OnesqlWorkbench.vue'),
        meta: { title: 'OneSQL 工作台' },
      },
      // 可视化 - 数据集
      {
        path: 'visual/dataset',
        name: 'VisualDataset',
        component: () => import('@/views/visual/dataset/DatasetList.vue'),
        meta: { title: '数据集管理' },
      },
      // 可视化 - 用户画像
      {
        path: 'visual/portrait',
        name: 'VisualPortrait',
        component: () => import('@/views/visual/portrait/PortraitList.vue'),
        meta: { title: '用户画像' },
      },
      // 可视化 - 仪表板
      {
        path: 'visual/dashboard',
        name: 'VisualDashboard',
        component: () => import('@/views/visual/dashboard/DashboardList.vue'),
        meta: { title: '仪表板管理' },
      },
      {
        path: 'visual/dashboard/edit/:id',
        name: 'VisualDashboardEdit',
        component: () => import('@/views/visual/dashboard/DashboardEditor.vue'),
        meta: { title: '编辑仪表板' },
      },
      // 数据服务 - 数仓 API 发布与凭据
      {
        path: 'service/warehouse-api',
        name: 'ServiceWarehouseApi',
        component: () => import('@/views/service/WarehouseApiWorkbench.vue'),
        meta: { title: '数仓 API' },
      },
      {
        path: 'visual/dashboard/view/:id',
        name: 'VisualDashboardView',
        component: () => import('@/views/visual/dashboard/DashboardView.vue'),
        meta: { title: '预览仪表板' },
      },
      {
        path: 'visual/share/:token',
        name: 'VisualDashboardShare',
        component: () => import('@/views/visual/dashboard/DashboardView.vue'),
        meta: { title: '看板分享' },
      },
      {
        path: 'visual/dashboard/chart/:dashboardId/:itemId',
        name: 'VisualChartBuilder',
        component: () => import('@/views/visual/dashboard/ChartBuilder.vue'),
        meta: { title: '图表绘制' },
      },
      {
        path: 'visual/chart-studio',
        name: 'VisualChartStudio',
        component: () => import('@/views/visual/chart/ChartStudio.vue'),
        meta: { title: '图表工作台' },
      },
      {
        path: 'visual/adhoc',
        name: 'VisualAdhoc',
        component: () => import('@/views/visual/adhoc/AdhocWorkbench.vue'),
        meta: { title: '即席分析' },
      },
      // 只读问数（BIChat）
      {
        path: 'chat/qa',
        name: 'ChatQa',
        component: () => import('@/views/chat/ChatConsole.vue'),
        meta: { title: '只读问数' },
      },
      // 数据质量
      {
        path: 'dquality/rule',
        name: 'DqRule',
        component: () => import('@/views/dquality/rule/RuleList.vue'),
        meta: { title: '质量规则' },
      },
      {
        path: 'dquality/task',
        name: 'DqTask',
        component: () => import('@/views/dquality/task/TaskList.vue'),
        meta: { title: '质量任务' },
      },
      {
        path: 'dquality/snapshot',
        name: 'DqSnapshot',
        component: () => import('@/views/dquality/snapshot/SnapshotList.vue'),
        meta: { title: '稽核报告' },
      },
      // 调度中心
      {
        path: 'schedule/job',
        name: 'ScheduleJob',
        component: () => import('@/views/schedule/job/JobList.vue'),
        meta: { title: '调度任务' },
      },
      { path: 'workflow/flink', redirect: to => ({ path: '/jobs/flink/sql', query: to.query, hash: to.hash }) },
      { path: 'realtime/sql', redirect: to => ({ path: '/jobs/flink/sql', query: to.query, hash: to.hash }) },
      { path: 'realtime/jar', redirect: to => ({ path: '/jobs/flink/jar', query: to.query, hash: to.hash }) },
      { path: 'realtime/functions', redirect: to => ({ path: '/jobs/flink/functions', query: to.query, hash: to.hash }) },
      { path: 'realtime/onesql', redirect: to => ({ path: '/jobs/onesql', query: to.query, hash: to.hash }) },
      {
        path: 'jobs',
        component: () => import('@/views/realtime/RealtimeWorkspace.vue'),
        children: [
          { path: '', name: 'JobDevelopmentHome', component: () => import('@/views/workflow/JobDevelopmentHome.vue'),
            meta: { title: '作业开发' } },
          { path: 'realtime/sql', name: 'JobRealtimeSql', component: () => import('@/views/workflow/flink/FlinkStudio.vue'),
            meta: { title: '实时 SQL 作业' }, props: { kind: 'JOB', fixedMode: 'STREAMING' } },
          { path: 'realtime/jar', name: 'JobRealtimeProgram', component: () => import('@/views/workflow/flink/FlinkStudio.vue'),
            meta: { title: '实时程序作业' }, props: { kind: 'JAR_JOB', fixedMode: 'STREAMING' } },
          { path: 'offline/sql', name: 'JobBatchSql', component: () => import('@/views/workflow/flink/FlinkStudio.vue'),
            meta: { title: '批处理 SQL 作业' }, props: { kind: 'JOB', fixedMode: 'BATCH' } },
          { path: 'offline/jar', name: 'JobBatchProgram', component: () => import('@/views/workflow/flink/FlinkStudio.vue'),
            meta: { title: '批处理程序作业' }, props: { kind: 'JAR_JOB', fixedMode: 'BATCH' } },
          // 旧的“SQL 作业 / 程序作业”合并入口：统一重定向到实时（流式）视图，避免与专用列表重复
          { path: 'flink/sql', redirect: to => ({ path: '/jobs/realtime/sql', query: to.query, hash: to.hash }) },
          { path: 'flink/jar', redirect: to => ({ path: '/jobs/realtime/jar', query: to.query, hash: to.hash }) },
          { path: 'functions', alias: 'flink/functions', name: 'RealtimeFunctions', component: () => import('@/views/workflow/flink/FlinkStudio.vue'),
            meta: { title: '函数库' }, props: { kind: 'FUNCTION' } },
          { path: 'offline', name: 'JobOffline', component: () => import('@/views/workflow/OfflineDevelopment.vue'),
            meta: { title: '调度工作流' } },
          { path: 'offline/edit/:id', name: 'JobOfflineEdit', component: () => import('@/views/workflow/edit/WorkflowEdit.vue'),
            meta: { title: '编排离线工作流' }, props: { inProjectWorkspace: true } },
          { path: 'onesql', name: 'JobOneSql', component: () => import('@/views/query/onesql/OnesqlWorkbench.vue'),
            meta: { title: 'OneSQL 取数' } },
        ],
      },
      {
        path: 'realtime',
        component: () => import('@/views/realtime/RealtimeWorkspace.vue'),
        children: [
          { path: '', redirect: to => ({ path: '/realtime/operations', query: to.query, hash: to.hash }) },
          { path: 'operations', name: 'RealtimeOperations', component: () => import('@/views/realtime/RealtimeOperations.vue'),
            meta: { title: '作业运维' } },
          { path: 'warehouse', name: 'RealtimeWarehouse', component: () => import('@/views/realtime/RealtimeWarehouse.vue'),
            meta: { title: '实时数仓' } },
        ],
      },
      // 工作流编排
      {
        path: 'workflow/list',
        name: 'WorkflowList',
        component: () => import('@/views/workflow/list/WorkflowList.vue'),
        meta: { title: '工作流编排' },
      },
      {
        path: 'workflow/edit/create',
        name: 'WorkflowEditCreate',
        component: () => import('@/views/workflow/edit/WorkflowEdit.vue'),
        meta: { title: '新建工作流' },
      },
      {
        path: 'workflow/edit/:id',
        name: 'WorkflowEdit',
        component: () => import('@/views/workflow/edit/WorkflowEdit.vue'),
        meta: { title: '编排工作流' },
      },
      {
        path: 'ops/monitor',
        name: 'PlatformMonitor',
        component: () => import('@/views/ops/PlatformMonitor.vue'),
        meta: { title: '平台监控告警' },
      },
      // 通知中心
      {
        path: 'notification/template',
        name: 'NotifyTemplate',
        component: () => import('@/views/notification/template/TemplateList.vue'),
        meta: { title: '通知模板' },
      },
      {
        path: 'notification/send',
        name: 'NotifySend',
        component: () => import('@/views/notification/send/Send.vue'),
        meta: { title: '发送通知' },
      },
      {
        path: 'notification/subscription',
        name: 'NotifySubscription',
        component: () => import('@/views/notification/subscription/SubscriptionList.vue'),
        meta: { title: '订阅管理' },
      },
    ],
  },
  {
    path: '/:pathMatch(.*)*',
    redirect: '/dashboard',
  },
]

const router = createRouter({
  history: createWebHistory(),
  routes,
})

// 登录守卫：未登录强制跳登录页（以 localStorage 为准，不受 store 初始化时序影响）
router.beforeEach((to, _from, next) => {
  const userStore = useUserStore(pinia)
  const hasToken = !!localStorage.getItem('dk_token')

  if (hasToken) {
    if (to.path === '/login') {
      // 已登录访问登录页：回到 redirect 参数或首页
      next((to.query.redirect as string) || '/dashboard')
      return
    }
    next()
    return
  }

  // 未登录：确保 Pinia 状态也被清除（防止拦截器清过后 store 残留）
  if (userStore.userInfo || userStore.token) {
    userStore.reset()
  }
  if (to.path !== '/login') {
    next({ path: '/login', query: { redirect: to.fullPath } })
    return
  }
  next()
})

// 浏览器标题：路由标题以中文原文作 key，切换语言后重新计算一次。
let currentTitle: string | undefined

function applyDocumentTitle() {
  const suffix = translate('shell.appTitle')
  document.title = currentTitle ? `${translate(currentTitle)} - ${suffix}` : suffix
}

watch(i18n.global.locale, applyDocumentTitle)

router.afterEach((to) => {
  currentTitle = to.meta?.title as string | undefined
  applyDocumentTitle()
})

export default router
