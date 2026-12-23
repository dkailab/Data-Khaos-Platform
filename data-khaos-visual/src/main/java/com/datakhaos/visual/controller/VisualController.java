package com.datakhaos.visual.controller;

import com.datakhaos.common.model.PageResult;
import com.datakhaos.common.model.R;
import com.datakhaos.common.security.MetadataHolder;
import com.datakhaos.datasource.api.model.QueryResult;
import com.datakhaos.visual.dto.AdhocExecuteResponse;
import com.datakhaos.visual.dto.AdhocQueryRequest;
import com.datakhaos.visual.dto.AdhocSaveRequest;
import com.datakhaos.visual.dto.DraftSaveRequest;
import com.datakhaos.visual.dto.DraftSaveResult;
import com.datakhaos.visual.dto.DrillRequest;
import com.datakhaos.visual.dto.PublishRequest;
import com.datakhaos.visual.dto.ShareCreateRequest;
import com.datakhaos.visual.dto.ShareDto;
import com.datakhaos.visual.dto.ShareMetaDto;
import com.datakhaos.visual.dto.SaveAsItemRequest;
import com.datakhaos.visual.entity.VisualAdhocHistory;
import com.datakhaos.visual.entity.VisualAdhocQuery;
import com.datakhaos.visual.entity.VisualBoard;
import com.datakhaos.visual.entity.VisualDashboard;
import com.datakhaos.visual.entity.VisualDashboardItem;
import com.datakhaos.visual.entity.VisualDashboardVersion;
import com.datakhaos.visual.entity.VisualDashboardCollaborator;
import com.datakhaos.visual.entity.VisualDashboardPage;
import com.datakhaos.visual.service.VisualService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/**
 * 可视化引擎接口（仪表板 + 分析板）
 */
@Tag(name = "可视化引擎")
@RestController
@RequestMapping("/api/visual")
@RequiredArgsConstructor
public class VisualController {

    private final VisualService visualService;

    // ==================== 仪表板 ====================

    @Operation(summary = "分页查询仪表板")
    @GetMapping("/dashboard/page")
    public R<PageResult<VisualDashboard>> dashboardPage(@RequestParam(defaultValue = "1") long current,
                                                        @RequestParam(defaultValue = "10") long size,
                                                        @RequestParam(required = false) String keyword,
                                                        @RequestParam(required = false) String projectId,
                                                        @RequestParam(required = false) String scope) {
        return R.ok(visualService.dashboardPage(current, size, keyword, projectId, scope));
    }

    @Operation(summary = "仪表板详情")
    @GetMapping("/dashboard/{id}")
    public R<VisualDashboard> dashboard(@PathVariable String id) {
        return R.ok(visualService.dashboardDetail(id));
    }

    @Operation(summary = "看板查看态（默认最新发布快照；draft=true 草稿预览；versionId=历史快照）")
    @GetMapping("/dashboard/{id}/view")
    public R<com.datakhaos.visual.dto.DashboardViewDto> dashboardView(@PathVariable String id,
                                                                      @RequestParam(required = false, defaultValue = "false") boolean draft,
                                                                      @RequestParam(required = false) String versionId) {
        return R.ok(visualService.view(id, draft, versionId));
    }

    @Operation(summary = "新增仪表板")
    @PostMapping("/dashboard")
    public R<String> createDashboard(@RequestBody VisualDashboard dashboard) {
        return R.ok(visualService.createDashboard(dashboard));
    }

    @Operation(summary = "修改仪表板")
    @PutMapping("/dashboard")
    public R<Void> updateDashboard(@RequestBody VisualDashboard dashboard) {
        visualService.updateDashboard(dashboard);
        return R.ok();
    }

    @Operation(summary = "收藏看板")
    @PostMapping("/dashboard/{id}/favorite")
    public R<Boolean> favorite(@PathVariable String id) {
        visualService.favorite(id);
        return R.ok(true);
    }

    @Operation(summary = "取消收藏")
    @DeleteMapping("/dashboard/{id}/favorite")
    public R<Boolean> unfavorite(@PathVariable String id) {
        visualService.unfavorite(id);
        return R.ok(true);
    }

    @Operation(summary = "看板页面列表")
    @GetMapping("/dashboard/{id}/pages")
    public R<List<VisualDashboardPage>> pages(@PathVariable String id) {
        return R.ok(visualService.pages(id));
    }

    @Operation(summary = "新建/更新页面")
    @PostMapping("/dashboard/{id}/pages")
    public R<VisualDashboardPage> createPage(@PathVariable String id, @RequestBody(required = false) VisualDashboardPage body) {
        VisualDashboardPage page = body == null ? new VisualDashboardPage() : body;
        page.setDashboardId(id);
        return R.ok(visualService.savePage(page));
    }

