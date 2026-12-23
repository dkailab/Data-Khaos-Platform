# BI 可视化看板 PRD 落地跟踪

依据 `BI可视化看板PRD.html`（v1.0）与交互原型，当前落地状态：

| 需求 | 优先级 | 状态 |
| --- | --- | --- |
| F-DIR-01 资源目录/列表 | P0 | ✅ 卡片/列表双视图、全部/我的/收藏三态、名称搜索、收藏；卡片展示所属数据集（后端解析 dataConfig）、上线版本号、更新人头像与更新时间；2026-12-23 新增「复制看板」（另存为副本，克隆分析板/页面/组件并重映射 ID，副本归属当前用户为草稿） |
| F-META-01 数据集+私有指标/维度 | P0 | ✅ 数据集市场 + 私有字段（fields_json）；编辑态左侧「数据」统一维护数据集、维度、指标（聚合/别名）、筛选、排序、行数上限 |
| F-META-02 公共池双来源标识 | P1 | ✅ 只读公共池（聚合数据集市已发布模型的指标/维度），与私有字段分区展示并带「公共/私有」标签；按 fieldCode 映射到当前数据集，未映射字段置灰加锁；选中后 dataConfig 记录 `source + itemId`。公共池维护端仍由数据集市（指标/维度管理）承担，引用影响评估未做 |
| F-CHART-01 三栏编辑器 | P0 | ✅ 图表/数据/图层左侧面板 + 画布 + 样式/条件格式/交互右侧面板；图表工作台（模型语义）与编辑态内嵌配置并存 |
| F-CHART-02 图表类型与样式 | P0/P1/P2 | ✅ 17 类：指标卡、明细表、柱状、条形、堆叠柱、折线、面积、组合双轴、饼/环、漏斗、仪表盘、雷达、散点、热力、矩形树图、箱型、地图；统一 title/legend/axis/label/valueFormat(万/亿/%)/小数位/千分位/6 套配色/容器配置并实时预览 |
| F-CHART-03 筛选器装配 | P0 | ✅ 图表级筛选（EQ/NE/LIKE/GT/LT/IN/BETWEEN）+ 全局筛选（下拉/输入/日期单日/日期范围 GTE+LT 下推，可限定全部或指定标签页）+ 排序，统一经 `buildDatasetQuery` 规范化下推（兼容旧配置 `field/order` 写法）；权限行级由查询层叠加 |
| F-CANVAS-01 画布栅格与组件布局 | P0 | ✅ 像素画布：拖拽/八向缩放/网格吸附/对齐参考线/撤销重做/框选/复制/删除/锁定/隐藏/置顶置底/图层重命名；保留大屏式自由画布（未改为 24 列栅格） |
| F-CANVAS-02 多标签页看板 | P1 | ✅ 分析板 Tab 条：新增/双击改名/拖拽排序/复制/隐藏/删除；页面（page）多页签模式保留 |
| F-CANVAS-03 组件状态兜底 | P0 | ✅ 加载骨架、暂无数据、查询失败（可重试）、无权限（锁标识）、资源缺失（一键进入编辑修复）统一由 ChartRenderer 呈现，单组件失败不影响整页 |
| F-VIEW-01 查看态（只读） | P0 | ✅ 新增 `GET /visual/dashboard/{id}/view`：查看端默认只读最新发布快照（草稿与历史版本隔离）；全局筛选条（含日期/日期范围）、组件联动（点击图形值过滤同页其他 dataset 组件）、组件全屏、CSV 导出、图表导出 PNG、刷新/全屏/深浅色/分享/编辑入口 |
| F-VIEW-02 探索态 | P1 | ✅ 查看页探索模式：临时字段筛选、组件图表类型临时切换（BAR/BAR_H/LINE/AREA/PIE/TABLE/NUMBER）、联动筛选、恢复默认；仅存于当前页面内存，不写版本；支持「另存为新看板」将探索结果固化为新草稿（固化 `chartType`、合并探索筛选到组件 `dataConfig.filters`，保留画布与全局筛选布局） |
| F-VER-01 草稿/发布/历史 | P0 | ✅ 发布生成不可变快照（items/boards/pages/layout/refreshInterval）并自增版本号；查看端只解析最新快照，草稿仅 `?preview=draft` 可预览；兼容无快照的存量已上线看板；回滚保留 board/page/item ID 关联 |
| F-VER-02 版本历史/回滚/对比 | P1/P2 | ✅ 版本抽屉：发布人名称、发布时间、发布说明、快照统计；查看历史快照（`?versionId=` 只读渲染）；两版 diff（新增/删除/修改组件、标签页、全局筛选）；回滚以历史版本生成新草稿、线上保持当前版本，需再次发布生效 |
| F-PERM-01 权限与脱敏 | P0/P1 | 🟡 2026-12-22 完成看板级权限闭环：所有者/平台管理员/协作成员（EDITOR 可编辑、VIEWER 只读）/项目成员（只读）统一由 `VisualAccessService` 校验；看板列表按可见范围过滤；数据集管理仅所有者或管理员；数据查询仍经 PaaS 网关按访问者执行表/行/列权限与脱敏。BI 自身的字段级可视化脱敏配置尚未做 |
| F-PERM-02 条件格式按来源绑定 | P1 | ✅ 阈值着色、色阶、数据条、图标集、文本标注；规则绑定字段与来源（全部/公共字段/私有字段），公共/私有规则互不覆盖；作用于明细表单元格、指标卡数值、柱/折系列着色 |
| 受控分享 | P1 | ✅ 2026-12-22 新增分享链接：只读最新发布快照、可选有效期（1/7/30 天/长期）与提取码（SHA-256 存储）、可查看/取消；访问者需登录平台账号，数据仍按访问者自身的数据权限执行查询；看板下线后分享自动失效 |
| 导出订阅/缓存 | P2 | 🟡 ✅ 组件级 CSV、PNG 图片（2x）、Excel（标准 `.xlsx`，含下钻明细 Excel）导出；`DatasetService.queryChart` 按用户+请求 JSON 的 30s 短 TTL 缓存（上限 500，更新/删除/上下线清空）；订阅告警未做 |
| 看板回收站 | P1 | ✅ `visual_dashboard.deleted` 软删除：删除看板移入回收站（隐藏于列表/详情/查看，保留分析板、组件、版本、页面供恢复），回收站分页（管理员全部、普通用户仅本人）、恢复、彻底删除（仅回收站内二次确认后物理清理关联表）；列表新增「回收站」Tab 及卡片/表格恢复/彻底删除操作 |

