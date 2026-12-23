<template>
  <div class="bi-editor bi-ui" :class="[`theme-${theme}`, { 'is-fullscreen': fullscreen }]">
    <!-- ==================== 顶部栏 ==================== -->
    <header class="e-head">
      <div class="e-head-left">
        <button class="bi-icon-btn" title="返回列表" @click="router.push({ name: 'VisualDashboard' })"><el-icon><ArrowLeft /></el-icon></button>
        <div class="e-logo"><el-icon :size="16"><DataAnalysis /></el-icon></div>
        <div class="e-title-wrap">
          <div class="e-title-row">
            <el-input
              v-if="editingName"
              ref="nameInputRef"
              v-model="dashboard.name"
              size="small"
              style="width: 220px"
              @blur="editingName = false"
              @keyup.enter="editingName = false"
            />
            <template v-else>
              <span class="e-title" :title="dashboard.name" @dblclick="editingName = true">{{ dashboard.name || '未命名看板' }}</span>
              <button class="bi-icon-btn xs" title="重命名" @click="editingName = true"><el-icon><EditPen /></el-icon></button>
            </template>
            <span v-if="dashboard.status === 2" class="bi-badge green">已发布 · v{{ dashboard.version || 1 }}</span>
            <span v-else class="bi-badge amber"><i class="dot" />草稿</span>
            <span v-if="dirty" class="bi-badge blue unsaved-dot"><i class="dot" />有未保存更改</span>
          </div>
          <div class="e-sub">双击标题改名 · 拖拽卡片调整布局 · Ctrl+S 保存</div>
        </div>
      </div>

      <!-- 分析板 Tab -->
      <div class="e-tabs">
        <div class="e-tabs-scroll bi-scroll-x">
          <div
            v-for="(board, idx) in boards"
            :key="board.id"
            class="e-tab"
            :class="{ active: activeBoardId === board.id, hidden: board.status === 0, editing: editingTabId === board.id }"
            draggable="true"
            @click="switchBoard(board)"
            @dblclick.stop="startEditTab(board)"
            @dragstart="onTabDragStart($event, idx)"
            @dragover.prevent
            @drop="onTabDrop($event, idx)"
          >
            <el-icon class="e-tab-icon"><component :is="resolveIcon(board.icon)" /></el-icon>
            <el-input
              v-if="editingTabId === board.id"
              ref="tabInputRef"
              v-model="board.name"
              size="small"
              style="width: 92px"
              @blur="finishEditTab(board)"
              @keyup.enter="finishEditTab(board)"
              @click.stop
            />
            <template v-else>
              <span class="e-tab-name">{{ board.name }}</span>
              <el-icon v-if="board.status === 0" class="e-tab-hidden-ico"><Hide /></el-icon>
            </template>
            <el-dropdown v-if="activeBoardId === board.id" trigger="click" @command="(cmd: string) => onTabCommand(cmd, board)" @click.stop>
              <span class="e-tab-more" @click.stop><el-icon><ArrowDown /></el-icon></span>
              <template #dropdown>
                <el-dropdown-menu>
                  <el-dropdown-item command="rename"><el-icon><EditPen /></el-icon>重命名</el-dropdown-item>
                  <el-dropdown-item command="duplicate"><el-icon><CopyDocument /></el-icon>复制标签页</el-dropdown-item>
                  <el-dropdown-item command="toggle"><el-icon><Hide v-if="board.status !== 0" /><View v-else /></el-icon>{{ board.status === 0 ? '取消隐藏' : '隐藏标签页' }}</el-dropdown-item>
                  <el-dropdown-item command="delete" divided :disabled="boards.length <= 1"><el-icon><Delete /></el-icon>删除标签页</el-dropdown-item>
                </el-dropdown-menu>
              </template>
            </el-dropdown>
          </div>
          <button class="e-tab-add" title="新建标签页" @click="addBoard"><el-icon><Plus /></el-icon></button>
        </div>
      </div>

      <div class="e-head-right">
        <div class="e-zoom">
          <button class="bi-icon-btn xs" title="缩小" @click="zoomOut"><el-icon><ZoomOut /></el-icon></button>
          <span class="e-zoom-val">{{ Math.round(zoom * 100) }}%</span>
          <button class="bi-icon-btn xs" title="放大" @click="zoomIn"><el-icon><ZoomIn /></el-icon></button>
        </div>
        <span class="e-divider" />
        <el-tooltip content="撤销 (Ctrl+Z)" placement="bottom">
          <button class="bi-icon-btn" :disabled="!canUndo" @click="undo"><el-icon><RefreshLeft /></el-icon></button>
        </el-tooltip>
        <el-tooltip content="重做 (Ctrl+Y)" placement="bottom">
          <button class="bi-icon-btn" :disabled="!canRedo" @click="redo"><el-icon><RefreshRight /></el-icon></button>
        </el-tooltip>
        <el-tooltip content="切换深浅色" placement="bottom">
          <button class="bi-icon-btn" @click="toggleTheme"><el-icon><Sunny v-if="theme === 'dark'" /><Moon v-else /></el-icon></button>
        </el-tooltip>
        <el-tooltip content="全屏编辑" placement="bottom">
          <button class="bi-icon-btn" @click="fullscreen = !fullscreen"><el-icon><FullScreen /></el-icon></button>
        </el-tooltip>
        <span class="e-divider" />
        <button class="e-btn" @click="saveAll()"><el-icon><Document /></el-icon>保存草稿</button>
        <button class="e-btn" @click="preview"><el-icon><View /></el-icon>预览</button>
        <button v-if="dashboard.canManage !== false" class="e-btn primary" @click="openPublish"><el-icon><Top /></el-icon>{{ dashboard.status === 2 ? '发布新版本' : '发布上线' }}</button>
      </div>
    </header>

    <!-- 页面标签（多页签模式） -->
    <div v-if="pages.length" class="e-pagebar">
      <span class="e-pagebar-label">页面</span>
      <div
        v-for="pg in pages"
        :key="pg.id"
        class="e-page-pill"
        :class="{ active: pg.id === activePageId }"
        @click="activePageId = pg.id || ''"
        @dblclick.stop="renamePage(pg)"
      >
        {{ pg.pageName }}
        <el-icon v-if="pages.length > 1" class="e-page-close" @click.stop="removePage(pg)"><Close /></el-icon>
      </div>
      <button class="e-page-add" @click="addPage"><el-icon><Plus /></el-icon>{{ t('dbView.addPage') }}</button>
    </div>

    <!-- ==================== 主体三栏 ==================== -->
    <div class="e-body">
      <!-- ---------- 左侧面板 ---------- -->
      <aside class="e-left">
        <div class="e-side-tabs">
          <button v-for="tab in leftTabs" :key="tab.key" class="e-side-tab" :class="{ active: leftTab === tab.key }" @click="leftTab = tab.key">
            <el-icon><component :is="tab.icon" /></el-icon><span>{{ tab.label }}</span>
          </button>
        </div>

        <!-- 图表组件库 -->
        <div v-show="leftTab === 'components'" class="e-panel bi-scroll">
          <div class="e-search">
            <el-input v-model="componentSearch" placeholder="搜索图表类型…" size="small" :prefix-icon="Search" clearable />
          </div>
          <div class="e-comp-group" v-for="grp in groupedComponents" :key="grp.group">
            <div class="e-group-label">{{ grp.group }}</div>
            <div class="e-comp-grid">
              <div
                v-for="comp in grp.items"
                :key="comp.type"
                class="e-comp-card"
                draggable="true"
                :title="'点击或拖入画布添加「' + comp.label + '」'"
                @dragstart="onCompDragStart($event, comp)"
                @dragend="dragCompType = ''"
                @click="addComponent(comp.type)"
              >
                <span class="e-comp-ico"><el-icon :size="17"><component :is="resolveIcon(comp.icon)" /></el-icon></span>
                <span class="e-comp-name">{{ comp.label }}</span>
              </div>
            </div>
          </div>
        </div>

        <!-- 数据配置 + 资源池 -->
        <div v-show="leftTab === 'data'" class="e-panel bi-scroll">
          <template v-if="selectedItems.length === 1">
            <div class="e-sel-caption">
              <span class="e-sel-dot" />
              <span class="e-sel-name">{{ selectedItems[0].title || chartTypeLabel(selectedItems[0].chartType) }}</span>
              <span class="bi-badge gray">{{ chartTypeLabel(selectedItems[0].chartType) }}</span>
            </div>

            <!-- 模型语义图表（图表工作台保存） -->
            <div v-if="isModelMode" class="e-model-tip">
              <div class="e-model-tip-title"><el-icon><Coin /></el-icon> 模型语义图表</div>
              <p>该组件由「图表工作台」基于数据模型创建（{{ modelConfigName || 'MODEL' }}），字段与筛选请在图表工作台中维护。</p>
              <el-button size="small" type="primary" plain :icon="EditPen" @click="openChartBuilder(selectedItems[0])">在图表工作台中编辑</el-button>
            </div>

            <!-- 数据集聚合配置 -->
            <template v-else>
              <ConfigGroup title="数据集">
                <el-select v-model="dataConfig.datasetId" size="small" filterable placeholder="选择数据集" style="width: 100%" @change="onDatasetSelectChange">
                  <el-option v-for="ds in datasets" :key="ds.id" :label="ds.name" :value="ds.id" />
                </el-select>
              </ConfigGroup>

              <ConfigGroup title="维度">
                <div v-if="!dataConfig.dimensions?.length" class="e-empty-line">从下方字段资源点击或拖入维度</div>
                <div v-for="(dim, di) in dataConfig.dimensions" :key="di" class="e-chip-row">
                  <span class="e-chip-tag dim">维</span>
                  <span v-if="dim.source === 'PUBLIC'" class="e-src public">公共</span>
                  <span class="e-chip-text" :title="dim.fieldCode">{{ dim.fieldName || dim.fieldCode }}</span>
                  <el-select v-model="dim.sort" size="small" placeholder="默认" style="width: 68px">
                    <el-option label="默认" value="" />
                    <el-option label="升序" value="ASC" />
                    <el-option label="降序" value="DESC" />
                  </el-select>
                  <button class="bi-icon-btn xs danger" @click="dataConfig.dimensions!.splice(di, 1)"><el-icon><Close /></el-icon></button>
                </div>
              </ConfigGroup>

              <ConfigGroup title="指标">
                <div v-if="!dataConfig.metrics?.length" class="e-empty-line">从下方字段资源点击或拖入指标</div>
                <div v-for="(m, mi) in dataConfig.metrics" :key="mi" class="e-chip-row">
                  <span class="e-chip-tag metric">指</span>
                  <span v-if="m.source === 'PUBLIC'" class="e-src public">公共</span>
                  <el-input v-model="m.fieldName" size="small" class="e-chip-input" placeholder="指标名称" />
                  <el-select v-model="m.aggType" size="small" style="width: 76px">
                    <el-option label="求和" value="SUM" />
                    <el-option label="平均" value="AVG" />
                    <el-option label="计数" value="COUNT" />
                    <el-option label="去重" value="COUNT_DISTINCT" />
                    <el-option label="最大" value="MAX" />
                    <el-option label="最小" value="MIN" />
                  </el-select>
                  <button class="bi-icon-btn xs danger" @click="dataConfig.metrics!.splice(mi, 1)"><el-icon><Close /></el-icon></button>
                </div>
              </ConfigGroup>

              <ConfigGroup title="筛选器">
                <div v-if="!dataConfig.filters?.length" class="e-empty-line">暂无筛选条件</div>
                <div v-for="(f, fi) in dataConfig.filters" :key="fi" class="e-filter-row">
                  <el-select v-model="f.fieldCode" size="small" filterable style="flex: 1; min-width: 0" placeholder="字段">
                    <el-option v-for="opt in fieldOptions" :key="opt.fieldCode" :label="opt.fieldName" :value="opt.fieldCode" />
                  </el-select>
                  <el-select v-model="f.operator" size="small" style="width: 76px">
                    <el-option label="等于" value="EQ" />
                    <el-option label="不等于" value="NE" />
                    <el-option label="包含" value="LIKE" />
                    <el-option label="大于" value="GT" />
                    <el-option label="小于" value="LT" />
                    <el-option label="属于" value="IN" />
                    <el-option label="区间" value="BETWEEN" />
                  </el-select>
                  <el-input
                    :model-value="(f.values || []).join(',')"
                    size="small"
                    placeholder="值（逗号分隔）"
                    style="flex: 1; min-width: 0"
                    @update:model-value="(v: string) => (f.values = v.split(',').map((s) => s.trim()).filter(Boolean))"
                  />
                  <button class="bi-icon-btn xs danger" @click="dataConfig.filters!.splice(fi, 1)"><el-icon><Close /></el-icon></button>
                </div>
                <el-button size="small" text :icon="Plus" @click="addFilter">添加筛选</el-button>
              </ConfigGroup>

              <ConfigGroup title="排序与行数">
                <div v-for="(srt, si) in dataConfig.sorts" :key="si" class="e-chip-row">
                  <el-select v-model="srt.fieldCode" size="small" style="flex: 1">
                    <el-option v-for="opt in fieldOptions" :key="opt.fieldCode" :label="opt.fieldName" :value="opt.fieldCode" />
                  </el-select>
                  <el-select v-model="srt.direction" size="small" style="width: 76px">
                    <el-option label="升序" value="ASC" />
                    <el-option label="降序" value="DESC" />
                  </el-select>
                  <button class="bi-icon-btn xs danger" @click="dataConfig.sorts!.splice(si, 1)"><el-icon><Close /></el-icon></button>
                </div>
                <div class="e-sort-actions">
                  <el-button size="small" text :icon="Plus" @click="addSort">添加排序</el-button>
                  <span class="e-limit-inline">上限 <el-input-number v-model="dataConfig.limit" :min="1" :max="10000" size="small" controls-position="right" style="width: 88px" /></span>
                </div>
              </ConfigGroup>
            </template>
          </template>
          <div v-else-if="selectedItems.length === 0" class="e-panel-hint">
            <el-icon :size="20"><Mouse /></el-icon>
            <span>选中画布中的组件后，可在此配置维度、指标、筛选与排序</span>
          </div>
          <div v-else class="e-panel-hint"><span>已选中 {{ selectedItems.length }} 个组件，批量样式请使用右侧面板</span></div>

          <!-- 字段资源池（公共池 + 私有字段） -->
          <div class="e-pool">
            <div class="e-pool-head">
              <span class="e-pool-title"><el-icon><Coin /></el-icon> 字段资源</span>
              <el-select v-model="selectedDatasetId" size="small" filterable placeholder="选择数据集" style="width: 150px" @change="onPoolDatasetChange">
                <el-option v-for="ds in datasets" :key="ds.id" :label="ds.name" :value="ds.id" />
              </el-select>
            </div>
            <div class="e-search">
              <el-input v-model="fieldSearch" placeholder="搜索指标 / 维度" size="small" :prefix-icon="Search" clearable />
            </div>

            <div class="e-pool-group">
              <div class="e-pool-group-title">
                <span class="e-src-dot public">公共</span>
                <span>公共池 · 平台指标维度</span>
                <span class="e-count">{{ filteredPublicFields.length }}</span>
              </div>
              <div v-if="publicLoading" class="e-empty-line"><el-icon class="is-loading"><Loading /></el-icon> 正在加载公共池…</div>
              <div v-else-if="!filteredPublicFields.length" class="e-empty-line">公共池暂无匹配字段</div>
              <div
                v-for="f in filteredPublicFields"
                :key="f.kind + f.code"
                class="e-field"
                :class="[f.kind === 'DIMENSION' ? 'dim' : 'metric', { disabled: !f.mapped || !canEditSelected }]"
                :title="!f.mapped ? `当前数据集未映射物理列「${f.code}」` : (!canEditSelected ? '请先选中一个数据集组件' : `点击添加「${f.name}」（${f.modelName}）到选中组件`)"
                draggable="true"
                @dragstart="onPoolFieldDragStart($event, f)"
                @click="addPoolField(f)"
              >
                <span class="e-f-ico">{{ f.kind === 'DIMENSION' ? '维' : '指' }}</span>
                <span class="e-f-name">{{ f.name }}</span>
                <span class="e-f-code">{{ f.mapped ? f.mappedCode : f.code }}</span>
                <span v-if="f.mapped" class="e-src public">公共</span>
                <el-icon v-else class="e-f-lock"><Lock /></el-icon>
              </div>
            </div>

            <div class="e-pool-group">
              <div class="e-pool-group-title">
                <span class="e-src-dot private">私有</span>
                <span>{{ activeDataset?.name || '当前数据集' }} · 私有字段</span>
                <span class="e-count">{{ filteredPrivateFields.length }}</span>
              </div>
              <div v-if="!activeDataset" class="e-empty-line">请先在上方选择数据集</div>
              <div
                v-for="f in filteredPrivateFields"
                :key="f.fieldCode"
                class="e-field"
                :class="[f.fieldType === 'DIMENSION' ? 'dim' : 'metric', { disabled: !canEditSelected }]"
                :title="canEditSelected ? `点击添加「${f.fieldName}」` : '请先选中一个数据集组件'"
                draggable="true"
                @dragstart="onPrivateFieldDragStart($event, f)"
                @click="addPrivateField(f)"
              >
                <span class="e-f-ico">{{ f.fieldType === 'DIMENSION' ? '维' : '指' }}</span>
                <span class="e-f-name">{{ f.fieldName }}</span>
                <span class="e-f-code">{{ f.fieldCode }}</span>
                <span class="e-src private">私有</span>
              </div>
            </div>
          </div>
        </div>

        <!-- 图层 -->
        <div v-show="leftTab === 'layers'" class="e-panel bi-scroll">
          <div v-if="!boardItems.length" class="e-empty-line">当前标签页暂无组件</div>
          <div
            v-for="item in reverseBoardItems"
            :key="item.id"
            class="e-layer"
            :class="{ active: selectedIds.includes(item.id || ''), locked: item.locked, hidden: item.visible === 0 }"
            @click="selectItem(item.id || '')"
          >
            <el-icon class="e-layer-ico"><component :is="resolveIcon(iconOf(item.chartType))" /></el-icon>
            <el-input
              v-if="editingLayerId === item.id"
              v-model="item.title"
              size="small"
              style="flex: 1"
              @blur="editingLayerId = ''"
              @keyup.enter="editingLayerId = ''"
              @click.stop
            />
            <span v-else class="e-layer-name" @dblclick.stop="editingLayerId = item.id || ''">{{ item.title || '未命名组件' }}</span>
            <div class="e-layer-ops">
              <button class="bi-icon-btn xs" :title="item.locked ? '解锁' : '锁定'" @click.stop="toggleLock(item)"><el-icon><Lock v-if="item.locked" /><Unlock v-else /></el-icon></button>
              <button class="bi-icon-btn xs" :title="item.visible === 0 ? '显示' : '隐藏'" @click.stop="toggleVisible(item)"><el-icon><View v-if="item.visible === 0" /><Hide v-else /></el-icon></button>
              <button class="bi-icon-btn xs danger" title="删除" @click.stop="removeItem(item)"><el-icon><Delete /></el-icon></button>
            </div>
          </div>
        </div>
      </aside>

      <!-- ---------- 中间画布 ---------- -->
      <main class="e-center">
        <div class="e-toolbar">
          <div class="e-toolbar-left">
            <div class="e-seg bi-seg">
              <button :class="{ active: showGrid }" @click="showGrid = !showGrid"><el-icon><Grid /></el-icon>网格</button>
              <button :class="{ active: snapToGrid }" @click="snapToGrid = !snapToGrid"><el-icon><Connection /></el-icon>吸附</button>
            </div>
            <span class="e-canvas-info">{{ canvasWidth }} × {{ canvasHeight }} px</span>
            <span v-if="boardItems.length" class="e-canvas-info">{{ boardItems.length }} 个组件<span v-if="hiddenCount"> · {{ hiddenCount }} 个隐藏</span></span>
          </div>
          <div class="e-toolbar-right">
            <el-select v-model="canvasSizePreset" size="small" style="width: 172px" @change="onCanvasSizeChange">
              <el-option v-for="s in CANVAS_PRESETS" :key="s.value" :label="s.label" :value="s.value" />
            </el-select>
            <el-button size="small" :icon="Plus" @click="addComponent('BAR')">添加图表</el-button>
          </div>
        </div>

        <div ref="canvasAreaEl" class="e-canvas-wrap bi-scroll" @wheel.prevent="onWheel">
          <div class="e-canvas-stage" :style="stageStyle">
            <div
              ref="canvasEl"
              class="e-canvas"
              :style="canvasStyle"
              @mousedown="onCanvasMouseDown"
              @mousemove="onCanvasMouseMove"
              @mouseup="onCanvasMouseUp"
              @dragover.prevent="onCanvasDragOver"
              @drop="onCanvasDrop"
            >
              <div v-if="showGrid" class="e-grid-bg" :style="gridStyle" />

              <div
                v-for="item in visibleBoardItems"
                :key="item.id"
                class="e-item"
                :class="{ selected: selectedIds.includes(item.id || ''), locked: item.locked }"
                :style="getItemStyle(item)"
                @mousedown.stop="onItemMouseDown($event, item)"
                @click.stop="selectItem(item.id || '')"
                @dblclick.stop="openChartBuilder(item)"
              >
                <div class="e-item-clip">
                  <ChartRenderer
                    v-if="item.id && results[item.id]"
                    :item="item"
                    :result="results[item.id]"
                    :loading="!!loadingItems[item.id]"
                    :error="itemErrors[item.id] || null"
                    :height="item.height"
                    :theme="theme"
                    :field-labels="datasetFieldLabels"
                    @retry="refreshItem(item)"
                  >
                    <template #state-action>
                      <el-button v-if="!isModelModeOf(item)" size="small" plain @click.stop="selectItem(item.id || ''); leftTab = 'data'">配置数据</el-button>
                    </template>
                  </ChartRenderer>
                  <div v-else-if="loadingItems[item.id || '']" class="e-item-empty"><el-icon class="is-loading"><Loading /></el-icon><span>数据加载中…</span></div>
                  <div v-else class="e-item-empty">
                    <el-icon :size="24"><component :is="resolveIcon(iconOf(item.chartType))" /></el-icon>
                    <span class="e-item-empty-title">{{ item.title || chartTypeLabel(item.chartType) }}</span>
                    <span class="e-item-empty-hint">从左侧「数据」拖入维度 / 指标，或双击进入图表工作台</span>
                  </div>
                </div>

                <!-- 选中悬浮操作 -->
                <div v-if="selectedIds.includes(item.id || '')" class="e-item-ops" @mousedown.stop>
                  <el-tooltip content="在图表工作台中编辑" placement="top"><button class="bi-icon-btn xs" @click.stop="openChartBuilder(item)"><el-icon><EditPen /></el-icon></button></el-tooltip>
                  <el-tooltip content="复制" placement="top"><button class="bi-icon-btn xs" @click.stop="duplicateItem(item)"><el-icon><CopyDocument /></el-icon></button></el-tooltip>
                  <el-tooltip content="置顶" placement="top"><button class="bi-icon-btn xs" @click.stop="bringToFront(item)"><el-icon><Top /></el-icon></button></el-tooltip>
                  <el-tooltip content="置底" placement="top"><button class="bi-icon-btn xs" @click.stop="sendToBack(item)"><el-icon><Bottom /></el-icon></button></el-tooltip>
                  <el-tooltip :content="item.locked ? '解锁' : '锁定'" placement="top"><button class="bi-icon-btn xs" @click.stop="toggleLock(item)"><el-icon><Lock v-if="item.locked" /><Unlock v-else /></el-icon></button></el-tooltip>
                  <el-tooltip :content="item.visible === 0 ? '显示' : '隐藏'" placement="top"><button class="bi-icon-btn xs" @click.stop="toggleVisible(item)"><el-icon><View v-if="item.visible === 0" /><Hide v-else /></el-icon></button></el-tooltip>
                  <el-tooltip content="删除" placement="top"><button class="bi-icon-btn xs danger" @click.stop="removeItem(item)"><el-icon><Delete /></el-icon></button></el-tooltip>
                </div>
                <div v-if="selectedIds.includes(item.id || '')" class="e-item-meta">{{ chartTypeLabel(item.chartType) }} · {{ item.width || 0 }}×{{ item.height || 0 }}</div>

                <!-- 缩放手柄 -->
                <template v-if="selectedIds.includes(item.id || '') && !item.locked">
                  <div v-for="h in HANDLES" :key="h" class="e-handle" :class="h" @mousedown.stop="onResizeStart($event, item, h)" />
                </template>
              </div>

              <div v-if="selectionBox" class="e-selection-box" :style="selectionBoxStyle" />
              <div v-for="(guide, gi) in activeGuides" :key="gi" class="e-guide" :class="guide.type" :style="guide.style" />
            </div>
          </div>
        </div>
      </main>

      <!-- ---------- 右侧属性面板 ---------- -->
      <aside class="e-right">
        <!-- 无选中：画布属性 + 全局筛选 -->
        <template v-if="selectedItems.length === 0">
          <div class="e-side-title"><el-icon><Setting /></el-icon>画布与看板</div>
          <div class="e-panel bi-scroll">
            <ConfigGroup title="画布">
              <ConfigRow label="宽度"><el-input-number v-model="canvasWidth" :min="800" :max="7680" size="small" controls-position="right" @change="pushHistory" /></ConfigRow>
              <ConfigRow label="高度"><el-input-number v-model="canvasHeight" :min="400" :max="4320" size="small" controls-position="right" @change="pushHistory" /></ConfigRow>
              <ConfigRow label="背景色"><el-color-picker v-model="canvasBg" size="small" :predefine="CANVAS_BG_PRESETS" /></ConfigRow>
              <ConfigRow label="网格吸附"><el-switch v-model="snapToGrid" size="small" /></ConfigRow>
            </ConfigGroup>
            <ConfigGroup title="看板信息">
              <ConfigRow label="名称"><el-input v-model="dashboard.name" size="small" /></ConfigRow>
              <ConfigRow label="描述"><el-input v-model="dashboard.description" type="textarea" :rows="2" size="small" /></ConfigRow>
              <ConfigRow label="刷新间隔"><el-input-number v-model="dashboard.refreshInterval" :min="0" :max="86400" size="small" controls-position="right" /> <span class="e-unit">秒</span></ConfigRow>
            </ConfigGroup>
            <ConfigGroup title="全局筛选器">
              <div class="e-hint">查看页顶部展示的筛选控件：支持下拉、文本、单日和日期范围；选择作用范围可限定为全部标签页或当前标签页。</div>
              <div v-for="(gf, gi) in globalFilters" :key="gf.id" class="e-gf-card">
                <div class="e-gf-head">
                  <span class="e-gf-no">{{ gi + 1 }}</span>
                  <el-input v-model="gf.label" size="small" placeholder="显示名称，如 大区" />
                  <button class="bi-icon-btn xs danger" @click="globalFilters.splice(gi, 1)"><el-icon><Close /></el-icon></button>
                </div>
                <el-select v-model="gf.fieldCode" size="small" filterable placeholder="筛选字段" style="width: 100%">
                  <el-option v-for="opt in globalFilterFieldOptions" :key="opt.value" :label="opt.label" :value="opt.value" />
                </el-select>
                <div class="e-gf-row">
                  <el-select v-model="gf.type" size="small" style="width: 108px">
                    <el-option label="下拉选择" value="SELECT" />
                    <el-option label="文本输入" value="INPUT" />
                    <el-option label="日期选择" value="DATE" />
                    <el-option label="日期范围" value="DATE_RANGE" />
                  </el-select>
                  <el-select v-model="gf.scope" size="small" style="flex: 1">
                    <el-option label="全部标签页" value="ALL" />
                    <el-option v-for="b in boards" :key="b.id" :label="'仅 ' + b.name" :value="b.id" />
                  </el-select>
                </div>
              </div>
              <el-button size="small" plain :icon="Plus" @click="addGlobalFilter">添加全局筛选</el-button>
            </ConfigGroup>
          </div>
        </template>

        <!-- 单选：样式 + 条件格式 -->
        <template v-else-if="selectedItems.length === 1">
          <div class="e-side-title"><el-icon><Brush /></el-icon>组件样式</div>
          <div class="e-panel bi-scroll">
            <ConfigGroup title="图表类型">
              <div class="e-type-grid">
                <button
                  v-for="ct in CHART_TYPE_LIST"
                  :key="ct.type"
                  class="e-type-item"
                  :class="{ active: selectedItems[0].chartType === ct.type }"
                  :title="ct.label"
                  @click="setChartType(ct.type)"
                >
                  <el-icon :size="16"><component :is="resolveIcon(ct.icon)" /></el-icon>
                  <span>{{ ct.label }}</span>
                </button>
              </div>
            </ConfigGroup>

            <ConfigGroup title="标题">
              <ConfigRow label="显示标题"><el-switch v-model="styleConfig.title!.show" size="small" /></ConfigRow>
              <ConfigRow label="标题文字"><el-input v-model="styleConfig.title!.text" size="small" placeholder="留空则使用组件名称" /></ConfigRow>
              <ConfigRow label="对齐">
                <div class="e-seg bi-seg sm">
                  <button v-for="al in ['left', 'center', 'right']" :key="al" :class="{ active: styleConfig.title!.align === al }" @click="styleConfig.title!.align = al as any">{{ { left: '左', center: '中', right: '右' }[al] }}</button>
                </div>
              </ConfigRow>
              <ConfigRow label="字号"><el-input-number v-model="styleConfig.title!.fontSize" :min="10" :max="32" size="small" controls-position="right" style="width: 96px" /></ConfigRow>
              <ConfigRow label="副标题"><el-input v-model="styleConfig.title!.subtitle" size="small" placeholder="可选说明" /></ConfigRow>
            </ConfigGroup>

            <ConfigGroup title="图例">
              <ConfigRow label="显示图例"><el-switch v-model="styleConfig.legend!.show" size="small" /></ConfigRow>
              <ConfigRow label="位置">
                <el-select v-model="styleConfig.legend!.position" size="small" style="width: 100%">
                  <el-option label="顶部" value="top" />
                  <el-option label="底部" value="bottom" />
                  <el-option label="左侧" value="left" />
                  <el-option label="右侧" value="right" />
                </el-select>
              </ConfigRow>
            </ConfigGroup>

            <ConfigGroup title="坐标轴与标签">
              <ConfigRow label="网格线"><el-switch v-model="styleConfig.showGrid" size="small" /></ConfigRow>
              <ConfigRow label="X 轴旋转">
                <el-select v-model="styleConfig.axisRotate" size="small" style="width: 100%">
                  <el-option label="自动" :value="-1" />
                  <el-option label="0°" :value="0" />
                  <el-option label="30°" :value="30" />
                  <el-option label="45°" :value="45" />
                  <el-option label="60°" :value="60" />
                </el-select>
              </ConfigRow>
              <ConfigRow label="显示数值"><el-switch v-model="styleConfig.labelShow" size="small" /></ConfigRow>
              <ConfigRow label="数值格式">
                <el-select v-model="styleConfig.valueFormat" size="small" style="width: 100%">
                  <el-option label="原始数值" value="NONE" />
                  <el-option label="万" value="WAN" />
                  <el-option label="亿" value="YI" />
                  <el-option label="百分比" value="PERCENT" />
                </el-select>
              </ConfigRow>
              <ConfigRow label="小数位"><el-input-number v-model="styleConfig.decimalDigits" :min="0" :max="6" size="small" controls-position="right" style="width: 96px" /></ConfigRow>
              <ConfigRow label="千分位"><el-switch v-model="styleConfig.thousand" size="small" /></ConfigRow>
            </ConfigGroup>

            <ConfigGroup title="配色">
              <div class="e-palette-grid">
                <button
                  v-for="p in BI_PALETTES"
                  :key="p.key"
                  class="e-palette"
                  :class="{ active: (styleConfig.colorTheme || 'default') === p.key }"
                  :title="p.desc"
                  @click="styleConfig.colorTheme = p.key; delete styleConfig.palette"
                >
                  <span class="e-palette-dots">
                    <i v-for="c in p.colors.slice(0, 5)" :key="c" :style="{ background: c }" />
                  </span>
                  <span class="e-palette-name">{{ p.label }}</span>
                </button>
              </div>
            </ConfigGroup>

            <ConfigGroup title="容器">
              <ConfigRow label="背景色"><el-color-picker v-model="styleConfig.bgColor" size="small" :predefine="CONTAINER_BG_PRESETS" /></ConfigRow>
              <ConfigRow label="圆角"><el-input-number v-model="styleConfig.borderRadius" :min="0" :max="24" size="small" controls-position="right" style="width: 96px" /></ConfigRow>
              <ConfigRow label="边框"><el-input-number v-model="styleConfig.borderWidth" :min="0" :max="4" size="small" controls-position="right" style="width: 96px" /></ConfigRow>
            </ConfigGroup>

            <ConfigGroup title="交互">
              <ConfigRow label="点击图表">
                <el-select v-model="clickMode" size="small" style="width: 100%">
                  <el-option v-if="clickModeIsDataset" label="联动筛选（同页其他图表）" value="LINKAGE" />
                  <el-option label="下钻明细" value="DRILL" />
                  <el-option label="无交互" value="NONE" />
                </el-select>
              </ConfigRow>
              <div class="e-hint">{{ clickModeHint }}</div>
            </ConfigGroup>

            <!-- 指标卡专属 -->
            <ConfigGroup v-if="selectedItems[0].chartType === 'NUMBER'" title="指标卡">
              <ConfigRow label="指标名称"><el-input v-model="styleConfig.metricName" size="small" placeholder="默认取组件标题" /></ConfigRow>
              <ConfigRow label="单位"><el-input v-model="styleConfig.unit" size="small" placeholder="如 元 / 单" /></ConfigRow>
              <ConfigRow label="副标题"><el-input v-model="styleConfig.metricSubtitle" size="small" /></ConfigRow>
              <ConfigRow label="迷你趋势"><el-switch v-model="styleConfig.spark" size="small" /></ConfigRow>
              <ConfigRow label="对比模式">
                <el-select v-model="styleConfig.metricMode" size="small" style="width: 100%">
                  <el-option label="基础" value="basic" />
                  <el-option label="对比（环比）" value="compare" />
                </el-select>
              </ConfigRow>
              <ConfigRow v-if="styleConfig.metricMode === 'compare'" label="对比标签"><el-input v-model="styleConfig.compareLabel" size="small" placeholder="环比 / 同比" /></ConfigRow>
            </ConfigGroup>

            <!-- 条件格式（按来源绑定） -->
            <ConfigGroup title="条件格式">
              <div class="e-hint">公共池字段与私有字段可分别绑定规则；公共规则与私有规则互不覆盖。</div>
              <div v-for="(rule, ri) in styleConfig.conditionalFormats" :key="rule.id" class="e-cf-card">
                <div class="e-cf-head">
                  <el-select v-model="rule.type" size="small" style="width: 106px">
                    <el-option v-for="(label, key) in CONDITIONAL_TYPE_LABELS" :key="key" :label="label" :value="key" />
                  </el-select>
                  <el-switch v-model="rule.enabled" size="small" />
                  <button class="bi-icon-btn xs danger" @click="styleConfig.conditionalFormats!.splice(ri, 1)"><el-icon><Close /></el-icon></button>
                </div>
                <div class="e-cf-row">
                  <el-select v-model="rule.fieldCode" size="small" clearable placeholder="全部字段" style="flex: 1">
                    <el-option v-for="f in componentFieldOptions" :key="f.fieldCode" :label="f.fieldName + (f.source === 'PUBLIC' ? ' · 公共' : ' · 私有')" :value="f.fieldCode" />
                  </el-select>
                  <el-select v-model="rule.source" size="small" style="width: 96px">
                    <el-option label="全部来源" value="ALL" />
                    <el-option label="公共字段" value="PUBLIC" />
                    <el-option label="私有字段" value="PRIVATE" />
                  </el-select>
                </div>

                <template v-if="rule.type === 'THRESHOLD' || rule.type === 'ICON_SET' || rule.type === 'TEXT_TAG'">
                  <div class="e-cf-row">
                    <el-select v-model="rule.operator" size="small" style="width: 76px">
                      <el-option v-for="(label, key) in CONDITIONAL_OP_LABELS" :key="key" :label="label" :value="key" />
                    </el-select>
                    <el-input-number v-model="rule.value" size="small" controls-position="right" style="flex: 1; min-width: 0" :step="0.1" />
                    <el-input-number v-if="rule.operator === 'BETWEEN'" v-model="rule.value2" size="small" controls-position="right" style="width: 92px" :step="0.1" />
                  </div>
                </template>

                <div class="e-cf-row">
                  <span class="e-cf-label">{{ rule.type === 'COLOR_SCALE' ? '低值色' : rule.type === 'DATA_BAR' ? '数据条色' : '颜色' }}</span>
                  <el-color-picker v-model="rule.color" size="small" :predefine="RULE_COLORS" />
                  <template v-if="rule.type === 'COLOR_SCALE'">
                    <span class="e-cf-label">高值色</span>
                    <el-color-picker v-model="rule.color2" size="small" :predefine="RULE_COLORS" />
                  </template>
                  <template v-if="rule.type === 'ICON_SET'">
                    <el-select v-model="rule.icon" size="small" style="width: 82px">
                      <el-option label="▲ 上升" value="UP" />
                      <el-option label="▼ 下降" value="DOWN" />
                      <el-option label="⚑ 标记" value="FLAG" />
                      <el-option label="★ 重点" value="STAR" />
                    </el-select>
                  </template>
                  <template v-if="rule.type === 'TEXT_TAG'">
                    <el-input v-model="rule.text" size="small" placeholder="标签文字，如 达标" style="flex: 1" />
                  </template>
                </div>
              </div>
              <el-button size="small" plain :icon="Plus" @click="addConditionalRule">添加条件格式</el-button>
            </ConfigGroup>
          </div>
        </template>

        <!-- 多选批量 -->
        <template v-else>
          <div class="e-side-title"><el-icon><Operation /></el-icon>批量操作 ({{ selectedItems.length }})</div>
          <div class="e-panel bi-scroll">
            <ConfigGroup title="对齐">
              <div class="e-align-grid">
                <el-button size="small" @click="batchAlign('left')">左对齐</el-button>
                <el-button size="small" @click="batchAlign('hcenter')">水平居中</el-button>
                <el-button size="small" @click="batchAlign('right')">右对齐</el-button>
                <el-button size="small" @click="batchAlign('top')">顶部对齐</el-button>
                <el-button size="small" @click="batchAlign('vcenter')">垂直居中</el-button>
                <el-button size="small" @click="batchAlign('bottom')">底部对齐</el-button>
              </div>
            </ConfigGroup>
            <ConfigGroup title="分布">
              <div class="e-align-grid">
                <el-button size="small" @click="batchDistribute('horizontal')">水平等距</el-button>
                <el-button size="small" @click="batchDistribute('vertical')">垂直等距</el-button>
              </div>
            </ConfigGroup>
            <ConfigGroup title="删除">
              <el-button type="danger" size="small" plain :icon="Delete" @click="batchDelete">批量删除 ({{ selectedItems.length }})</el-button>
            </ConfigGroup>
          </div>
        </template>
      </aside>
    </div>

    <!-- ==================== 发布弹窗 ==================== -->
    <el-dialog v-model="publishDialog" :title="dashboard.status === 2 ? '发布新版本' : '发布上线'" width="460px" destroy-on-close>
      <div class="e-publish-summary">
        <div class="e-publish-item"><span>看板</span><b>{{ dashboard.name }}</b></div>
        <div class="e-publish-item"><span>标签页</span><b>{{ boards.length }} 个</b></div>
        <div class="e-publish-item"><span>组件</span><b>{{ items.length }} 个</b></div>
        <div class="e-publish-item"><span>即将生成</span><b class="primary">v{{ (dashboard.version || 0) + 1 }}</b></div>
      </div>
      <div class="e-publish-field">
        <label>变更说明</label>
        <el-input v-model="publishRemark" type="textarea" :rows="3" placeholder="简要描述本次发布内容（可选）" />
      </div>
      <p class="e-publish-tip">发布将保存当前草稿并生成不可变快照；查看端只读取最新上线版本，草稿改动不会提前暴露。</p>
      <template #footer>
        <el-button @click="publishDialog = false">取消</el-button>
        <el-button type="primary" :loading="saving" @click="doPublish">确认发布 v{{ (dashboard.version || 0) + 1 }}</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { type Component, computed, nextTick, onBeforeUnmount, onMounted, reactive, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ElMessage, ElMessageBox } from 'element-plus'