    @Operation(summary = "更新页面（改名/排序/画布）")
    @PutMapping("/dashboard/{id}/pages/{pageId}")
    public R<VisualDashboardPage> updatePage(@PathVariable String id, @PathVariable String pageId,
                                             @RequestBody VisualDashboardPage body) {
        body.setId(pageId);
        body.setDashboardId(id);
        return R.ok(visualService.savePage(body));
    }

    @Operation(summary = "删除页面（组件保留，置为无页面）")
    @DeleteMapping("/dashboard/{id}/pages/{pageId}")
    public R<Boolean> deletePage(@PathVariable String id, @PathVariable String pageId) {
        visualService.deletePage(id, pageId);
        return R.ok(true);
    }

    @Operation(summary = "看板协作成员")
    @GetMapping("/dashboard/{id}/collaborators")
    public R<List<VisualDashboardCollaborator>> collaborators(@PathVariable String id) {
        return R.ok(visualService.collaborators(id));
    }

    @Operation(summary = "添加协作成员（username + EDITOR/VIEWER）")
    @PostMapping("/dashboard/{id}/collaborators")
    public R<VisualDashboardCollaborator> addCollaborator(@PathVariable String id,
                                                          @RequestBody CollaboratorRequest body) {
        return R.ok(visualService.addCollaborator(id, body.username(), body.role()));
    }

    @Operation(summary = "移除协作成员")
    @DeleteMapping("/dashboard/{id}/collaborators/{userId}")
    public R<Boolean> removeCollaborator(@PathVariable String id, @PathVariable String userId) {
        visualService.removeCollaborator(id, userId);
        return R.ok(true);
    }

    @Operation(summary = "我收藏的看板ID")
    @GetMapping("/dashboard/favorite/mine")
    public R<List<String>> myFavorites() {
        return R.ok(visualService.myFavorites(MetadataHolder.getUserId()));
    }

    @Operation(summary = "删除仪表板（移入回收站，可恢复）")
    @DeleteMapping("/dashboard/{id}")
    public R<Void> deleteDashboard(@PathVariable String id) {
        visualService.deleteDashboard(id);
        return R.ok();
    }

    @Operation(summary = "回收站看板分页")
    @GetMapping("/dashboard/recycle/page")
    public R<PageResult<VisualDashboard>> recycleBin(@RequestParam(defaultValue = "1") long current,
                                                     @RequestParam(defaultValue = "12") long size,
                                                     @RequestParam(required = false) String keyword) {
        return R.ok(visualService.recycleBin(current, size, keyword));
    }

    @Operation(summary = "从回收站恢复看板")
    @PostMapping("/dashboard/{id}/restore")
    public R<Void> restoreDashboard(@PathVariable String id) {
        visualService.restoreDashboard(id);
        return R.ok();
    }

    @Operation(summary = "彻底删除回收站中的看板")
    @DeleteMapping("/dashboard/{id}/purge")
    public R<Void> purgeDashboard(@PathVariable String id) {
        visualService.purgeDashboard(id);
        return R.ok();
    }

    @Operation(summary = "复制看板（另存为副本，返回新看板ID）")
    @PostMapping("/dashboard/{id}/duplicate")
    public R<String> duplicateDashboard(@PathVariable String id) {
        return R.ok(visualService.duplicateDashboard(id));
    }

    @Operation(summary = "批量保存草稿（单事务保存看板/分析板/组件并处理删除）")
    @PostMapping("/dashboard/{id}/draft")
    public R<DraftSaveResult> saveDraft(@PathVariable String id, @RequestBody DraftSaveRequest request) {
        return R.ok(visualService.saveDraft(id, request));
    }

    // ==================== 受控分享（只读发布快照） ====================

    @Operation(summary = "创建看板分享链接（支持有效期与提取码）")
    @PostMapping("/share")
    public R<ShareDto> createShare(@RequestBody ShareCreateRequest request) {
        return R.ok(visualService.createShare(request));
    }

    @Operation(summary = "看板分享链接列表（仅所有者/管理员）")
    @GetMapping("/dashboard/{id}/shares")
    public R<List<ShareDto>> listShares(@PathVariable String id) {
        return R.ok(visualService.listShares(id));
    }

    @Operation(summary = "取消分享链接")
    @DeleteMapping("/share/{shareId}")
    public R<Void> revokeShare(@PathVariable String shareId) {
        visualService.revokeShare(shareId);
        return R.ok();
    }

    @Operation(summary = "分享链接元信息（有效性/是否需要提取码）")
    @GetMapping("/share/{token}/meta")
    public R<ShareMetaDto> shareMeta(@PathVariable String token) {
        return R.ok(visualService.shareMeta(token));
    }