## 本轮验证记录（2026-12-16）

- 后端：`mvn -pl data-khaos-visual -am -DskipTests package` 通过并部署；接口回归覆盖 发布 v1 → 草稿改动不影响线上 → draft 预览可见 → 发布 v2 → 版本快照含 pagesJson/发布人名称 → 历史版本只读 → 回滚生成草稿且线上仍为 v2 → 列表数据集名称解析。
- 前端：`npm run build`（vue-tsc + vite）通过；浏览器实测看板列表、查看态（销售总览/区域与渠道草稿预览）、编辑态（选中组件、数据配置、公共池映射、样式面板、新增组件并保存）、探索/全局筛选（选择「大区=华东」后表格 12 行 → 4 行且图表联动刷新）、版本历史抽屉（v1→v2 diff）、ChartBuilder 页面。

## 2026-12-22 P0 加固与验证记录

- 权限闭环：新增 `VisualAccessService`；看板/组件/分析板/页面/版本/协作/分享接口全部按「管理员 / 所有者 / 协作 EDITOR|VIEWER / 项目成员」校验；列表按可见范围过滤并下发 `canEdit/canManage`；数据集增删改/发布仅所有者或管理员；已登录用户仅可查询已发布数据集（非所有者不返回数据集 SQL）；收藏查询按用户隔离。
- 生命周期修复：`unpublish` 后 `view` 不再返回历史快照（返回 `UNPUBLISHED`，历史版本仅支持显式 `versionId` 查看）；`publish` 使用 `SELECT ... FOR UPDATE` 行锁 + `uk_dv_dashboard_version(dashboard_id, version)` 唯一索引；`deleteDashboard` 同步清理 page/collaborator/favorite/share；新增 `POST /visual/dashboard/{id}/draft` 单事务批量保存（返回真实 ID 与临时 ID 映射），编辑器保存改为该接口。
- 入参防护：看板/组件/分析板创建与更新只接受白名单字段，`status/version/createBy` 由服务端控制。
- 受控分享：新增 `visual_dashboard_share` 表与 `/visual/share/**` 系列接口（创建/列表/取消/元信息/只读快照/组件执行/下钻/导出），前端新增分享弹窗与 `/visual/share/:token` 分享页（提取码门禁、只读模式隐藏编辑/探索/分享）。
- 登录验证码：移除 `CAPTCHA_ENABLED` 跳过分支，验证码为登录必填且一次有效；compose 默认改回 `CAPTCHA_ENABLED=true`。
- 迁移：`db/migrate-bi-p0-hardening.sql`（主清单 056，BI 清单同步），已应用于 `data_khaos` 与 `data_khaos_bi`。
- 验证：后端 `mvn -pl data-khaos-visual,data-khaos-auth -am -DskipTests package` 通过并部署到 `dk-visual` / `dk-auth`；接口回归 64 项（权限越权、协作角色、草稿原子保存、发布/下线/回滚、分享提取码/取消、数据集权限、验证码错误/缺失/正确登录）通过；前端 `npm run build` 通过，headless Chrome 实测编辑页批量保存、分享弹窗、分享页提取码门禁与只读展示。
- 尚未完成：订单看板 `dash_pr2_region_gmv` 仍有特化演示代码；生产环境 JWT_SECRET / MySQL 密码默认值需改为强制环境变量注入（本次未改动默认配置）。