import { useI18n } from 'vue-i18n'
import {
  Aim, ArrowDown, ArrowLeft, Bottom, Brush, Check, Close, Coin, Connection, CopyDocument, DataAnalysis, DataLine,
  Delete, Document, EditPen, Filter, FullScreen, Grid, Hide, Histogram, Loading, Location, Lock, MagicStick, Menu,
  Moon, Mouse, Odometer, Operation, PieChart, Plus, RefreshLeft, RefreshRight, Search, Setting, Sunny, Tickets,
  Top, TrendCharts, Unlock, View, ZoomIn, ZoomOut,
} from '@element-plus/icons-vue'
import ChartRenderer from '@/components/chart/ChartRenderer.vue'
import {
  BI_PALETTES, CHART_TYPE_LIST, CONDITIONAL_OP_LABELS, CONDITIONAL_TYPE_LABELS, buildDatasetQuery, chartTypeLabel,
  defaultStyleConfig, isDatasetConfig, parseStyle, type ChartStyleConfig, type ConditionalFormatRule,
} from '@/components/chart/chartConfig'
import {
  createDashboardPage, deleteDashboardPage, executeItem, getDashboard,
  isOrderDashboardItem, listBoards, listDashboardItems, listDashboardPages, publishDashboard, saveDraft,
  updateDashboardPage, type DashboardPage,
} from '@/api/visual'
import { pageDatasets as fetchDatasets, queryDatasetChart } from '@/api/dataset'
import { martModelDetail, pageMartMarket } from '@/api/mart'
import type {
  ChartType, DatasetField, ItemDataConfig, QueryResult, VisualBoard, VisualDashboard,
  VisualDashboardItem, VisualDataset,
} from '@/types'