    @Operation(summary = "分享链接只读查看最新发布快照")
    @GetMapping("/share/{token}/view")
    public R<com.datakhaos.visual.dto.DashboardViewDto> shareView(@PathVariable String token,
                                                                  @RequestParam(required = false) String password) {
        return R.ok(visualService.shareView(token, password));
    }

    @Operation(summary = "分享链接下执行组件查询")
    @PostMapping("/share/{token}/item/{itemId}/execute")
    public R<QueryResult> executeShareItem(@PathVariable String token, @PathVariable String itemId,
                                           @RequestParam(required = false) String password,
                                           @RequestParam(required = false) String filters,
                                           @RequestParam(required = false) String bizDate) {
        return R.ok(visualService.executeShareItem(token, password, itemId, filters, bizDate));
    }

    @Operation(summary = "分享链接下组件下钻查询")
    @PostMapping("/share/{token}/item/{itemId}/drill")
    public R<QueryResult> drillShareItem(@PathVariable String token, @PathVariable String itemId,
                                         @RequestParam(required = false) String password,
                                         @RequestBody DrillRequest request) {
        return R.ok(visualService.drillShareItem(token, password, itemId, request));
    }

    @Operation(summary = "分享链接下导出订单看板下钻结果")
    @PostMapping("/share/{token}/item/{itemId}/drill/export")
    public ResponseEntity<String> exportShareOrderDrill(@PathVariable String token, @PathVariable String itemId,
                                                        @RequestParam(required = false) String password,
                                                        @RequestBody DrillRequest request) {
        return ResponseEntity.ok()
                .header(HttpHeaders.CACHE_CONTROL, "no-store")
                .header(HttpHeaders.CONTENT_DISPOSITION, "attachment; filename=order-region-gmv.csv")
                .contentType(MediaType.parseMediaType("text/csv;charset=UTF-8"))
                .body(visualService.exportShareOrderDrill(token, password, itemId, request));
    }

    // ==================== 版本控制 ====================

    @Operation(summary = "上线仪表板（生成版本快照）")
    @PostMapping("/dashboard/{id}/publish")
    public R<Integer> publish(@PathVariable String id, @RequestBody(required = false) PublishRequest request) {
        return R.ok(visualService.publish(id, request == null ? null : request.getRemark()));
    }

    @Operation(summary = "下线仪表板")
    @PostMapping("/dashboard/{id}/unpublish")
    public R<Void> unpublish(@PathVariable String id) {
        visualService.unpublish(id);
        return R.ok();
    }

    @Operation(summary = "版本列表")
    @GetMapping("/dashboard/{id}/versions")
    public R<List<VisualDashboardVersion>> versions(@PathVariable String id) {
        return R.ok(visualService.versionList(id));
    }

    @Operation(summary = "版本快照详情")
    @GetMapping("/version/{versionId}")
    public R<VisualDashboardVersion> version(@PathVariable String versionId) {
        return R.ok(visualService.versionDetail(versionId));
    }

    @Operation(summary = "回滚到指定版本")
    @PostMapping("/dashboard/{id}/rollback/{versionId}")
    public R<Void> rollback(@PathVariable String id, @PathVariable String versionId) {
        visualService.rollback(id, versionId);
        return R.ok();
    }

    // ==================== 组件 ====================

    @Operation(summary = "仪表板组件列表")
    @GetMapping("/dashboard/{dashboardId}/items")
    public R<List<VisualDashboardItem>> items(@PathVariable String dashboardId) {
        return R.ok(visualService.items(dashboardId));
    }

    @Operation(summary = "新增/修改组件（有 id 则更新）")
    @PostMapping("/item")
    public R<Void> saveItem(@RequestBody VisualDashboardItem item) {
        visualService.saveItem(item);
        return R.ok();
    }

    @Operation(summary = "删除组件")
    @DeleteMapping("/item/{id}")
    public R<Void> deleteItem(@PathVariable String id) {
        visualService.deleteItem(id);
        return R.ok();
    }

    @Operation(summary = "执行组件查询（可传分析板独立筛选）")
    @PostMapping("/item/{id}/execute")
    public R<QueryResult> executeItem(@PathVariable String id,
                                      @RequestParam(required = false) String filters,
                                      @RequestParam(required = false) String bizDate) {
        return R.ok(visualService.executeItem(id, filters, bizDate));
    }

    @Operation(summary = "组件下钻查询（点击图表数据点，按维度列=值下钻）")
    @PostMapping("/item/{id}/drill")
    public R<QueryResult> drillItem(@PathVariable String id, @RequestBody DrillRequest request) {
        return R.ok(visualService.drillItem(id, request));
    }