## 2026-12-23 P1 第一批迭代记录

- **看板复制**：新增 `POST /api/visual/dashboard/{id}/duplicate`（查看权限即可复制，副本归属当前用户为草稿）；克隆分析板、页面、组件并重映射 boardId/pageId，不复制版本/分享/协作；看板列表卡片/列表菜单新增「复制看板」，复制后进入新看板编辑页。
- **全局筛选升级**：支持 `DATE`（日期单日）与 `DATE_RANGE`（日期范围）筛选器；查看端渲染 `el-date-picker`，查询时转为 `GTE 开始日 + LT 结束日次日` 下推，兼容 DATE/DATETIME 列；编辑器全局筛选器可选类型同步扩展；分享只读页同样生效。
- **图表导出 PNG**：`ChartRenderer` 暴露 `getImageDataURL()`，查看页/分享页组件悬浮操作新增「导出图片」（ECharts 图表 2x PNG，TSV/指标卡自动隐藏）；原有 CSV 导出保留。
- **查询结果缓存**：`DatasetService.queryChart` 增加按「用户ID + 查询请求 JSON」的短 TTL 内存缓存（`data-khaos.bi.chart-cache-ttl-seconds`，默认 30s，<=0 关闭，最多 500 条）；数据集更新/删除/上下线自动清空；用户维度隔离保证行/列权限差异不被混用。
- **验证**：后端 `mvn -pl data-khaos-visual -am -DskipTests package` 通过并部署 `dk-visual`；接口回归：看板复制（4 组件/标签页重映射、源看板不变、无权限拒绝）、日期 GTE/LT 过滤 5 行、缓存命中加速（约 1.06s → 0.015s）通过；headless Chrome 实测列表「复制看板」进入编辑页、日期范围筛选（2026-08-15~2026-08-19，图表 30 根柱 → 5 根）、导出图片下载 `每日销售额.png`（约 435KB）；前端 `npm run build` 通过。
- 测试临时看板已清理，看板总数保持 16。

## 2026-12-23 第二批迭代记录（交互配置 / 数据集下钻 / 地图离线）