interface EditorBoard extends VisualBoard {
  id: string
  name: string
  boardName: string
  canvasWidth?: number
  canvasHeight?: number
  canvasBg?: string
}

interface PublicField {
  itemId?: string
  code: string
  name: string
  kind: 'DIMENSION' | 'METRIC'
  modelName: string
  mapped: boolean
  mappedCode: string
}

interface GlobalFilterConfig {
  id: string
  label: string
  fieldCode: string
  type: 'SELECT' | 'INPUT' | 'DATE' | 'DATE_RANGE'
  placeholder?: string
  defaultValue?: string | string[]
  scope: string
}

const route = useRoute()
const router = useRouter()
const { t } = useI18n()
const dashboardId = computed(() => route.params.id as string)

/* ==================== 基础状态 ==================== */
const theme = ref<'light' | 'dark'>('light')
const fullscreen = ref(false)
const saving = ref(false)
const editingName = ref(false)
const nameInputRef = ref<{ focus?: () => void }>()
const editingTabId = ref('')
const tabInputRef = ref<any>()
const editingLayerId = ref('')
const publishDialog = ref(false)
const publishRemark = ref('')

const dashboard = ref<VisualDashboard>({})
const boards = ref<EditorBoard[]>([])
const pages = ref<DashboardPage[]>([])
const activeBoardId = ref('')
const activePageId = ref('')

/* ==================== 左侧面板 ==================== */
const leftTab = ref<'components' | 'data' | 'layers'>('components')
const leftTabs = [
  { key: 'components', label: '图表', icon: Histogram },
  { key: 'data', label: '数据', icon: Menu },
  { key: 'layers', label: '图层', icon: MagicStick },
] as const
const componentSearch = ref('')
const dragCompType = ref('')
const fieldSearch = ref('')
const selectedDatasetId = ref('')

const groupedComponents = computed(() => {
  const s = componentSearch.value.trim().toLowerCase()
  const list = s ? CHART_TYPE_LIST.filter((c) => c.label.toLowerCase().includes(s) || c.type.toLowerCase().includes(s)) : CHART_TYPE_LIST
  const groups: { group: string; items: typeof CHART_TYPE_LIST }[] = []
  for (const c of list) {
    let g = groups.find((x) => x.group === c.group)
    if (!g) { g = { group: c.group, items: [] }; groups.push(g) }
    g.items.push(c)
  }
  return groups
})

/* 图标解析 */
const ICON_MAP: Record<string, Component> = {
  Odometer, Tickets, Histogram, Operation, DataLine, TrendCharts, DataAnalysis, PieChart, Filter, Aim, Grid, Location,
  MagicStick, Menu, Setting,
}
function resolveIcon(name?: string): Component { return (name && ICON_MAP[name]) || Grid }
function iconOf(type?: string): string { return CHART_TYPE_LIST.find((c) => c.type === type)?.icon || 'Grid' }

/* ==================== 数据集 & 公共池 ==================== */
const datasets = ref<VisualDataset[]>([])
const activeDataset = computed(() => datasets.value.find((d) => d.id === selectedDatasetId.value))
const privateFields = computed(() => activeDataset.value?.fields || [])
const filteredPrivateFields = computed(() => {
  const s = fieldSearch.value.trim().toLowerCase()
  if (!s) return privateFields.value
  return privateFields.value.filter((f) => (f.fieldName || '').toLowerCase().includes(s) || (f.fieldCode || '').toLowerCase().includes(s))
})

const publicPool = ref<Omit<PublicField, 'mapped' | 'mappedCode'>[]>([])
const publicLoading = ref(false)
const publicFields = computed<PublicField[]>(() => {
  const codes = new Set((activeDataset.value?.fields || []).map((f) => f.fieldCode))
  return publicPool.value
    .map((f) => ({ ...f, mapped: codes.has(f.code), mappedCode: f.code }))
    .sort((a, b) => Number(b.mapped) - Number(a.mapped))
})
const filteredPublicFields = computed(() => {
  const s = fieldSearch.value.trim().toLowerCase()
  if (!s) return publicFields.value
  return publicFields.value.filter((f) => (f.name || '').toLowerCase().includes(s) || (f.code || '').toLowerCase().includes(s) || (f.modelName || '').toLowerCase().includes(s))
})