    @Operation(summary = "导出订单看板同一发布的下钻结果")
    @PostMapping("/item/{id}/drill/export")
    public ResponseEntity<String> exportOrderDrill(@PathVariable String id, @RequestBody DrillRequest request) {
        return ResponseEntity.ok()
                .header(HttpHeaders.CACHE_CONTROL, "no-store")
                .header(HttpHeaders.CONTENT_DISPOSITION, "attachment; filename=order-region-gmv.csv")
                .contentType(MediaType.parseMediaType("text/csv;charset=UTF-8"))
                .body(visualService.exportOrderDrill(id, request));
    }

    // ==================== 分析板 ====================

    @Operation(summary = "分析板列表")
    @GetMapping("/board/{dashboardId}")
    public R<List<VisualBoard>> boards(@PathVariable String dashboardId) {
        return R.ok(visualService.boards(dashboardId));
    }

    @Operation(summary = "新增分析板（返回新分析板ID）")
    @PostMapping("/board")
    public R<String> createBoard(@RequestBody VisualBoard board) {
        return R.ok(visualService.createBoard(board));
    }

    @Operation(summary = "修改分析板")
    @PutMapping("/board")
    public R<Void> updateBoard(@RequestBody VisualBoard board) {
        visualService.updateBoard(board);
        return R.ok();
    }

    @Operation(summary = "删除分析板（级联删除组件）")
    @DeleteMapping("/board/{id}")
    public R<Void> deleteBoard(@PathVariable String id) {
        visualService.deleteBoard(id);
        return R.ok();
    }

    @Operation(summary = "复制分析板（含组件）")
    @PostMapping("/board/{id}/duplicate")
    public R<String> duplicateBoard(@PathVariable String id) {
        return R.ok(visualService.duplicateBoard(id));
    }

    // ==================== 即席分析查询 ====================

    @Operation(summary = "即席分析查询（自动审核+表权限+参数解析+行数上限）")
    @PostMapping("/analysis/execute")
    public R<AdhocExecuteResponse> adhoc(@RequestBody AdhocQueryRequest request) {
        return R.ok(visualService.executeAdhoc(request));
    }

    @Operation(summary = "保存即席查询（新增/更新，有 id 则更新）")
    @PostMapping("/analysis/save")
    public R<Void> saveAdhoc(@RequestBody AdhocSaveRequest request) {
        visualService.saveAdhoc(request);
        return R.ok();
    }

    @Operation(summary = "收藏即席查询列表（当前用户）")
    @GetMapping("/analysis/saved")
    public R<PageResult<VisualAdhocQuery>> savedAdhoc(@RequestParam(defaultValue = "1") long current,
                                                      @RequestParam(defaultValue = "10") long size,
                                                      @RequestParam(required = false) String keyword) {
        return R.ok(visualService.adhocQueryPage(current, size, keyword, MetadataHolder.getUserId()));
    }

    @Operation(summary = "收藏即席查询详情")
    @GetMapping("/analysis/saved/{id}")
    public R<VisualAdhocQuery> adhocDetail(@PathVariable String id) {
        return R.ok(visualService.getAdhocQuery(id));
    }

    @Operation(summary = "删除收藏即席查询")
    @DeleteMapping("/analysis/saved/{id}")
    public R<Void> deleteAdhoc(@PathVariable String id) {
        visualService.deleteAdhocQuery(id);
        return R.ok();
    }

    @Operation(summary = "即席查询执行历史（当前用户）")
    @GetMapping("/analysis/history")
    public R<PageResult<VisualAdhocHistory>> adhocHistory(@RequestParam(defaultValue = "1") long current,
                                                          @RequestParam(defaultValue = "10") long size) {
        return R.ok(visualService.adhocHistoryPage(current, size, MetadataHolder.getUserId()));
    }

    @Operation(summary = "导出即席查询结果为 CSV")
    @PostMapping("/analysis/export")
    public ResponseEntity<String> exportAdhoc(@RequestBody AdhocQueryRequest request) {
        AdhocExecuteResponse resp = visualService.executeAdhoc(request);
        String csv = visualService.toCsv(resp.getResult());
        return ResponseEntity.ok()
                .header(HttpHeaders.CONTENT_DISPOSITION, "attachment; filename=adhoc_result.csv")
                .contentType(MediaType.TEXT_PLAIN)
                .body(csv);
    }

    @Operation(summary = "将即席查询存为仪表板组件")
    @PostMapping("/analysis/save-as-item")
    public R<String> saveAdhocAsItem(@RequestBody SaveAsItemRequest request) {
        return R.ok(visualService.saveAdhocAsItem(request));
    }
}

record CollaboratorRequest(String username, String role) {}