- **组件点击交互配置**：组件 `config` JSON 新增 `clickMode`（`LINKAGE` 联动筛选 / `DRILL` 下钻明细 / `NONE` 无交互）；数据集组件默认联动，SQL/订单组件默认下钻；编辑器右侧新增「交互」配置组并可读取/保存。
- **数据集组件下钻明细**：查看页点击数据集图表数据点时（`clickMode=DRILL`），以前端数据集全部字段作为明细列、叠加当前筛选与点击维度等式条件（`limit=200`）调用 `/visual/dataset/query`，在弹窗表格展示明细（列名映射中文别名），支持下钻结果 CSV 导出；分享只读页同样可用。
- **地图离线化**：将中国地图 GeoJSON（`100000_full.json`，35 个省级要素，约 569KB）纳入 `data-khaos-web/public/geo/`，`ChartRenderer.fetchMapGeo` 优先加载本地 `/geo/*.json`，缺失时再回退阿里云 DataV，内网/离线环境可渲染中国地图。
- **验证**：`vue-tsc` 与 `npm run build` 通过；headless Chrome 实测：编辑页选中组件出现「交互 → 点击图表」且识别 `下钻明细`；查看页点击柱状图打开「每日销售额（下钻） · date = 2026-08-18」弹窗，返回 200 行、包含 date/city/channel/category/amount/qty/profit 明细列；本地 `/geo/100000_full.json` 返回 200。测试临时看板已清理，看板总数保持 16。


## 2026-12-23 第三批迭代记录（回收站 / Excel / 探索另存 / 自动刷新 / 窄屏）

- **看板回收站**：新增 `db/migrate-bi-recycle-bin.sql`（主清单 057 / BI 清单同步）为 `visual_dashboard` 增加 `deleted` 字段与索引；`deleteDashboard` 改为软删除并清理协作/收藏/分享，`getDashboard`/列表过滤已删除数据；新增 `GET /api/visual/dashboard/recycle/page`、`POST /api/visual/dashboard/{id}/restore`、`DELETE /api/visual/dashboard/{id}/purge`（仅可彻底删除回收站内看板，权限为所有者或管理员）；前端看板列表新增「回收站」Tab，支持恢复与彻底删除。
- **Excel 导出**：新增无依赖纯前端 `src/utils/xlsx.ts`（OpenXML + ZIP Store 生成标准 `.xlsx`）；查看页/分享页组件卡片操作新增「导出 Excel」，下钻明细弹窗新增「导出 Excel」，表头使用数据集字段中文别名。
- **探索态另存为新看板**：查看页探索条新增「另存为新看板」，将探索后的图表类型固化到组件 `chartType`、探索筛选合并进组件 `dataConfig.filters`，重建画布/分析板/组件 ID 并创建新草稿后跳转编辑页（分享页/未发布/草稿视图不显示）。
- **自动刷新控制与窄屏适配**：查看页顶栏新增暂停/恢复自动刷新按钮（仅 `refreshInterval > 0` 且非未发布视图显示，暂停或页面不可见时跳过刷新）；画布最小缩放比例调整为 0.18，新增 ≤768px 窄屏响应式样式与弹窗宽度限制。
- **验证**：后端 `mvn -pl data-khaos-visual -am -DskipTests package` 通过并部署 `dk-visual`，迁移已应用 `data_khaos` 与 `data_khaos_bi`；回收站接口回归 15/15 通过（软删隐藏、回收站列表隔离、非所有者恢复/彻底删除拒绝、恢复后版本/分析板保留、彻底删除后关联行清零、重复恢复失败）；headless Chrome 实测：查看页导出 Excel 下载 `订单量.xlsx`（ZIP 完整、sheet 名与表头/数值解析正常）、探索模式「另存为新看板」跳转编辑页且新草稿含 6 组件与全局筛选布局、回收站 UI 显示「已删除」标记与恢复/彻底删除按钮并成功恢复；前端 `npm run build` 通过。测试临时看板已清理，看板总数保持 16、回收站 0。