async function loadDatasets() {
  try {
    const r = await fetchDatasets({ current: 1, size: 200, status: 'PUBLISHED' })
    datasets.value = r.records || []
    if (datasets.value.length && !datasets.value.some((d) => d.id === selectedDatasetId.value)) selectedDatasetId.value = datasets.value[0].id || ''
  } catch {
    try {
      const r = await fetchDatasets({ current: 1, size: 200 })
      datasets.value = r.records || []
      if (datasets.value.length && !selectedDatasetId.value) selectedDatasetId.value = datasets.value[0].id || ''
    } catch { datasets.value = [] }
  }
}

async function loadPublicPool() {
  publicLoading.value = true
  try {
    const page = await pageMartMarket({ current: 1, size: 50 })
    const models = (page.records || []).slice(0, 20)
    const collected: Omit<PublicField, 'mapped' | 'mappedCode'>[] = []
    const seen = new Set<string>()
    await Promise.all(models.map(async (m) => {
      if (!m.id) return
      try {
        const detail = await martModelDetail(m.id)
        for (const met of detail.metrics || []) {
          const code = met.metricCode || ''
          if (!code || seen.has('M:' + code)) continue
          seen.add('M:' + code)
          collected.push({ itemId: met.id, code, name: met.metricName || code, kind: 'METRIC', modelName: m.modelName || '' })
        }
        for (const dim of detail.dimensions || []) {
          const code = dim.dimCode || ''
          if (!code || seen.has('D:' + code)) continue
          seen.add('D:' + code)
          collected.push({ itemId: dim.id, code, name: dim.dimName || code, kind: 'DIMENSION', modelName: m.modelName || '' })
        }
      } catch { /* 单个模型失败忽略 */ }
    }))
    publicPool.value = collected
  } catch {
    publicPool.value = []
  } finally {
    publicLoading.value = false
  }
}

function onPoolDatasetChange() {
  if (selectedItems.value.length === 1 && !isModelMode.value && selectedItems.value[0].locked !== 1) {
    dataConfig.datasetId = selectedDatasetId.value
  }
}

/* ==================== 组件状态 ==================== */
const items = ref<VisualDashboardItem[]>([])
const selectedIds = ref<string[]>([])
const removedIds: string[] = []
const removedBoardIds: string[] = []
const persistedBoardIds = ref<Set<string>>(new Set())

const boardItems = computed(() => {
  if (boards.value.length) {
    const base = items.value.filter((i) => i.boardId === activeBoardId.value)
    const orphans = items.value.filter((i) => !i.boardId)
    return activeBoardId.value === boards.value[0]?.id ? [...base, ...orphans] : base
  }
  if (pages.value.length) return items.value.filter((i) => i.pageId === activePageId.value || !i.pageId)
  return items.value
})
const reverseBoardItems = computed(() => [...boardItems.value].reverse())
const visibleBoardItems = computed(() => boardItems.value.filter((i) => i.visible !== 0))
const hiddenCount = computed(() => boardItems.value.length - visibleBoardItems.value.length)
const selectedItems = computed(() => items.value.filter((i) => selectedIds.value.includes(i.id || '')))

/* ==================== 画布 ==================== */
const CANVAS_PRESETS = [
  { label: 'PC 看板 1920×1080', value: '1920x1080', width: 1920, height: 1080 },
  { label: '宽屏看板 1920×1200', value: '1920x1200', width: 1920, height: 1200 },
  { label: '标准报表 1440×900', value: '1440x900', width: 1440, height: 900 },
  { label: '数据大屏 3840×2160', value: '3840x2160', width: 3840, height: 2160 },
  { label: '移动端 375×667', value: '375x667', width: 375, height: 667 },
]
const canvasSizePreset = ref('1920x1080')
const canvasWidth = ref(1920)
const canvasHeight = ref(1080)
const canvasBg = ref('#f3f6fc')
const zoom = ref(0.7)
const showGrid = ref(true)
const snapToGrid = ref(true)
const gridSize = ref(10)
const CANVAS_BG_PRESETS = ['#f3f6fc', '#eef2f9', '#f8fafd', '#ffffff', '#eef4fb', '#0d1424']
const CONTAINER_BG_PRESETS = ['#ffffff', '#f8fafd', '#f3f6fc', '#eef4fb', '#ffffff']
const RULE_COLORS = ['#14724f', '#ab3741', '#215dba', '#855810', '#6a45c2']

function onCanvasSizeChange(val: string) {
  const p = CANVAS_PRESETS.find((s) => s.value === val)
  if (p) { canvasWidth.value = p.width; canvasHeight.value = p.height; pushHistory(); fitCanvas() }
}
function zoomIn() { zoom.value = Math.min(1.5, +(zoom.value + 0.1).toFixed(2)) }
function zoomOut() { zoom.value = Math.max(0.3, +(zoom.value - 0.1).toFixed(2)) }
function fitCanvas() {
  const w = canvasAreaEl.value?.clientWidth || 1100
  const rights = boardItems.value.map((i) => (i.posX || 0) + (i.width || 400))
  const contentW = rights.length ? Math.max(...rights) + 48 : canvasWidth.value
  zoom.value = Math.min(0.9, Math.max(0.35, (w - 64) / Math.max(1, contentW)))
}

const canvasStyle = computed(() => ({
  width: `${canvasWidth.value}px`,
  height: `${canvasHeight.value}px`,
  backgroundColor: canvasBg.value,
  transform: `scale(${zoom.value})`,
  transformOrigin: 'top left',
}))
const stageStyle = computed(() => ({
  width: `${Math.round(canvasWidth.value * zoom.value)}px`,
  height: `${Math.round(canvasHeight.value * zoom.value)}px`,
}))
const gridStyle = computed(() => ({
  backgroundSize: `${gridSize.value * 2}px ${gridSize.value * 2}px`,
  backgroundImage: `radial-gradient(circle, ${theme.value === 'dark' ? 'rgba(255,255,255,.07)' : 'rgba(30,41,59,.08)'} 1px, transparent 1px)`,
}))

/* ==================== 全局筛选配置 ==================== */
const globalFilters = ref<GlobalFilterConfig[]>([])
const globalFilterFieldOptions = computed(() => {
  const out: { label: string; value: string }[] = []
  const seen = new Set<string>()
  for (const ds of datasets.value) {
    for (const f of ds.fields || []) {
      if (f.fieldType !== 'DIMENSION' || !f.fieldCode || seen.has(f.fieldCode)) continue
      seen.add(f.fieldCode)
      out.push({ label: `${ds.name} · ${f.fieldName || f.fieldCode}`, value: f.fieldCode })
    }
  }
  return out
})
function addGlobalFilter() {
  pushHistory()
  globalFilters.value.push({
    id: `gf_${Date.now()}_${Math.random().toString(36).slice(2, 5)}`,
    label: '',
    fieldCode: globalFilterFieldOptions.value[0]?.value || '',
    type: 'SELECT',
    placeholder: '全部',
    defaultValue: '',
    scope: 'ALL',
  })
}

/* ==================== 标签页 / 页面 ==================== */
function normalizeBoard(b: any): EditorBoard {
  const name = b.boardName || b.name || '分析板'
  return {
    ...b,
    id: b.id || `board_${Date.now()}`,
    name,
    boardName: name,
    icon: b.icon || 'DataAnalysis',
    status: b.status ?? 1,
    sortOrder: b.sortOrder ?? 0,
    canvasWidth: b.canvasWidth || 1920,
    canvasHeight: b.canvasHeight || 1080,
    canvasBg: b.canvasBg || '',
  }
}
function switchBoard(board: EditorBoard) {
  activeBoardId.value = board.id
  selectedIds.value = []
  if (board.canvasWidth) canvasWidth.value = board.canvasWidth
  if (board.canvasHeight) canvasHeight.value = board.canvasHeight
  if (board.canvasBg) canvasBg.value = board.canvasBg
  nextTick(() => fitCanvas())
}
function addBoard() {
  pushHistory()
  const newBoard = normalizeBoard({
    id: `board_${Date.now()}`,
    dashboardId: dashboardId.value,
    name: `标签页 ${boards.value.length + 1}`,
    layoutMode: 'CANVAS',
    canvasWidth: 1920,
    canvasHeight: 1080,
    sortOrder: boards.value.length,
    status: 1,
  })
  boards.value.push(newBoard)
  activeBoardId.value = newBoard.id
  selectedIds.value = []
}
function startEditTab(board: EditorBoard) { editingTabId.value = board.id }
function finishEditTab(board: EditorBoard) {
  editingTabId.value = ''
  const name = (board.name || '').trim() || '未命名标签页'
  board.name = name
  board.boardName = name
}
async function closeBoard(board: EditorBoard) {
  if (boards.value.length <= 1) { ElMessage.warning('至少保留一个标签页'); return }
  try {
    await ElMessageBox.confirm(`删除标签页「${board.name}」？该标签页下的组件会一并移除。`, '删除标签页', { type: 'warning' })
  } catch { return }
  pushHistory()
  const ids = items.value.filter((i) => i.boardId === board.id).map((i) => i.id).filter((id): id is string => !!id)
  for (const id of ids) removeItemSilently(id)
  if (persistedBoardIds.value.has(board.id)) removedBoardIds.push(board.id)
  boards.value = boards.value.filter((b) => b.id !== board.id)
  activeBoardId.value = boards.value[0]?.id || ''
  selectedIds.value = []
}
async function duplicateBoardTab(board: EditorBoard) {
  pushHistory()
  const newId = `board_${Date.now()}`
  const copy = normalizeBoard({ ...board, id: newId, name: board.name + ' 副本', boardName: board.name + ' 副本', sortOrder: boards.value.length })
  boards.value.push(copy)
  for (const item of items.value.filter((i) => i.boardId === board.id)) {
    const cloned: VisualDashboardItem = { ...item, id: `item_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`, boardId: newId, posX: (item.posX || 0) + 20, posY: (item.posY || 0) + 20 }
    items.value.push(cloned)
    void refreshItem(cloned)
  }
  activeBoardId.value = newId
}
function toggleBoardHidden(board: EditorBoard) {
  board.status = board.status === 0 ? 1 : 0
  ElMessage.success(board.status === 0 ? '已隐藏：发布后查看端不显示该标签页' : '已取消隐藏')
}
function onTabCommand(cmd: string, board: EditorBoard) {
  if (cmd === 'rename') startEditTab(board)
  else if (cmd === 'duplicate') void duplicateBoardTab(board)
  else if (cmd === 'toggle') toggleBoardHidden(board)
  else if (cmd === 'delete') void closeBoard(board)
}
let tabDragFromIdx = -1
function onTabDragStart(e: DragEvent, idx: number) { tabDragFromIdx = idx; e.dataTransfer!.effectAllowed = 'move' }
function onTabDrop(e: DragEvent, toIdx: number) {
  if (tabDragFromIdx >= 0 && tabDragFromIdx !== toIdx) {
    pushHistory()
    const moved = boards.value.splice(tabDragFromIdx, 1)[0]
    boards.value.splice(toIdx, 0, moved)
    boards.value.forEach((b, i) => (b.sortOrder = i))
  }
  tabDragFromIdx = -1
}

async function loadPages() {
  try { pages.value = (await listDashboardPages(dashboardId.value)) || [] } catch { pages.value = [] }
  if (pages.value.length && (!activePageId.value || !pages.value.some((p) => p.id === activePageId.value))) {
    activePageId.value = pages.value[0].id || ''
  }
  for (const it of items.value) if (!it.pageId && !it.boardId && pages.value.length) it.pageId = pages.value[0].id
}
async function addPage() {
  try {
    const page = await createDashboardPage(dashboardId.value, { pageName: `页面 ${pages.value.length + 1}` })
    pages.value.push(page)
    activePageId.value = page.id || ''
  } catch (e: any) { ElMessage.error(e?.message || '新建页面失败') }
}
async function renamePage(p: DashboardPage) {
  try {
    const { value } = await ElMessageBox.prompt('页面名称', t('dbView.renamePage'), { inputValue: p.pageName || '' })
    if (!value?.trim()) return
    await updateDashboardPage(dashboardId.value, p.id, { ...p, pageName: value.trim() })
    await loadPages()
  } catch { /* cancelled */ }
}
async function removePage(p: DashboardPage) {
  if (pages.value.length <= 1) return
  try {
    await ElMessageBox.confirm(t('dbView.deletePage'), '删除页面', { type: 'warning' })
    await deleteDashboardPage(dashboardId.value, p.id)
    await loadPages()
  } catch { /* cancelled */ }
}

/* ==================== 数据配置 / 样式配置 ==================== */
const defaultDataConfig = (): ItemDataConfig & Record<string, any> => ({
  mode: 'DATASET', datasetId: selectedDatasetId.value || '', dimensions: [], metrics: [], filters: [], sorts: [], limit: 1000,
})
const dataConfig = reactive<ItemDataConfig & Record<string, any>>(defaultDataConfig())
const styleConfig = reactive<ChartStyleConfig>(defaultStyleConfig())

/* 组件点击交互配置（存于 item.config.clickMode） */
function readItemConfig(item?: VisualDashboardItem | null): Record<string, any> {
  if (!item?.config) return {}
  try {
    const v = JSON.parse(item.config)
    return v && typeof v === 'object' ? v : {}
  } catch { return {} }
}
const clickModeIsDataset = computed(() => {
  const item = selectedItems.value[0]
  return !!item && isDatasetConfig(parseJson(item.dataConfig))
})
const clickMode = computed<string>({
  get() {
    const item = selectedItems.value[0]
    if (!item) return 'LINKAGE'
    const cfg = readItemConfig(item)
    if (cfg.clickMode) return cfg.clickMode
    return isDatasetConfig(parseJson(item.dataConfig)) ? 'LINKAGE' : 'DRILL'
  },
  set(mode: string) {
    const item = selectedItems.value[0]
    if (!item) return
    pushHistory()
    const cfg = readItemConfig(item)
    const defaultMode = isDatasetConfig(parseJson(item.dataConfig)) ? 'LINKAGE' : 'DRILL'
    if (mode === defaultMode) delete cfg.clickMode
    else cfg.clickMode = mode
    item.config = Object.keys(cfg).length ? JSON.stringify(cfg) : ''
  },
})
const clickModeHint = computed(() => {
  if (clickMode.value === 'NONE') return '展示态禁用点击交互。'
  if (clickMode.value === 'DRILL') {
    return clickModeIsDataset.value
      ? '点击图形数据点，按该维度值查询数据表明细（最多 200 行）。'
      : '点击图形数据点，按组件「下钻 SQL」查询明细（未配置时回退原查询 SQL）。'
  }
  return '点击图形数据点，按该维度值联动筛选同页其他数据集组件。'
})

const isModelMode = computed(() => parseJson(selectedItems.value[0]?.dataConfig).mode === 'MODEL')
const modelConfigName = computed(() => parseJson(selectedItems.value[0]?.dataConfig).modelName || '')
const isModelModeOf = (item: VisualDashboardItem) => parseJson(item.dataConfig).mode === 'MODEL'
const canEditSelected = computed(() => selectedItems.value.length === 1 && !selectedItems.value[0].locked && !isModelMode.value)

const componentFieldOptions = computed(() => {
  const out: { fieldCode: string; fieldName: string; source: 'PUBLIC' | 'PRIVATE' }[] = []
  const seen = new Set<string>()
  for (const d of dataConfig.dimensions || []) {
    if (d.fieldCode && !seen.has(d.fieldCode)) { seen.add(d.fieldCode); out.push({ fieldCode: d.fieldCode, fieldName: d.fieldName || d.fieldCode, source: (d as any).source === 'PUBLIC' ? 'PUBLIC' : 'PRIVATE' }) }
  }
  for (const m of dataConfig.metrics || []) {
    if (m.fieldCode && !seen.has(m.fieldCode)) { seen.add(m.fieldCode); out.push({ fieldCode: m.fieldCode, fieldName: m.fieldName || m.fieldCode, source: (m as any).source === 'PUBLIC' ? 'PUBLIC' : 'PRIVATE' }) }
  }
  return out
})
const datasetFieldLabels = computed<Record<string, string>>(() => {
  const map: Record<string, string> = {}
  for (const ds of datasets.value) {
    for (const f of ds.fields || []) if (f.fieldCode && f.fieldName) map[f.fieldCode] = f.fieldName
  }
  return map
})
const fieldOptions = computed(() => {
  const map = new Map<string, string>()
  for (const f of privateFields.value) if (f.fieldCode) map.set(f.fieldCode, f.fieldName || f.fieldCode)
  for (const f of publicFields.value) if (f.mapped && !map.has(f.code)) map.set(f.code, f.name)
  for (const f of componentFieldOptions.value) if (!map.has(f.fieldCode)) map.set(f.fieldCode, f.fieldName)
  return Array.from(map.entries()).map(([fieldCode, fieldName]) => ({ fieldCode, fieldName }))
})

function parseJson(text?: string | null): Record<string, any> {
  if (!text) return {}
  try { const v = JSON.parse(text); return v && typeof v === 'object' ? v : {} } catch { return {} }
}

let configSyncing = false
let dataRefreshTimer: ReturnType<typeof setTimeout> | null = null
function loadConfigFromItem(item: VisualDashboardItem) {
  configSyncing = true
  const parsedData = parseJson(item.dataConfig)
  const d = { ...defaultDataConfig(), ...parsedData }
  if (!d.mode && d.datasetId) d.mode = 'DATASET'
  const lookup = (code: string) => {
    for (const ds of datasets.value) {
      const hit = (ds.fields || []).find((f) => f.fieldCode === code)
      if (hit?.fieldName) return hit.fieldName
    }
    return code
  }
  if (Array.isArray(d.dimensions)) {
    d.dimensions = d.dimensions.map((dim: any) => ({ ...dim, fieldName: dim.fieldName || dim.alias || lookup(dim.fieldCode) }))
  }
  if (Array.isArray(d.metrics)) {
    d.metrics = d.metrics.map((m: any) => ({ ...m, fieldName: m.fieldName || m.alias || lookup(m.fieldCode), aggType: m.aggType || 'SUM' }))
  }
  if (Array.isArray(d.sorts)) {
    d.sorts = d.sorts
      .map((srt: any) => ({ fieldCode: srt.fieldCode || srt.field || '', direction: String(srt.direction || srt.order || 'ASC').toUpperCase() }))
      .filter((srt: any) => !!srt.fieldCode)
  }
  if (Array.isArray(d.filters)) {
    d.filters = d.filters
      .map((f: any) => ({
        fieldCode: f.fieldCode || f.field || '',
        operator: String(f.operator || f.op || 'EQ').toUpperCase(),
        values: Array.isArray(f.values) ? f.values.map((v: any) => String(v)) : (f.value != null && f.value !== '' ? [String(f.value)] : []),
      }))
      .filter((f: any) => !!f.fieldCode)
  }
  Object.keys(dataConfig).forEach((k) => delete (dataConfig as any)[k])
  Object.assign(dataConfig, d)
  const parsedStyle = parseStyle(item.styleConfig)
  const s = defaultStyleConfig()
  Object.keys(styleConfig).forEach((k) => delete (styleConfig as any)[k])
  Object.assign(styleConfig, s, parsedStyle, {
    title: { ...(s.title || {}), ...(parsedStyle.title || {}) },
    legend: { ...(s.legend || {}), ...(parsedStyle.legend || {}) },
    conditionalFormats: Array.isArray(parsedStyle.conditionalFormats) ? parsedStyle.conditionalFormats.map((r) => ({ ...r })) : [],
    bgColor: parsedStyle.bgColor || item.bgColor || '',
    borderRadius: parsedStyle.borderRadius ?? item.borderRadius ?? 12,
    borderWidth: parsedStyle.borderWidth ?? item.borderWidth ?? 1,
    axisRotate: parsedStyle.axisRotate ?? -1,
  })
  if (dataConfig.datasetId) {
    selectedDatasetId.value = dataConfig.datasetId
  } else if (selectedDatasetId.value) {
    dataConfig.datasetId = selectedDatasetId.value
  }
  nextTick(() => { configSyncing = false })
}

function syncConfigToItem() {
  if (configSyncing || selectedItems.value.length !== 1) return
  const item = selectedItems.value[0]
  if (item.locked) return
  const d = JSON.stringify(dataConfig)
  const changedData = d !== item.dataConfig
  if (changedData) item.dataConfig = d
  const st = JSON.stringify(styleConfig)
  if (st !== item.styleConfig) item.styleConfig = st
  if (styleConfig.bgColor) item.bgColor = styleConfig.bgColor
  if (styleConfig.borderRadius != null) item.borderRadius = Number(styleConfig.borderRadius)
  if (styleConfig.borderWidth != null) item.borderWidth = Number(styleConfig.borderWidth)
  if (changedData && isDatasetConfig(parseJson(item.dataConfig))) {
    if (dataRefreshTimer) clearTimeout(dataRefreshTimer)
    dataRefreshTimer = setTimeout(() => { void refreshItem(item) }, 600)
  }
}
watch(dataConfig, syncConfigToItem, { deep: true })
watch(styleConfig, syncConfigToItem, { deep: true })

function onDatasetSelectChange() {
  if (!dataConfig.datasetId) return
  selectedDatasetId.value = dataConfig.datasetId
  if (canEditSelected.value) {
    if (!dataConfig.dimensions?.length && !dataConfig.metrics?.length) {
      ElMessage.info('数据集已切换，请从下方字段资源添加维度与指标')
    }
  }
}
function addFilter() {
  if (!canEditSelected.value) return
  dataConfig.filters = [...(dataConfig.filters || []), { fieldCode: fieldOptions.value[0]?.fieldCode || '', operator: 'EQ', values: [] }]
}
function addSort() {
  if (!canEditSelected.value) return
  dataConfig.sorts = [...(dataConfig.sorts || []), { fieldCode: fieldOptions.value[0]?.fieldCode || '', direction: 'DESC' }]
}

/* ==================== 字段资源 → 添加到选中组件 ==================== */
function addFieldToSelected(f: { fieldCode: string; fieldName: string; kind: 'DIMENSION' | 'METRIC'; source: 'PUBLIC' | 'PRIVATE'; itemId?: string; aggType?: string }) {
  if (selectedItems.value.length !== 1) { ElMessage.info('请先在画布中选中一个组件'); return }
  const item = selectedItems.value[0]
  if (item.locked) { ElMessage.warning('组件已锁定，请先解锁'); return }
  if (isModelMode.value) { ElMessage.warning('模型语义图表请在「图表工作台」中编辑字段'); return }
  if (!dataConfig.datasetId && selectedDatasetId.value) dataConfig.datasetId = selectedDatasetId.value
  const code = f.fieldCode
  if (f.kind === 'DIMENSION') {
    const dims = dataConfig.dimensions || []
    if (!dims.some((d) => d.fieldCode === code && ((d as any).source || 'PRIVATE') === f.source)) {
      dataConfig.dimensions = [...dims, { fieldCode: code, fieldName: f.fieldName, sort: '', source: f.source, itemId: f.itemId } as any]
    }
  } else {
    const mets = dataConfig.metrics || []
    if (!mets.some((m) => m.fieldCode === code && ((m as any).source || 'PRIVATE') === f.source)) {
      dataConfig.metrics = [...mets, { fieldCode: code, fieldName: f.fieldName, aggType: f.aggType || 'SUM', source: f.source, itemId: f.itemId } as any]
    }
  }
}
function addPrivateField(f: DatasetField) {
  if (!canEditSelected.value) { if (selectedItems.value.length !== 1) ElMessage.info('请先在画布中选中一个组件'); return }
  addFieldToSelected({
    fieldCode: f.fieldCode, fieldName: f.fieldName, kind: f.fieldType === 'METRIC' ? 'METRIC' : 'DIMENSION',
    source: 'PRIVATE', aggType: f.aggType,
  })
}
function addPoolField(f: PublicField) {
  if (!f.mapped) { ElMessage.warning(`当前数据集未映射物理列「${f.code}」，无法添加`); return }
  if (!canEditSelected.value) { if (selectedItems.value.length !== 1) ElMessage.info('请先在画布中选中一个组件'); return }
  addFieldToSelected({ fieldCode: f.mappedCode, fieldName: f.name, kind: f.kind, source: 'PUBLIC', itemId: f.itemId })
}

function onPoolFieldDragStart(e: DragEvent, f: PublicField) {
  if (!f.mapped) return
  e.dataTransfer?.setData('application/json', JSON.stringify({ kind: f.kind, code: f.mappedCode, name: f.name, source: 'PUBLIC', itemId: f.itemId }))
}
function onPrivateFieldDragStart(e: DragEvent, f: DatasetField) {
  e.dataTransfer?.setData('application/json', JSON.stringify({ kind: f.fieldType === 'METRIC' ? 'METRIC' : 'DIMENSION', code: f.fieldCode, name: f.fieldName, source: 'PRIVATE', aggType: f.aggType }))
}
/** 拖拽字段到画布：若落在某个组件上则直接添加到该组件，否则添加到当前选中组件 */
function onCanvasDrop(e: DragEvent) {
  const rawField = e.dataTransfer?.getData('application/json')
  if (rawField) {
    try {
      const f = JSON.parse(rawField)
      const rect = canvasEl.value!.getBoundingClientRect()
      const x = (e.clientX - rect.left) / zoom.value
      const y = (e.clientY - rect.top) / zoom.value
      const target = [...visibleBoardItems.value].reverse().find((it) => x >= (it.posX || 0) && x <= (it.posX || 0) + (it.width || 0) && y >= (it.posY || 0) && y <= (it.posY || 0) + (it.height || 0))
      if (target?.id) selectItem(target.id)
      if (!canEditSelected.value) { ElMessage.info('请将字段拖到画布中的组件上'); return }
      addFieldToSelected({ fieldCode: f.code, fieldName: f.name, kind: f.kind, source: f.source || 'PRIVATE', itemId: f.itemId, aggType: f.aggType })
      return
    } catch { /* ignore */ }
  }
  const compType = e.dataTransfer?.getData('text/plain')
  if (compType && CHART_TYPE_LIST.some((c) => c.type === compType)) {
    const rect = canvasEl.value!.getBoundingClientRect()
    addComponent(compType, (e.clientX - rect.left) / zoom.value, (e.clientY - rect.top) / zoom.value)
  }
}
function onCompDragStart(e: DragEvent, comp: { type: string }) {
  dragCompType.value = comp.type
  e.dataTransfer?.setData('text/plain', comp.type)
  if (e.dataTransfer) e.dataTransfer.effectAllowed = 'copy'
}
function onCanvasDragOver(e: DragEvent) { if (e.dataTransfer) e.dataTransfer.dropEffect = 'copy' }

/* ==================== 条件格式 ==================== */
function addConditionalRule() {
  if (!styleConfig.conditionalFormats) styleConfig.conditionalFormats = []
  const rule: ConditionalFormatRule = {
    id: `cf_${Date.now()}_${Math.random().toString(36).slice(2, 5)}`,
    type: 'THRESHOLD',
    fieldCode: componentFieldOptions.value[0]?.fieldCode || '',
    source: 'ALL',
    operator: 'GTE',
    value: 0,
    color: '#14724f',
    color2: '#215dba',
    text: '达标',
    icon: 'UP',
    enabled: true,
  }
  styleConfig.conditionalFormats.push(rule)
}
function setChartType(type: ChartType) {
  if (selectedItems.value.length !== 1) return
  selectedItems.value[0].chartType = type
}

/* ==================== 选择 / 拖拽 / 缩放 ==================== */
const dragState = ref<{
  type: 'move' | 'resize'
  item: VisualDashboardItem | null
  dir?: string
  startX: number
  startY: number
  origX: number
  origY: number
  origW: number
  origH: number
  moved?: boolean
} | null>(null)
const HANDLES = ['n', 's', 'e', 'w', 'ne', 'nw', 'se', 'sw'] as const

const canvasEl = ref<HTMLDivElement>()
const canvasAreaEl = ref<HTMLDivElement>()

function getItemStyle(item: VisualDashboardItem) {
  const isModel = isModelModeOf(item)
  return {
    left: `${item.posX || 0}px`,
    top: `${item.posY || 0}px`,
    width: `${item.width || 400}px`,
    height: `${item.height || 300}px`,
    backgroundColor: item.bgColor || 'var(--bi-surface)',
    borderRadius: `${item.borderRadius ?? 12}px`,
    border: `${item.borderWidth ?? 1}px solid ${item.borderColor || 'var(--bi-border)'}`,
    zIndex: item.zIndex || 1,
  }
}

let currentConfigItemId = ''
function selectItem(id: string) {
  if (!id) return
  currentConfigItemId = id
  selectedIds.value = [id]
  const item = items.value.find((i) => i.id === id)
  if (!item) return
  loadConfigFromItem(item)
  if (dataConfig.datasetId) selectedDatasetId.value = dataConfig.datasetId
  leftTab.value = 'data'
}

function onItemMouseDown(e: MouseEvent, item: VisualDashboardItem) {
  if (item.locked) { selectItem(item.id || ''); leftTab.value = 'data'; return }
  dragState.value = {
    type: 'move', item, startX: e.clientX, startY: e.clientY,
    origX: item.posX || 0, origY: item.posY || 0, origW: item.width || 400, origH: item.height || 300, moved: false,
  }
  if (e.shiftKey) {
    if (selectedIds.value.includes(item.id || '')) selectedIds.value = selectedIds.value.filter((id) => id !== item.id)
    else selectedIds.value = [...selectedIds.value, item.id || '']
  } else if (!selectedIds.value.includes(item.id || '')) {
    selectItem(item.id || '')
  }
  e.preventDefault()
}
function onResizeStart(e: MouseEvent, item: VisualDashboardItem, dir: string) {
  if (item.locked) return
  pushHistory()
  dragState.value = {
    type: 'resize', item, dir, startX: e.clientX, startY: e.clientY,
    origX: item.posX || 0, origY: item.posY || 0, origW: item.width || 400, origH: item.height || 300, moved: true,
  }
  e.preventDefault(); e.stopPropagation()
}

function onCanvasMouseDown(e: MouseEvent) {
  const target = e.target as HTMLElement
  if (target === canvasEl.value || target.classList.contains('e-grid-bg')) {
    selectedIds.value = []
    if (e.shiftKey) {
      const rect = canvasEl.value!.getBoundingClientRect()
      selectionBox.value = { x: (e.clientX - rect.left) / zoom.value, y: (e.clientY - rect.top) / zoom.value, w: 0, h: 0 }
    }
  }
}
function onCanvasMouseMove(e: MouseEvent) {
  if (selectionBox.value) {
    const rect = canvasEl.value!.getBoundingClientRect()
    selectionBox.value.w = (e.clientX - rect.left) / zoom.value - selectionBox.value.x
    selectionBox.value.h = (e.clientY - rect.top) / zoom.value - selectionBox.value.y
    return
  }
  const st = dragState.value
  if (!st?.item) return
  const dx = (e.clientX - st.startX) / zoom.value
  const dy = (e.clientY - st.startY) / zoom.value
  if (st.type === 'move') {
    if (!st.moved) {
      if (Math.abs(dx) < 3 && Math.abs(dy) < 3) return
      st.moved = true
      pushHistory()
    }
    let nx = st.origX + dx
    let ny = st.origY + dy
    if (snapToGrid.value) { nx = Math.round(nx / gridSize.value) * gridSize.value; ny = Math.round(ny / gridSize.value) * gridSize.value }
    st.item.posX = Math.max(0, Math.round(nx))
    st.item.posY = Math.max(0, Math.round(ny))
  } else if (st.type === 'resize') {
    const dir = st.dir || ''
    const item = st.item
    if (dir.includes('e')) item.width = Math.max(160, Math.round(st.origW + dx))
    if (dir.includes('s')) item.height = Math.max(100, Math.round(st.origH + dy))
    if (dir.includes('w')) { const w = st.origW - dx; if (w >= 160) { item.posX = Math.round(st.origX + dx); item.width = Math.round(w) } }
    if (dir.includes('n')) { const h = st.origH - dy; if (h >= 100) { item.posY = Math.round(st.origY + dy); item.height = Math.round(h) } }
    if (snapToGrid.value) { item.width = Math.round((item.width || 0) / gridSize.value) * gridSize.value; item.height = Math.round((item.height || 0) / gridSize.value) * gridSize.value }
  }
}
function onCanvasMouseUp() {
  if (selectionBox.value) {
    const b = selectionBox.value
    const box = { x: b.w < 0 ? b.x + b.w : b.x, y: b.h < 0 ? b.y + b.h : b.y, w: Math.abs(b.w), h: Math.abs(b.h) }
    if (box.w > 5 || box.h > 5) {
      selectedIds.value = boardItems.value
        .filter((item) => {
          const ix = item.posX || 0, iy = item.posY || 0, iw = item.width || 400, ih = item.height || 300
          return ix >= box.x && iy >= box.y && ix + iw <= box.x + box.w && iy + ih <= box.y + box.h
        })
        .map((i) => i.id || '')
    }
    selectionBox.value = null
  }
  dragState.value = null
}
function onWheel(e: WheelEvent) { if (e.ctrlKey || e.metaKey) { if (e.deltaY < 0) zoomIn(); else zoomOut() } }

/* 框选 & 参考线 */
const selectionBox = ref<{ x: number; y: number; w: number; h: number } | null>(null)
const selectionBoxStyle = computed(() => {
  if (!selectionBox.value) return {}
  const b = selectionBox.value
  return { left: `${Math.min(b.x, b.x + b.w)}px`, top: `${Math.min(b.y, b.y + b.h)}px`, width: `${Math.abs(b.w)}px`, height: `${Math.abs(b.h)}px` }
})
const activeGuides = computed(() => {
  const guides: { type: string; style: Record<string, string> }[] = []
  const st = dragState.value
  if (st?.type === 'move' && st.item && selectedItems.value.length === 1) {
    const item = st.item
    const threshold = 8
    for (const other of boardItems.value) {
      if (other.id === item.id) continue
      const opx = other.posX || 0, opy = other.posY || 0, ow = other.width || 400, oh = other.height || 300
      const ix = item.posX || 0, iy = item.posY || 0, iw = item.width || 400, ih = item.height || 300
      if (Math.abs(ix - opx) < threshold) guides.push({ type: 'v', style: { left: `${opx}px` } })
      if (Math.abs(ix + iw - (opx + ow)) < threshold) guides.push({ type: 'v', style: { left: `${opx + ow}px` } })
      if (Math.abs(ix + iw / 2 - (opx + ow / 2)) < threshold) guides.push({ type: 'v', style: { left: `${opx + ow / 2}px` } })
      if (Math.abs(iy - opy) < threshold) guides.push({ type: 'h', style: { top: `${opy}px` } })
      if (Math.abs(iy + ih - (opy + oh)) < threshold) guides.push({ type: 'h', style: { top: `${opy + oh}px` } })
    }
  }
  return guides
})

/* 保存状态：与最近一次保存/加载时的快照对比 */
const dirty = ref(false)
let savedSnapshot = ''
function markSaved() { savedSnapshot = snapshot(); dirty.value = false }
watch(
  () => snapshot(),
  (val) => { if (savedSnapshot) dirty.value = val !== savedSnapshot },
)

/* ==================== 历史记录 ==================== */
let historyStack: string[] = []
let redoStack: string[] = []
const MAX_HISTORY = 50
const canUndo = ref(false)
const canRedo = ref(false)
function snapshot() {
  return JSON.stringify({ items: items.value, boards: boards.value, globalFilters: globalFilters.value, canvasWidth: canvasWidth.value, canvasHeight: canvasHeight.value, canvasBg: canvasBg.value })
}
function pushHistory() {
  historyStack.push(snapshot())
  if (historyStack.length > MAX_HISTORY) historyStack.shift()
  redoStack = []
  canUndo.value = historyStack.length > 0
  canRedo.value = false
}
function restoreState(json: string) {
  const prev = JSON.parse(json)
  items.value = prev.items || []
  boards.value = (prev.boards || []).map(normalizeBoard)
  globalFilters.value = prev.globalFilters || []
  canvasWidth.value = prev.canvasWidth || 1920
  canvasHeight.value = prev.canvasHeight || 1080
  canvasBg.value = prev.canvasBg || '#f3f6fc'
  selectedIds.value = []
  if (!boards.value.some((b) => b.id === activeBoardId.value)) activeBoardId.value = boards.value[0]?.id || ''
  for (const item of items.value) { if (item.id && !results[item.id]) void refreshItem(item) }
}
function undo() {
  if (!historyStack.length) return
  redoStack.push(snapshot())
  restoreState(historyStack.pop()!)
  canUndo.value = historyStack.length > 0
  canRedo.value = true
}
function redo() {
  if (!redoStack.length) return
  historyStack.push(snapshot())
  restoreState(redoStack.pop()!)
  canUndo.value = historyStack.length > 0
  canRedo.value = redoStack.length > 0
}

/* ==================== 组件操作 ==================== */
const loadingItems = reactive<Record<string, boolean>>({})
const results = reactive<Record<string, QueryResult>>({})
const itemErrors = reactive<Record<string, string>>({})

function addComponent(type: string, x?: number, y?: number) {
  pushHistory()
  const count = boardItems.value.length
  const isKpi = type === 'NUMBER'
  const newItem: VisualDashboardItem = {
    id: `item_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`,
    dashboardId: dashboardId.value,
    boardId: activeBoardId.value,
    pageId: pages.value.length ? activePageId.value : undefined,
    title: chartTypeLabel(type),
    chartType: type as ChartType,
    posX: x !== undefined ? Math.round(x) : 30 + (count % 4) * 24,
    posY: y !== undefined ? Math.round(y) : 30 + (count % 4) * 24,
    width: isKpi ? 260 : type === 'TABLE' ? 520 : 420,
    height: isKpi ? 116 : 300,
    dataConfig: JSON.stringify({ ...defaultDataConfig(), datasetId: selectedDatasetId.value || '' }),
    styleConfig: JSON.stringify(defaultStyleConfig()),
    zIndex: count + 1,
    visible: 1,
    locked: 0,
  }
  items.value.push(newItem)
  selectItem(newItem.id!)
}
function removeItemSilently(id: string) {
  const item = items.value.find((i) => i.id === id)
  if (item && item.id && !item.id.startsWith('item_')) removedIds.push(item.id)
  items.value = items.value.filter((i) => i.id !== id)
  if (id && !id.startsWith('item_')) { delete results[id]; delete itemErrors[id] }
}
function removeItem(item: VisualDashboardItem) {
  if (!item.id) return
  pushHistory()
  removeItemSilently(item.id)
  selectedIds.value = selectedIds.value.filter((x) => x !== item.id)
}
function duplicateItem(item: VisualDashboardItem) {
  pushHistory()
  const copy: VisualDashboardItem = {
    ...item,
    id: `item_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`,
    title: `${item.title || '组件'} 副本`,
    posX: (item.posX || 0) + 24,
    posY: (item.posY || 0) + 24,
    zIndex: (item.zIndex || 1) + 1,
  }
  items.value.push(copy)
  selectItem(copy.id!)
  void refreshItem(copy)
}
function toggleLock(item: VisualDashboardItem) {
  item.locked = item.locked ? 0 : 1
  if (item.locked) item.visible = item.visible === 0 ? 1 : item.visible
}
function toggleVisible(item: VisualDashboardItem) {
  item.visible = item.visible === 0 ? 1 : 0
  ElMessage.success(item.visible === 0 ? '组件已隐藏，保存后查看端不展示' : '组件已显示')
}
function bringToFront(item: VisualDashboardItem) {
  const max = Math.max(...boardItems.value.map((i) => i.zIndex || 1), 0)
  item.zIndex = max + 1
}
function sendToBack(item: VisualDashboardItem) {
  const min = Math.min(...boardItems.value.map((i) => i.zIndex || 1), 1)
  item.zIndex = Math.max(1, min - 2) + 1
}

function openChartBuilder(item: VisualDashboardItem) {
  const id = item.id || ''
  if (id.startsWith('item_')) {
    sessionStorage.setItem(`cb_draft_${dashboardId.value}`, JSON.stringify({
      title: item.title, chartType: item.chartType, boardId: item.boardId || activeBoardId.value,
      posX: item.posX, posY: item.posY, width: item.width, height: item.height,
      dataConfig: item.dataConfig, styleConfig: item.styleConfig,
    }))
    void router.push(`/visual/dashboard/chart/${dashboardId.value}/new?boardId=${encodeURIComponent(item.boardId || activeBoardId.value)}`)
  } else {
    void router.push(`/visual/dashboard/chart/${dashboardId.value}/${id}`)
  }
}

/* ==================== 数据查询 ==================== */
async function refreshItem(item: VisualDashboardItem) {
  const id = item.id
  if (!id) return
  const dc = parseJson(item.dataConfig)
  if (isDatasetConfig(dc)) {
    if (!dc.datasetId) {
      delete results[id]
      itemErrors[id] = '组件未配置数据集，请在左侧选择数据集并添加维度/指标'
      return
    }
    loadingItems[id] = true
    delete itemErrors[id]
    try {
      const res = await queryDatasetChart(buildDatasetQuery(dc))
      results[id] = { columns: res.result.columns, rows: res.result.rows, rowCount: res.result.rows.length }
    } catch (e: any) {
      delete results[id]
      itemErrors[id] = e?.message || '查询失败'
    } finally {
      loadingItems[id] = false
    }
    return
  }
  if (isOrderDashboardItem(item) || (item.datasourceId && item.querySql && !id.startsWith('item_'))) {
    loadingItems[id] = true
    delete itemErrors[id]
    try {
      results[id] = await executeItem(id)
    } catch (e: any) {
      delete results[id]
      itemErrors[id] = e?.message || '查询失败'
    } finally {
      loadingItems[id] = false
    }
    return
  }
  delete results[id]
  delete itemErrors[id]
}

/* ==================== 批量操作 ==================== */
function batchAlign(type: string) {
  if (selectedItems.value.length < 2) return
  pushHistory()
  const list = selectedItems.value
  switch (type) {
    case 'left': { const m = Math.min(...list.map((i) => i.posX || 0)); list.forEach((i) => (i.posX = m)); break }
    case 'right': { const m = Math.max(...list.map((i) => (i.posX || 0) + (i.width || 400))); list.forEach((i) => (i.posX = m - (i.width || 400))); break }
    case 'hcenter': { const a = list.reduce((s, i) => s + (i.posX || 0) + (i.width || 400) / 2, 0) / list.length; list.forEach((i) => (i.posX = Math.round(a - (i.width || 400) / 2))); break }
    case 'top': { const m = Math.min(...list.map((i) => i.posY || 0)); list.forEach((i) => (i.posY = m)); break }
    case 'bottom': { const m = Math.max(...list.map((i) => (i.posY || 0) + (i.height || 300))); list.forEach((i) => (i.posY = m - (i.height || 300))); break }
    case 'vcenter': { const a = list.reduce((s, i) => s + (i.posY || 0) + (i.height || 300) / 2, 0) / list.length; list.forEach((i) => (i.posY = Math.round(a - (i.height || 300) / 2))); break }
  }
}
function batchDistribute(dir: string) {
  if (selectedItems.value.length < 3) return
  pushHistory()
  const sorted = [...selectedItems.value].sort((a, b) => (dir === 'horizontal' ? (a.posX || 0) - (b.posX || 0) : (a.posY || 0) - (b.posY || 0)))
  if (dir === 'horizontal') {
    const first = sorted[0], last = sorted[sorted.length - 1]
    const totalSpace = (last.posX || 0) - ((first.posX || 0) + (first.width || 400))
    const totalWidth = sorted.slice(1, -1).reduce((s, i) => s + (i.width || 400), 0)
    const gap = (totalSpace - totalWidth) / (sorted.length - 1)
    let cursor = (first.posX || 0) + (first.width || 400) + gap
    sorted.slice(1, -1).forEach((i) => { i.posX = Math.round(cursor); cursor += (i.width || 400) + gap })
  } else {
    const first = sorted[0], last = sorted[sorted.length - 1]
    const totalSpace = (last.posY || 0) - ((first.posY || 0) + (first.height || 300))
    const totalHeight = sorted.slice(1, -1).reduce((s, i) => s + (i.height || 300), 0)
    const gap = (totalSpace - totalHeight) / (sorted.length - 1)
    let cursor = (first.posY || 0) + (first.height || 300) + gap
    sorted.slice(1, -1).forEach((i) => { i.posY = Math.round(cursor); cursor += (i.height || 300) + gap })
  }
}
function batchDelete() {
  ElMessageBox.confirm(`确认删除选中的 ${selectedItems.value.length} 个组件吗？`, '批量删除', { type: 'warning' }).then(() => {
    pushHistory()
    for (const id of [...selectedIds.value]) removeItemSilently(id)
    selectedIds.value = []
  }).catch(() => {})
}

/* ==================== 保存 / 发布 / 预览 ==================== */
async function saveAll(silent = false) {
  saving.value = true
  try {
    const activeBefore = activeBoardId.value
    const payload = {
      name: dashboard.value.name,
      description: dashboard.value.description,
      refreshInterval: dashboard.value.refreshInterval,
      layout: JSON.stringify({ canvasWidth: canvasWidth.value, canvasHeight: canvasHeight.value, canvasBg: canvasBg.value, globalFilters: globalFilters.value }),
      boards: boards.value.map((b, idx) => ({
        id: b.id,
        dashboardId: dashboardId.value,
        boardName: b.name || b.boardName || '新标签页',
        subtitle: b.subtitle,
        icon: b.icon,
        boardType: b.boardType,
        layout: b.layout,
        filters: b.filters,
        linkGlobal: b.linkGlobal,
        refreshInterval: b.refreshInterval,
        collapse: b.collapse,
        locked: b.locked,
        sortOrder: b.sortOrder ?? idx,
        status: b.status ?? 1,
      })),
      items: items.value.map((item) => ({
        id: item.id,
        dashboardId: dashboardId.value,
        boardId: item.boardId || activeBoardId.value,
        pageId: item.pageId,
        title: item.title,
        chartType: item.chartType,
        datasourceId: item.datasourceId,
        querySql: item.querySql,
        drillSql: item.drillSql,
        config: item.config,
        dataConfig: item.dataConfig,
        styleConfig: item.styleConfig,
        posX: item.posX, posY: item.posY, width: item.width, height: item.height,
        zIndex: item.zIndex, bgColor: item.bgColor, borderRadius: item.borderRadius,
        borderWidth: item.borderWidth, borderColor: item.borderColor,
        locked: item.locked, visible: item.visible,
      })),
      removedBoardIds: [...removedBoardIds],
      removedItemIds: [...removedIds],
    }
    const res = await saveDraft(dashboardId.value, payload)
    boards.value = (res.boards || []).map(normalizeBoard)
    persistedBoardIds.value = new Set(boards.value.map((b) => b.id))
    items.value = res.items || []
    removedBoardIds.length = 0
    removedIds.length = 0
    const mappedActive = res.boardIdMap?.[activeBefore] || activeBefore
    if (boards.value.some((b) => b.id === mappedActive)) activeBoardId.value = mappedActive
    else if (!boards.value.some((b) => b.id === activeBoardId.value)) activeBoardId.value = boards.value[0]?.id || ''
    selectedIds.value = []
    for (const item of items.value) {
      const dc = parseJson(item.dataConfig)
      if (isDatasetConfig(dc) || isOrderDashboardItem(item) || (item.datasourceId && item.querySql)) void refreshItem(item)
    }
    await nextTick()
    markSaved()
    if (!silent) ElMessage.success('草稿已保存')
  } catch (e: any) {
    ElMessage.error(e?.message || '保存失败')
  } finally {
    saving.value = false
  }
}

function openPublish() {
  publishRemark.value = ''
  publishDialog.value = true
}
async function doPublish() {
  saving.value = true
  try {
    await saveAll(true)
    const v = await publishDashboard(dashboardId.value, publishRemark.value)
    ElMessage.success(`已发布，版本号 v${v}`)
    publishDialog.value = false
    const fresh = await getDashboard(dashboardId.value)
    dashboard.value = fresh
  } catch (e: any) {
    ElMessage.error(e?.message || '发布失败')
  } finally {
    saving.value = false
  }
}
function preview() {
  const { href } = router.resolve({ name: 'VisualDashboardView', params: { id: dashboardId.value }, query: { preview: 'draft' } })
  window.open(href, '_blank')
}
function toggleTheme() { theme.value = theme.value === 'dark' ? 'light' : 'dark' }

/* ==================== 加载 ==================== */
async function loadAll() {
  dashboard.value = await getDashboard(dashboardId.value)
  if (dashboard.value.canEdit === false) {
    ElMessage.error('你没有编辑该看板的权限')
    void router.replace({ name: 'VisualDashboardView', params: { id: dashboardId.value } })
    return
  }
  const layout = parseJson(dashboard.value.layout)
  canvasWidth.value = Number(layout.canvasWidth) || 1920
  canvasHeight.value = Number(layout.canvasHeight) || 1080
  canvasBg.value = layout.canvasBg || '#f3f6fc'
  globalFilters.value = Array.isArray(layout.globalFilters) ? layout.globalFilters.map((f: any) => ({ ...f })) : []
  const rawBoards = (await listBoards(dashboardId.value)) || []
  boards.value = rawBoards.map(normalizeBoard)
  persistedBoardIds.value = new Set(boards.value.map((b) => b.id))
  items.value = (await listDashboardItems(dashboardId.value)) || []
  await loadPages()
  if (!boards.value.length) {
    if (items.value.some((it) => it.boardId)) {
      const ids = new Set(items.value.map((i) => i.boardId).filter(Boolean))
      boards.value = [...ids].map((id, i) => normalizeBoard({ id, dashboardId: dashboardId.value, name: `标签页 ${i + 1}`, sortOrder: i }))
    }
    addBoard()
    historyStack = []; redoStack = []
    canUndo.value = false; canRedo.value = false
  } else {
    activeBoardId.value = boards.value[0].id
    if (boards.value[0].canvasWidth) canvasWidth.value = boards.value[0].canvasWidth || canvasWidth.value
    if (boards.value[0].canvasHeight) canvasHeight.value = boards.value[0].canvasHeight || canvasHeight.value
    if (boards.value[0].canvasBg) canvasBg.value = boards.value[0].canvasBg || canvasBg.value
  }
  await nextTick()
  fitCanvas()
  for (const item of items.value) {
    const dc = parseJson(item.dataConfig)
    if (isDatasetConfig(dc) || isOrderDashboardItem(item) || (item.datasourceId && item.querySql)) void refreshItem(item)
  }
  await nextTick()
  markSaved()
}

/* 快捷键 */
function handleKeydown(e: KeyboardEvent) {
  const tag = (document.activeElement?.tagName || '').toUpperCase()
  const inField = tag === 'INPUT' || tag === 'TEXTAREA' || (document.activeElement as HTMLElement | null)?.isContentEditable
  if (e.ctrlKey || e.metaKey) {
    const key = e.key.toLowerCase()
    if (key === 's') { e.preventDefault(); void saveAll() }
    else if (key === 'z') { if (inField) return; e.preventDefault(); if (e.shiftKey) redo(); else undo() }
    else if (key === 'y') { e.preventDefault(); redo() }
    else if (key === 'd') { if (inField) return; e.preventDefault(); if (selectedItems.value.length === 1) duplicateItem(selectedItems.value[0]) }
    else if (key === 'a') { if (inField) return; e.preventDefault(); selectedIds.value = boardItems.value.map((i) => i.id || '') }
  } else if (e.key === 'Delete' || e.key === 'Backspace') {
    if (inField || !selectedIds.value.length) return
    e.preventDefault()
    pushHistory()
    for (const id of [...selectedIds.value]) removeItemSilently(id)
    selectedIds.value = []
  } else if (e.key === 'Escape') {
    selectedIds.value = []
  }
}

watch(selectedIds, (ids) => {
  if (ids.length === 1 && ids[0] !== currentConfigItemId) {
    currentConfigItemId = ids[0]
    const item = items.value.find((i) => i.id === ids[0])
    if (item) {
      loadConfigFromItem(item)
      if (dataConfig.datasetId) selectedDatasetId.value = dataConfig.datasetId
    }
  }
})

onMounted(async () => {
  void loadPublicPool()
  await loadDatasets()
  await loadAll()
  window.addEventListener('keydown', handleKeydown)
})
onBeforeUnmount(() => {
  window.removeEventListener('keydown', handleKeydown)
  if (dataRefreshTimer) clearTimeout(dataRefreshTimer)
})
</script>

<script lang="ts">
import { defineComponent, h } from 'vue'

export const ConfigGroup = defineComponent({
  props: { title: String },
  setup(props, { slots }) {
    return () => h('div', { class: 'e-cfg-group' }, [
      h('div', { class: 'e-cfg-group-title' }, props.title),
      h('div', { class: 'e-cfg-group-body' }, slots.default?.()),
    ])
  },
})

export const ConfigRow = defineComponent({
  props: { label: String },
  setup(props, { slots }) {
    return () => h('div', { class: 'e-cfg-row' }, [
      h('span', { class: 'e-cfg-label' }, props.label),
      h('div', { class: 'e-cfg-control' }, slots.default?.()),
    ])
  },
})
</script>

<style scoped>

.bi-editor {
  margin: calc(-1 * clamp(12px, 2.5vw, 28px));
  height: calc(100dvh - 57px);
  min-height: 560px;
  display: flex; flex-direction: column; overflow: hidden;
  background: var(--bi-bg); color: var(--bi-ink); position: relative;
}
.bi-editor.is-fullscreen { position: fixed; inset: 0; z-index: 3000; margin: 0; height: 100dvh; }

/* ==================== 顶部栏 ==================== */
.e-head {
  height: 54px; flex-shrink: 0; display: flex; align-items: center; gap: 14px;
  padding: 0 12px 0 8px; background: var(--bi-header-bg); border-bottom: 1px solid var(--bi-border);
}
.e-head-left { display: flex; align-items: center; gap: 9px; min-width: 0; flex-shrink: 0; }
.e-logo {
  width: 30px; height: 30px; border-radius: 8px; display: flex; align-items: center; justify-content: center;
  background: linear-gradient(135deg, var(--bi-primary), #4b85d8); color: #fff; flex: none;
  box-shadow: 0 4px 10px -4px rgba(33, 93, 186, .45);
}
.e-title-wrap { display: flex; flex-direction: column; min-width: 0; }
.e-title-row { display: flex; align-items: center; gap: 6px; min-width: 0; }
.e-title { font-size: 14.5px; font-weight: 650; cursor: text; max-width: 200px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.e-sub { font-size: 11px; color: var(--bi-ink-3); white-space: nowrap; }
.bi-icon-btn.xs { width: 24px; height: 24px; border-radius: 6px; font-size: 12px; }
.bi-icon-btn.danger:hover { background: var(--bi-danger-soft); color: var(--bi-danger); }
.dot { width: 6px; height: 6px; border-radius: 50%; background: currentColor; display: inline-block; }
.unsaved-dot { background: var(--bi-primary-soft); }
.unsaved-dot .dot { animation: pulse-dot 1.4s ease infinite; }
@keyframes pulse-dot { 0%, 100% { opacity: 1; } 50% { opacity: .35; } }

.e-tabs { flex: 1; min-width: 0; display: flex; justify-content: center; }
.e-tabs-scroll { display: flex; align-items: center; gap: 4px; overflow-x: auto; max-width: 100%; padding: 4px; background: var(--bi-surface-3); border-radius: 10px; scrollbar-width: none; }
.e-tabs-scroll::-webkit-scrollbar { display: none; }
.e-tab {
  display: flex; align-items: center; gap: 5px; height: 30px; padding: 0 10px; border-radius: 7px;
  font-size: 12.5px; color: var(--bi-ink-2); cursor: pointer; white-space: nowrap; transition: all .15s ease; position: relative;
}
.e-tab:hover { background: color-mix(in srgb, var(--bi-surface) 60%, transparent); }
.e-tab.active { background: var(--bi-surface); color: var(--bi-primary); font-weight: 650; box-shadow: 0 1px 2px rgba(29, 51, 86, .14); }
.e-tab.hidden .e-tab-name { text-decoration: line-through; opacity: .6; }
.e-tab-icon { font-size: 13px; }
.e-tab-hidden-ico { font-size: 12px; opacity: .7; }
.e-tab-more { display: inline-flex; align-items: center; justify-content: center; width: 18px; height: 18px; border-radius: 4px; font-size: 11px; color: var(--bi-ink-3); }
.e-tab-more:hover { background: var(--bi-surface-3); color: var(--bi-ink); }
.e-tab-add { border: none; background: transparent; width: 28px; height: 28px; border-radius: 7px; color: var(--bi-ink-3); cursor: pointer; display: inline-flex; align-items: center; justify-content: center; }
.e-tab-add:hover { background: var(--bi-surface); color: var(--bi-primary); }

.e-head-right { display: flex; align-items: center; gap: 4px; flex-shrink: 0; }
.e-zoom { display: flex; align-items: center; gap: 2px; }
.e-zoom-val { min-width: 38px; text-align: center; font-size: 11.5px; color: var(--bi-ink-2); font-variant-numeric: tabular-nums; }
.e-divider { width: 1px; height: 20px; background: var(--bi-border); margin: 0 4px; }
.e-btn {
  display: inline-flex; align-items: center; gap: 5px; height: 30px; padding: 0 11px; border-radius: 8px;
  border: 1px solid var(--bi-border-strong); background: var(--bi-surface); color: var(--bi-ink-2);
  font-size: 12.5px; font-weight: 550; cursor: pointer; white-space: nowrap; font-family: inherit; transition: all .15s ease;
}
.e-btn:hover { border-color: var(--bi-primary); color: var(--bi-primary); background: var(--bi-primary-soft); }
.e-btn.primary { background: var(--bi-primary); border-color: var(--bi-primary); color: #fff; }
.e-btn.primary:hover { background: var(--bi-primary-hover); border-color: var(--bi-primary-hover); color: #fff; }

/* 页面条 */
.e-pagebar {
  display: flex; align-items: center; gap: 6px; padding: 5px 14px; flex-shrink: 0;
  background: var(--bi-surface); border-bottom: 1px solid var(--bi-border);
}
.e-pagebar-label { font-size: 11.5px; color: var(--bi-ink-3); margin-right: 2px; }
.e-page-pill {
  display: inline-flex; align-items: center; gap: 4px; height: 24px; padding: 0 10px; border-radius: 6px;
  font-size: 12px; color: var(--bi-ink-2); cursor: pointer; background: var(--bi-surface-2); border: 1px solid transparent;
}
.e-page-pill.active { background: var(--bi-primary-soft); color: var(--bi-primary); font-weight: 600; }
.e-page-close { font-size: 11px; opacity: .5; }
.e-page-close:hover { opacity: 1; color: var(--bi-danger); }
.e-page-add { border: none; background: transparent; color: var(--bi-ink-3); font-size: 12px; cursor: pointer; display: inline-flex; align-items: center; gap: 3px; padding: 3px 6px; border-radius: 6px; }
.e-page-add:hover { color: var(--bi-primary); background: var(--bi-primary-soft); }

/* ==================== 三栏主体 ==================== */
.e-body { flex: 1; display: flex; min-height: 0; overflow: hidden; }
.e-left { width: 268px; flex-shrink: 0; display: flex; flex-direction: column; background: var(--bi-aside-bg); border-right: 1px solid var(--bi-border); min-height: 0; }
.e-right { width: 304px; flex-shrink: 0; display: flex; flex-direction: column; background: var(--bi-aside-bg); border-left: 1px solid var(--bi-border); min-height: 0; }

.e-side-tabs { display: flex; padding: 8px 8px 0; gap: 2px; border-bottom: 1px solid var(--bi-border); background: var(--bi-surface); }
.e-side-tab {
  flex: 1; display: flex; align-items: center; justify-content: center; gap: 5px; height: 34px;
  border: none; background: transparent; border-radius: 8px 8px 0 0; cursor: pointer; font-family: inherit;
  font-size: 12.5px; color: var(--bi-ink-2); border-bottom: 2px solid transparent; transition: all .15s ease;
}
.e-side-tab:hover { color: var(--bi-primary); }
.e-side-tab.active { color: var(--bi-primary); font-weight: 650; border-bottom-color: var(--bi-primary); background: var(--bi-primary-soft); }

.e-side-title {
  display: flex; align-items: center; gap: 6px; height: 42px; padding: 0 14px; flex-shrink: 0;
  font-size: 12.5px; font-weight: 650; color: var(--bi-ink); border-bottom: 1px solid var(--bi-border); background: var(--bi-surface);
}
.e-panel { flex: 1; overflow-y: auto; padding: 12px; min-height: 0; }
.e-right .e-panel { padding: 14px; }

.e-search { margin-bottom: 10px; }
.e-group-label { font-size: 11px; font-weight: 600; color: var(--bi-ink-3); margin: 10px 0 6px; letter-spacing: .3px; }
.e-comp-group:first-child .e-group-label { margin-top: 2px; }
.e-comp-grid { display: grid; grid-template-columns: repeat(3, 1fr); gap: 7px; }
.e-comp-card {
  display: flex; flex-direction: column; align-items: center; gap: 5px; padding: 9px 3px 8px;
  border-radius: 9px; border: 1px solid var(--bi-border); background: var(--bi-surface); cursor: grab;
  transition: all .15s ease;
}
.e-comp-card:hover { border-color: var(--bi-primary); box-shadow: 0 4px 12px -6px rgba(33, 93, 186, .35); transform: translateY(-1px); }
.e-comp-ico {
  width: 30px; height: 30px; border-radius: 8px; display: flex; align-items: center; justify-content: center;
  background: var(--bi-primary-soft); color: var(--bi-primary);
}
.e-comp-name { font-size: 11px; color: var(--bi-ink-2); white-space: nowrap; }

/* 数据面板 */
.e-sel-caption {
  display: flex; align-items: center; gap: 6px; padding: 8px 10px; margin-bottom: 12px;
  border-radius: 9px; background: var(--bi-primary-soft); color: var(--bi-primary); font-size: 12px; font-weight: 600;
}
.e-sel-dot { width: 6px; height: 6px; border-radius: 50%; background: var(--bi-primary); flex: none; }
.e-sel-name { flex: 1; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.e-panel-hint { display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 8px; padding: 22px 12px; color: var(--bi-ink-3); font-size: 12px; text-align: center; border: 1px dashed var(--bi-border-strong); border-radius: 10px; margin-bottom: 12px; }
.e-model-tip { padding: 12px; border-radius: 10px; background: var(--bi-purple-soft); border: 1px solid rgba(106, 69, 194, .2); margin-bottom: 12px; }
.e-model-tip-title { display: flex; align-items: center; gap: 5px; font-size: 12.5px; font-weight: 650; color: var(--bi-purple); margin-bottom: 5px; }
.e-model-tip p { margin: 0 0 8px; font-size: 12px; color: var(--bi-ink-2); line-height: 1.55; }

.e-empty-line { font-size: 11.5px; color: var(--bi-ink-3); padding: 4px 2px; display: flex; align-items: center; gap: 5px; }
.e-chip-row { display: flex; align-items: center; gap: 5px; margin-bottom: 6px; }
.e-chip-tag { width: 20px; height: 20px; border-radius: 5px; display: inline-flex; align-items: center; justify-content: center; font-size: 10px; font-weight: 700; flex: none; }
.e-chip-tag.dim { background: var(--bi-primary-soft); color: var(--bi-primary); }
.e-chip-tag.metric { background: var(--bi-teal-soft); color: var(--bi-teal); }
.e-chip-text { flex: 1; min-width: 0; font-size: 12px; color: var(--bi-ink-2); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.e-chip-input { flex: 1; min-width: 0; }
.e-src { display: inline-flex; align-items: center; height: 17px; padding: 0 5px; border-radius: 4px; font-size: 9.5px; font-weight: 700; flex: none; letter-spacing: .2px; }
.e-src.public { background: var(--bi-purple-soft); color: var(--bi-purple); }
.e-src.private { background: var(--bi-primary-soft); color: var(--bi-primary); }
.e-filter-row { display: flex; align-items: center; gap: 4px; margin-bottom: 6px; flex-wrap: wrap; }
.e-filter-row .el-select:first-child { flex: 1 1 100%; }
.e-sort-actions { display: flex; align-items: center; justify-content: space-between; gap: 6px; margin-top: 4px; flex-wrap: wrap; }
.e-limit-inline { display: inline-flex; align-items: center; gap: 4px; font-size: 11.5px; color: var(--bi-ink-3); }

/* 资源池 */
.e-pool { margin-top: 8px; padding-top: 12px; border-top: 1px dashed var(--bi-border-strong); }
.e-pool-head { display: flex; align-items: center; justify-content: space-between; gap: 8px; margin-bottom: 8px; }
.e-pool-title { display: inline-flex; align-items: center; gap: 5px; font-size: 12.5px; font-weight: 650; color: var(--bi-ink); }
.e-pool-group { margin-top: 10px; }
.e-pool-group-title { display: flex; align-items: center; gap: 5px; font-size: 11.5px; color: var(--bi-ink-2); font-weight: 550; margin-bottom: 6px; }
.e-count { margin-left: auto; font-size: 10.5px; color: var(--bi-ink-3); background: var(--bi-surface-3); border-radius: 5px; padding: 0 5px; }
.e-src-dot { display: inline-flex; align-items: center; height: 17px; padding: 0 5px; border-radius: 4px; font-size: 9.5px; font-weight: 700; }
.e-src-dot.public { background: var(--bi-purple-soft); color: var(--bi-purple); }
.e-src-dot.private { background: var(--bi-primary-soft); color: var(--bi-primary); }
.e-field {
  display: flex; align-items: center; gap: 6px; padding: 6px 7px; margin-bottom: 4px; border-radius: 8px;
  border: 1px solid var(--bi-border); background: var(--bi-surface); font-size: 12px; cursor: pointer; transition: all .14s ease;
}
.e-field:hover { border-color: var(--bi-primary); background: var(--bi-primary-soft); }
.e-field.disabled { opacity: .52; cursor: not-allowed; background: var(--bi-surface-2); }
.e-field.disabled:hover { border-color: var(--bi-border); background: var(--bi-surface-2); }
.e-f-ico { width: 19px; height: 19px; border-radius: 5px; display: inline-flex; align-items: center; justify-content: center; font-size: 9.5px; font-weight: 700; flex: none; }
.e-field.dim .e-f-ico { background: var(--bi-primary-soft); color: var(--bi-primary); }
.e-field.metric .e-f-ico { background: var(--bi-teal-soft); color: var(--bi-teal); }
.e-f-name { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; color: var(--bi-ink-2); }
.e-f-code { font-size: 10px; color: var(--bi-ink-3); font-family: var(--bi-mono); max-width: 72px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.e-f-lock { font-size: 12px; color: var(--bi-ink-3); }

/* 图层 */
.e-layer { display: flex; align-items: center; gap: 6px; padding: 7px 8px; border-radius: 8px; cursor: pointer; font-size: 12.5px; }
.e-layer:hover { background: var(--bi-surface-3); }
.e-layer.active { background: var(--bi-primary-soft); color: var(--bi-primary); font-weight: 600; }
.e-layer.locked { opacity: .72; }
.e-layer.hidden .e-layer-name { text-decoration: line-through; opacity: .55; }
.e-layer-ico { font-size: 14px; flex: none; }
.e-layer-name { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.e-layer-ops { display: flex; gap: 1px; opacity: .55; }
.e-layer:hover .e-layer-ops, .e-layer.active .e-layer-ops { opacity: 1; }

/* ==================== 画布 ==================== */
.e-center { flex: 1; min-width: 0; display: flex; flex-direction: column; overflow: hidden; }
.e-toolbar {
  display: flex; align-items: center; justify-content: space-between; gap: 12px; height: 42px; padding: 0 12px;
  background: var(--bi-surface); border-bottom: 1px solid var(--bi-border); flex-shrink: 0;
}
.e-toolbar-left, .e-toolbar-right { display: flex; align-items: center; gap: 10px; }
.e-seg.sm > button { height: 26px; padding: 0 9px; font-size: 12px; }
.e-canvas-info { font-size: 11.5px; color: var(--bi-ink-3); white-space: nowrap; }
.e-canvas-wrap {
  flex: 1; overflow: auto; padding: 26px 32px 40px; min-height: 0;
  background:
    radial-gradient(circle at 1px 1px, var(--bi-border) 1px, transparent 0) 0 0 / 22px 22px,
    var(--bi-canvas);
}
.e-canvas-stage { margin: 0 auto; position: relative; }
.e-canvas { position: relative; border-radius: 12px; box-shadow: 0 0 0 1px var(--bi-border), 0 14px 40px -22px rgba(20, 39, 78, .35); }
.e-grid-bg { position: absolute; inset: 0; pointer-events: none; border-radius: 12px; }

.e-item {
  position: absolute; border: 1px solid var(--bi-border); border-radius: 12px; background: var(--bi-surface);
  box-shadow: var(--bi-shadow-1); cursor: move; transition: box-shadow .15s ease, border-color .15s ease;
  overflow: visible;
}
.e-item:hover { box-shadow: var(--bi-shadow-2); }
.e-item.selected { border-color: var(--bi-primary); box-shadow: 0 0 0 2px var(--bi-primary-ring), var(--bi-shadow-2); }
.e-item.locked { cursor: default; }
.e-item-clip { position: absolute; inset: 0; border-radius: inherit; overflow: hidden; background: inherit; display: flex; flex-direction: column; }

.e-item-empty { height: 100%; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 6px; color: var(--bi-ink-3); font-size: 12px; padding: 12px; text-align: center; }
.e-item-empty-title { font-size: 13px; font-weight: 600; color: var(--bi-ink-2); }
.e-item-empty-hint { font-size: 11px; max-width: 90%; line-height: 1.5; }

.e-item-ops {
  position: absolute; top: -14px; right: 10px; z-index: 20; display: flex; align-items: center; gap: 2px;
  padding: 3px; border-radius: 9px; background: var(--bi-surface); border: 1px solid var(--bi-border);
  box-shadow: var(--bi-shadow-pop);
}
.e-item-meta {
  position: absolute; left: 10px; bottom: -12px; z-index: 20; height: 20px; padding: 0 8px; border-radius: 6px;
  background: var(--bi-primary); color: #fff; font-size: 10.5px; font-weight: 600; display: inline-flex; align-items: center;
  box-shadow: 0 4px 10px -4px rgba(33, 93, 186, .5); white-space: nowrap;
}

.e-handle { position: absolute; width: 8px; height: 8px; background: var(--bi-surface); border: 1.5px solid var(--bi-primary); border-radius: 2px; z-index: 21; }
.e-handle.n { top: -5px; left: 50%; transform: translateX(-50%); cursor: ns-resize; }
.e-handle.s { bottom: -5px; left: 50%; transform: translateX(-50%); cursor: ns-resize; }
.e-handle.e { right: -5px; top: 50%; transform: translateY(-50%); cursor: ew-resize; }
.e-handle.w { left: -5px; top: 50%; transform: translateY(-50%); cursor: ew-resize; }
.e-handle.ne { top: -5px; right: -5px; cursor: nesw-resize; }
.e-handle.nw { top: -5px; left: -5px; cursor: nwse-resize; }
.e-handle.se { bottom: -5px; right: -5px; cursor: nwse-resize; }
.e-handle.sw { bottom: -5px; left: -5px; cursor: nesw-resize; }

.e-selection-box { position: absolute; background: rgba(33, 93, 186, .08); border: 1.5px dashed var(--bi-primary); pointer-events: none; z-index: 60; }
.e-guide { position: absolute; background: #e05252; pointer-events: none; z-index: 61; opacity: .85; }
.e-guide.v { width: 1px; height: 100%; top: 0; }
.e-guide.h { height: 1px; width: 100%; left: 0; }

/* ==================== 右侧配置 ==================== */
.e-panel :deep(.e-cfg-group) { margin-bottom: 16px; }
.e-panel :deep(.e-cfg-group-title) { font-size: 12px; font-weight: 650; color: var(--bi-ink); margin-bottom: 8px; display: flex; align-items: center; gap: 6px; }
.e-panel :deep(.e-cfg-group-title)::before { content: ''; width: 3px; height: 11px; border-radius: 2px; background: var(--bi-primary); opacity: .75; }
.e-panel :deep(.e-cfg-group-body) { display: flex; flex-direction: column; gap: 8px; }
.e-panel :deep(.e-cfg-row) { display: flex; align-items: center; gap: 8px; min-height: 28px; }
.e-panel :deep(.e-cfg-label) { font-size: 12px; color: var(--bi-ink-2); width: 70px; flex-shrink: 0; }
.e-panel :deep(.e-cfg-control) { flex: 1; min-width: 0; display: flex; align-items: center; gap: 6px; }
.e-panel :deep(.e-cfg-control .el-input-number) { width: 100%; }
.e-panel :deep(.e-cfg-control .el-select) { min-width: 0; }
.e-unit { font-size: 11.5px; color: var(--bi-ink-3); }

.e-type-grid { display: grid; grid-template-columns: repeat(4, 1fr); gap: 6px; }
.e-type-item {
  display: flex; flex-direction: column; align-items: center; gap: 3px; padding: 7px 2px; border-radius: 8px;
  border: 1px solid var(--bi-border); background: var(--bi-surface); cursor: pointer; font-size: 10.5px;
  color: var(--bi-ink-2); font-family: inherit; transition: all .14s ease;
}
.e-type-item:hover { border-color: var(--bi-primary); color: var(--bi-primary); }
.e-type-item.active { background: var(--bi-primary-soft); border-color: var(--bi-primary); color: var(--bi-primary); font-weight: 650; }

.e-palette-grid { display: grid; grid-template-columns: repeat(2, 1fr); gap: 7px; }
.e-palette {
  display: flex; flex-direction: column; gap: 5px; padding: 8px 8px 7px; border-radius: 9px;
  border: 1px solid var(--bi-border); background: var(--bi-surface); cursor: pointer; font-family: inherit; text-align: left;
  transition: all .14s ease;
}
.e-palette:hover { border-color: var(--bi-primary); }
.e-palette.active { border-color: var(--bi-primary); box-shadow: 0 0 0 2px var(--bi-primary-ring); background: var(--bi-primary-soft); }
.e-palette-dots { display: flex; gap: 3px; }
.e-palette-dots i { width: 12px; height: 12px; border-radius: 50%; display: block; }
.e-palette-name { font-size: 11.5px; color: var(--bi-ink-2); font-weight: 550; }
.e-palette.active .e-palette-name { color: var(--bi-primary); }

.e-hint { font-size: 11px; color: var(--bi-ink-3); line-height: 1.55; }
.e-cf-card, .e-gf-card {
  display: flex; flex-direction: column; gap: 6px; padding: 9px; border-radius: 9px;
  background: var(--bi-surface); border: 1px solid var(--bi-border);
}
.e-cf-head, .e-gf-head { display: flex; align-items: center; gap: 6px; }
.e-cf-head .el-switch { margin-left: auto; }
.e-cf-row, .e-gf-row { display: flex; align-items: center; gap: 6px; }
.e-cf-label { font-size: 11.5px; color: var(--bi-ink-3); white-space: nowrap; }
.e-gf-no { width: 18px; height: 18px; border-radius: 5px; background: var(--bi-surface-3); color: var(--bi-ink-3); font-size: 10.5px; font-weight: 700; display: inline-flex; align-items: center; justify-content: center; flex: none; }
.e-align-grid { display: grid; grid-template-columns: repeat(3, 1fr); gap: 6px; }

/* 发布弹窗 */
.e-publish-summary { display: grid; grid-template-columns: 1fr 1fr; gap: 8px; margin-bottom: 14px; }
.e-publish-item { display: flex; align-items: center; justify-content: space-between; padding: 8px 10px; border-radius: 8px; background: var(--bi-surface-2); font-size: 12px; color: var(--bi-ink-3); }
.e-publish-item b { color: var(--bi-ink); font-weight: 650; }
.e-publish-item b.primary { color: var(--bi-primary); }
.e-publish-field label { display: block; font-size: 12px; color: var(--bi-ink-2); margin-bottom: 5px; }
.e-publish-tip { margin: 12px 0 0; font-size: 11.5px; color: var(--bi-ink-3); line-height: 1.6; }

@media (max-width: 1400px) {
  .e-left { width: 240px; }
  .e-right { width: 276px; }
}
@media (max-width: 1100px) {
  .e-left { display: none; }
  .e-right { width: 250px; }
  .e-sub { display: none; }
}
</style>