package com.datakhaos.visual.service;

import cn.hutool.core.util.StrUtil;
import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.baomidou.mybatisplus.core.toolkit.IdWorker;
import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.baomidou.mybatisplus.extension.plugins.pagination.Page;
import com.datakhaos.common.exception.BusinessException;
import com.datakhaos.common.model.PageResult;
import com.datakhaos.common.model.ResultCode;
import com.datakhaos.common.security.MetadataHolder;
import com.datakhaos.common.security.SqlAuditUtil;
import com.datakhaos.datasource.api.model.ColumnInfo;
import com.datakhaos.datasource.api.model.QueryResult;
import com.datakhaos.permission.api.model.ProjectGroupDto;
import com.datakhaos.permission.api.service.PermissionApiClient;
import com.datakhaos.visual.dto.AdhocExecuteResponse;
import com.datakhaos.visual.dto.AdhocQueryRequest;
import com.datakhaos.visual.dto.AdhocSaveRequest;
import com.datakhaos.visual.dto.DashboardViewDto;
import com.datakhaos.visual.dto.DraftSaveRequest;
import com.datakhaos.visual.dto.DraftSaveResult;
import com.datakhaos.visual.dto.DrillRequest;
import com.datakhaos.visual.dto.SaveAsItemRequest;
import com.datakhaos.visual.dto.ShareCreateRequest;
import com.datakhaos.visual.dto.ShareDto;
import com.datakhaos.visual.dto.ShareMetaDto;
import com.datakhaos.visual.entity.VisualAdhocHistory;
import com.datakhaos.visual.entity.VisualAdhocQuery;
import com.datakhaos.visual.entity.VisualBoard;
import com.datakhaos.visual.entity.VisualDashboard;
import com.datakhaos.visual.entity.VisualDashboardCollaborator;
import com.datakhaos.visual.entity.VisualDashboardPage;
import com.datakhaos.visual.entity.VisualDashboardFavorite;
import com.datakhaos.visual.entity.VisualDashboardShare;
import com.datakhaos.visual.entity.VisualDashboardItem;
import com.datakhaos.visual.entity.VisualDashboardVersion;
import com.datakhaos.visual.mapper.VisualAdhocHistoryMapper;
import com.datakhaos.visual.mapper.VisualAdhocQueryMapper;
import com.datakhaos.visual.mapper.VisualBoardMapper;
import com.datakhaos.visual.mapper.VisualDashboardItemMapper;
import com.datakhaos.visual.mapper.VisualDashboardMapper;
import com.datakhaos.visual.mapper.VisualDashboardVersionMapper;
import com.datakhaos.visual.mapper.VisualDashboardShareMapper;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.*;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * 可视化服务：仪表板/组件管理与数据查询。
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class VisualService {

    private final VisualDashboardMapper dashboardMapper;
    private final VisualDashboardItemMapper itemMapper;
    private final VisualDashboardVersionMapper versionMapper;
    private final VisualBoardMapper boardMapper;
    private final VisualAdhocQueryMapper adhocQueryMapper;
    private final VisualAdhocHistoryMapper adhocHistoryMapper;
    private final ObjectMapper objectMapper;
    private final BiGatewayClient biGateway;
    private final OrderDashboardService orders;
    private final PermissionApiClient permissions;
    private final com.datakhaos.visual.mapper.VisualDashboardFavoriteMapper favoriteMapper;
    private final org.springframework.jdbc.core.JdbcTemplate jdbc;
    private final com.datakhaos.visual.mapper.VisualDashboardCollaboratorMapper collaboratorMapper;
    private final com.datakhaos.visual.mapper.VisualDashboardPageMapper pageMapper;
    private final VisualDashboardShareMapper shareMapper;
    private final VisualAccessService access;

    /** 即席查询结果行数上限（防止大结果集拖垮前端/网络） */
    @Value("${visual.adhoc.max-rows:10000}")
    private int adhocMaxRows;

    // ==================== 仪表板 ====================

    public PageResult<VisualDashboard> dashboardPage(long current, long size, String keyword, String projectId,
                                                     String scope) {
        String userId = access.currentUserId();
        String projectFilter = StrUtil.trimToNull(projectId);
        if (projectFilter != null) {
            requireProjectMember(userId, projectFilter);
        }
        String mode = StrUtil.trimToEmpty(scope).toUpperCase();
        List<String> favoriteIds = "FAVORITE".equals(mode) ? myFavorites(userId) : List.of();
        boolean admin = access.isAdmin(userId);
        List<String> projectIds = admin ? List.of() : access.projectGroupIds(userId);
        Set<String> editCollabIds = new HashSet<>();
        Set<String> viewCollabIds = new HashSet<>();
        if (!admin) {
            for (VisualDashboardCollaborator c : collaboratorMapper.selectList(
                    new LambdaQueryWrapper<VisualDashboardCollaborator>().eq(VisualDashboardCollaborator::getUserId, userId))) {
                viewCollabIds.add(c.getDashboardId());
                if ("EDITOR".equalsIgnoreCase(c.getRole())) editCollabIds.add(c.getDashboardId());
            }
        }
        LambdaQueryWrapper<VisualDashboard> wrapper = new LambdaQueryWrapper<VisualDashboard>()
                .eq(VisualDashboard::getDeleted, 0)
                .eq("OWNED".equals(mode), VisualDashboard::getCreateBy, userId)
                .in("FAVORITE".equals(mode), VisualDashboard::getId, favoriteIds.isEmpty() ? List.of("-") : favoriteIds)
                .eq(projectFilter != null, VisualDashboard::getProjectId, projectFilter)
                .like(StrUtil.isNotBlank(keyword), VisualDashboard::getName, keyword)
                .orderByDesc(VisualDashboard::getCreateTime);
        if (!admin) {
            wrapper.and(w -> {
                w.eq(VisualDashboard::getCreateBy, userId);
                if (!viewCollabIds.isEmpty()) w.or().in(VisualDashboard::getId, viewCollabIds);
                if (!projectIds.isEmpty()) w.or().in(VisualDashboard::getProjectId, projectIds);
            });
        }
        Page<VisualDashboard> page = dashboardMapper.selectPage(new Page<>(current, size), wrapper);
        for (VisualDashboard row : page.getRecords()) {
            boolean owner = userId.equals(row.getCreateBy());
            row.setCanManage(admin || owner);
            row.setCanEdit(admin || owner || editCollabIds.contains(row.getId()));
        }
        enrichDashboards(page.getRecords());
        return PageResult.of(page.getCurrent(), page.getSize(), page.getTotal(), page.getRecords());
    }

    /** 我收藏的看板 ID */
    public List<String> myFavorites(String userId) {
        if (StrUtil.isBlank(userId)) return List.of();
        return favoriteMapper.selectList(new LambdaQueryWrapper<VisualDashboardFavorite>()
                        .eq(VisualDashboardFavorite::getUserId, userId))
                .stream().map(VisualDashboardFavorite::getDashboardId).toList();
    }

    public boolean isFavorite(String dashboardId, String userId) {
        if (StrUtil.isBlank(dashboardId) || StrUtil.isBlank(userId)) return false;
        long count = favoriteMapper.selectCount(new LambdaQueryWrapper<VisualDashboardFavorite>()
                .eq(VisualDashboardFavorite::getDashboardId, dashboardId)
                .eq(VisualDashboardFavorite::getUserId, userId));
        return count > 0;
    }

    @Transactional(rollbackFor = Exception.class)
    public void favorite(String dashboardId) {
        String userId = access.currentUserId();
        access.requireView(getDashboard(dashboardId), userId);
        if (!isFavorite(dashboardId, userId)) {
            VisualDashboardFavorite fav = new VisualDashboardFavorite();
            fav.setId(IdWorker.getIdStr());
            fav.setDashboardId(dashboardId);
            fav.setUserId(userId);
            favoriteMapper.insert(fav);
        }
    }

    @Transactional(rollbackFor = Exception.class)
    public void unfavorite(String dashboardId) {
        String userId = MetadataHolder.getUserId();
        favoriteMapper.delete(new LambdaQueryWrapper<VisualDashboardFavorite>()
                .eq(VisualDashboardFavorite::getDashboardId, dashboardId)
                .eq(VisualDashboardFavorite::getUserId, userId));
    }

    /* ---------- 多标签页 ---------- */

    public List<VisualDashboardPage> pages(String dashboardId) {
        access.requireView(getDashboard(dashboardId), access.currentUserId());
        return pageMapper.selectList(new LambdaQueryWrapper<VisualDashboardPage>()
                .eq(VisualDashboardPage::getDashboardId, dashboardId)
                .orderByAsc(VisualDashboardPage::getSortOrder));
    }

    @Transactional(rollbackFor = Exception.class)
    public VisualDashboardPage savePage(VisualDashboardPage page) {
        if (StrUtil.isBlank(page.getDashboardId())) {
            throw new BusinessException(ResultCode.VALIDATE_FAILED, "缺少看板ID");
        }
        String userId = access.currentUserId();
        access.requireEdit(getDashboard(page.getDashboardId()), userId);
        if (StrUtil.isBlank(page.getId())) {
            VisualDashboardPage created = new VisualDashboardPage();
            created.setId(IdWorker.getIdStr());
            created.setDashboardId(page.getDashboardId());
            created.setPageName(StrUtil.blankToDefault(page.getPageName(), "新页面"));
            created.setPageCode(page.getPageCode());
            created.setSortOrder(page.getSortOrder() == null ? pages(page.getDashboardId()).size() : page.getSortOrder());
            created.setCanvasWidth(page.getCanvasWidth() == null ? 1920 : page.getCanvasWidth());
            created.setCanvasHeight(page.getCanvasHeight() == null ? 1080 : page.getCanvasHeight());
            created.setCanvasBg(StrUtil.blankToDefault(page.getCanvasBg(), "#f5f7fa"));
            created.setStatus(page.getStatus() == null ? 1 : page.getStatus());
            pageMapper.insert(created);
            return created;
        }
        VisualDashboardPage existing = pageMapper.selectById(page.getId());
        if (existing == null || !existing.getDashboardId().equals(page.getDashboardId())) {
            throw new BusinessException(ResultCode.NOT_FOUND, "页面不存在");
        }
        access.requireEdit(getDashboard(existing.getDashboardId()), userId);
        if (StrUtil.isNotBlank(page.getPageName())) existing.setPageName(page.getPageName());
        if (page.getSortOrder() != null) existing.setSortOrder(page.getSortOrder());
        if (page.getCanvasWidth() != null) existing.setCanvasWidth(page.getCanvasWidth());
        if (page.getCanvasHeight() != null) existing.setCanvasHeight(page.getCanvasHeight());
        if (StrUtil.isNotBlank(page.getCanvasBg())) existing.setCanvasBg(page.getCanvasBg());
        if (page.getStatus() != null) existing.setStatus(page.getStatus());
        pageMapper.updateById(existing);
        return existing;
    }

    @Transactional(rollbackFor = Exception.class)
    public void deletePage(String dashboardId, String pageId) {
        access.requireEdit(getDashboard(dashboardId), access.currentUserId());
        var list = pages(dashboardId);
        if (list.size() <= 1) {
            throw new BusinessException(ResultCode.VALIDATE_FAILED, "至少保留一个页面");
        }
        VisualDashboardPage target = list.stream().filter(p -> p.getId().equals(pageId)).findFirst()
                .orElseThrow(() -> new BusinessException(ResultCode.NOT_FOUND, "页面不存在"));
        // 页面下的组件置为无页面（不再展示），避免误删数据
        itemMapper.update(null, Wrappers.<VisualDashboardItem>lambdaUpdate()
                .eq(VisualDashboardItem::getPageId, pageId)
                .set(VisualDashboardItem::getPageId, (String) null));
        pageMapper.deleteById(target.getId());
    }

    /** 协作成员列表（权限管控：仅项目内可见）。 */
    public List<VisualDashboardCollaborator> collaborators(String dashboardId) {
        access.requireView(getDashboard(dashboardId), access.currentUserId());
        return collaboratorMapper.selectList(new LambdaQueryWrapper<VisualDashboardCollaborator>()
                .eq(VisualDashboardCollaborator::getDashboardId, dashboardId)
                .orderByAsc(VisualDashboardCollaborator::getRole));
    }

    @Transactional(rollbackFor = Exception.class)
    public VisualDashboardCollaborator addCollaborator(String dashboardId, String username, String role) {
        access.requireManage(getDashboard(dashboardId), access.currentUserId());
        if (StrUtil.isBlank(username)) {
            throw new BusinessException("用户名不能为空");
        }
        var user = jdbc.queryForObject(
                "SELECT id, username FROM sys_user WHERE username = ? LIMIT 1",
                (rs, i) -> new Object[]{rs.getString("id"), rs.getString("username")},
                StrUtil.trimToNull(username));
        if (user == null) {
            throw new BusinessException(ResultCode.NOT_FOUND, "用户不存在: " + username);
        }
        boolean exists = collaboratorMapper.selectCount(new LambdaQueryWrapper<VisualDashboardCollaborator>()
                .eq(VisualDashboardCollaborator::getDashboardId, dashboardId)
                .eq(VisualDashboardCollaborator::getUserId, String.valueOf(user[0]))) > 0;
        if (exists) {
            throw new BusinessException(ResultCode.VALIDATE_FAILED, "该用户已在协作名单");
        }
        VisualDashboardCollaborator collab = new VisualDashboardCollaborator();
        collab.setId(IdWorker.getIdStr());
        collab.setDashboardId(dashboardId);
        collab.setUserId(String.valueOf(user[0]));
        collab.setUsername(String.valueOf(user[1]));
        collab.setRole("EDITOR".equalsIgnoreCase(role) ? "EDITOR" : "VIEWER");
        collaboratorMapper.insert(collab);
        return collab;
    }

    @Transactional(rollbackFor = Exception.class)
    public void removeCollaborator(String dashboardId, String userId) {
        String currentUserId = access.currentUserId();
        access.requireManage(getDashboard(dashboardId), currentUserId);
        collaboratorMapper.delete(new LambdaQueryWrapper<VisualDashboardCollaborator>()
                .eq(VisualDashboardCollaborator::getDashboardId, dashboardId)
                .eq(VisualDashboardCollaborator::getUserId, userId));
    }

    /** 列表字段补全：管理员 / 项目组空间 / 末次编辑人 / 协作成员。 */
    private void enrichDashboards(List<VisualDashboard> rows) {
        if (rows.isEmpty()) return;
        Map<String, String> users = new LinkedHashMap<>();
        for (var u : jdbc.queryForList("SELECT id, username FROM sys_user")) {
            users.put(String.valueOf(u.get("id")), String.valueOf(u.get("username")));
        }
        Map<String, String> groups = new LinkedHashMap<>();
        for (var g : jdbc.queryForList("SELECT id, project_name AS group_name FROM sg_project_group")) {
            groups.put(String.valueOf(g.get("id")), String.valueOf(g.get("group_name")));
        }
        List<String> ids = rows.stream().map(VisualDashboard::getId).toList();
        Map<String, String> lastEditor = new LinkedHashMap<>();
        String in = ids.stream().map(id -> "'" + id + "'").collect(java.util.stream.Collectors.joining(","));
        try {
            for (var v : jdbc.queryForList("SELECT v.dashboard_id, v.create_by FROM visual_dashboard_version v "
                    + "JOIN (SELECT dashboard_id, MAX(create_time) AS c FROM visual_dashboard_version "
                    + "WHERE dashboard_id IN (" + in + ") GROUP BY dashboard_id) t ON t.dashboard_id = v.dashboard_id AND t.c = v.create_time")) {
                lastEditor.put(String.valueOf(v.get("dashboard_id")), users.getOrDefault(String.valueOf(v.get("create_by")), "-"));
            }
            for (var c : jdbc.queryForList("SELECT dashboard_id, user_id, username FROM visual_dashboard_collaborator "
                    + "WHERE dashboard_id IN (" + in + ") ORDER BY create_time")) {
                VisualDashboard row = rows.stream().filter(r -> r.getId().equals(String.valueOf(c.get("dashboard_id")))).findFirst().orElse(null);
                if (row != null) {
                    if (row.getCollaborators() == null) row.setCollaborators(new ArrayList<>());
                    row.getCollaborators().add(String.valueOf(c.get("username")));
                }
            }
        } catch (RuntimeException ignored) {
            // 展示字段缺失不影响主流程
        }
        try {
            Map<String, String> datasetNames = new LinkedHashMap<>();
            for (var d : jdbc.queryForList("SELECT id, name FROM visual_dataset")) {
                datasetNames.put(String.valueOf(d.get("id")), String.valueOf(d.get("name")));
            }
            Map<String, List<String>> dashboardDatasets = new LinkedHashMap<>();
            for (var it : jdbc.queryForList("SELECT dashboard_id, data_config FROM visual_dashboard_item WHERE dashboard_id IN (" + in + ")")) {
                String did = String.valueOf(it.get("dashboard_id"));
                Object dc = it.get("data_config");
                if (dc == null) continue;
                try {
                    Map<String, Object> cfg = objectMapper.readValue(String.valueOf(dc), new TypeReference<Map<String, Object>>() {});
                    Object dsId = cfg.get("datasetId");
                    if (dsId != null && datasetNames.containsKey(String.valueOf(dsId))) {
                        String name = datasetNames.get(String.valueOf(dsId));
                        List<String> names = dashboardDatasets.computeIfAbsent(did, k -> new ArrayList<>());
                        if (!names.contains(name)) names.add(name);
                    }
                } catch (Exception ignored) { }
            }
            for (VisualDashboard row : rows) {
                row.setDatasets(dashboardDatasets.getOrDefault(row.getId(), new ArrayList<>()));
            }
        } catch (RuntimeException ignored) { }
        for (VisualDashboard row : rows) {
            String createBy = row.getCreateBy();
            row.setAdminName(createBy == null ? "-" : users.getOrDefault(createBy, createBy));
            row.setCreateByName(row.getAdminName());
            String projectId = row.getProjectId();
            row.setProjectName(projectId == null ? "-" : groups.getOrDefault(projectId, projectId));
            row.setLastEditor(lastEditor.getOrDefault(row.getId(), "-"));
            if (row.getCollaborators() == null) row.setCollaborators(new ArrayList<>());
            row.setCollaboratorCount(row.getCollaborators().size());
        }
    }

    /** 项目归属校验：当前用户必须是该项目组成员（撤权后立即收紧可见范围）。 */
    private void requireProjectMember(String userId, String projectId) {
        List<ProjectGroupDto> groups;
        try {
            groups = permissions.getUserPermission(userId).getProjectGroups();
        } catch (RuntimeException e) {
            throw new BusinessException(ResultCode.SYSTEM_ERROR, "权限服务暂不可用，无法校验项目组");
        }
        boolean member = groups != null && groups.stream().anyMatch(g -> projectId.equals(g.getId()));
        if (!member) {
            throw new BusinessException(ResultCode.FORBIDDEN, "不是项目 " + projectId + " 的成员");
        }
    }

    public VisualDashboard getDashboard(String id) {
        VisualDashboard dashboard = dashboardMapper.selectById(id);
        if (dashboard == null || Integer.valueOf(1).equals(dashboard.getDeleted())) {
            throw new BusinessException(ResultCode.NOT_FOUND, "仪表板不存在: " + id);
        }
        return dashboard;
    }

    /** 读取包含回收站记录在内的原始看板行（仅恢复/彻底删除使用）。 */
    private VisualDashboard getRawDashboard(String id) {
        VisualDashboard dashboard = dashboardMapper.selectById(id);
        if (dashboard == null) {
            throw new BusinessException(ResultCode.NOT_FOUND, "仪表板不存在: " + id);
        }
        return dashboard;
    }

    /** 复制看板（另存为副本）：克隆分析板、页面与组件并重映射 ID，副本归属当前用户为草稿。 */
    @Transactional(rollbackFor = Exception.class)
    public String duplicateDashboard(String dashboardId) {
        String userId = access.currentUserId();
        VisualDashboard source = getDashboard(dashboardId);
        access.requireView(source, userId);
        String baseName = StrUtil.blankToDefault(source.getName(), "未命名看板");
        if (baseName.length() > 180) baseName = baseName.substring(0, 180);
        VisualDashboard copy = new VisualDashboard();
        copy.setName(baseName + "（副本）");
        copy.setDescription(source.getDescription());
        copy.setLayout(source.getLayout());
        copy.setRefreshInterval(source.getRefreshInterval() == null ? 60 : source.getRefreshInterval());
        copy.setProjectId(source.getProjectId());
        copy.setStatus(1);
        copy.setVersion(0);
        copy.setDeleted(0);
        copy.setCreateBy(userId);
        dashboardMapper.insert(copy);

        Map<String, String> boardIdMap = new HashMap<>();
        List<VisualBoard> boards = boardMapper.selectList(new LambdaQueryWrapper<VisualBoard>()
                .eq(VisualBoard::getDashboardId, dashboardId)
                .orderByAsc(VisualBoard::getSortOrder));
        for (VisualBoard b : boards) {
            VisualBoard nb = copyBoardFields(b, null, copy.getId());
            nb.setBoardName(StrUtil.blankToDefault(b.getBoardName(), "标签页"));
            if (nb.getStatus() == null) nb.setStatus(1);
            if (nb.getCollapse() == null) nb.setCollapse(0);
            if (nb.getLocked() == null) nb.setLocked(0);
            boardMapper.insert(nb);
            boardIdMap.put(b.getId(), nb.getId());
        }

        Map<String, String> pageIdMap = new HashMap<>();
        List<VisualDashboardPage> pages = pageMapper.selectList(new LambdaQueryWrapper<VisualDashboardPage>()
                .eq(VisualDashboardPage::getDashboardId, dashboardId)
                .orderByAsc(VisualDashboardPage::getSortOrder));
        for (VisualDashboardPage p : pages) {
            VisualDashboardPage np = new VisualDashboardPage();
            np.setDashboardId(copy.getId());
            np.setPageName(p.getPageName());
            np.setPageCode(p.getPageCode());
            np.setSortOrder(p.getSortOrder());
            np.setCanvasWidth(p.getCanvasWidth());
            np.setCanvasHeight(p.getCanvasHeight());
            np.setCanvasBg(p.getCanvasBg());
            np.setStatus(p.getStatus());
            pageMapper.insert(np);
            pageIdMap.put(p.getId(), np.getId());
        }

        List<VisualDashboardItem> items = itemMapper.selectList(new LambdaQueryWrapper<VisualDashboardItem>()
                .eq(VisualDashboardItem::getDashboardId, dashboardId)
                .orderByAsc(VisualDashboardItem::getPosY)
                .orderByAsc(VisualDashboardItem::getPosX));
        for (VisualDashboardItem it : items) {
            VisualDashboardItem ni = copyItemFields(it, null, copy.getId());
            if (StrUtil.isNotBlank(it.getBoardId())) {
                ni.setBoardId(boardIdMap.get(it.getBoardId()));
            }
            if (StrUtil.isNotBlank(it.getPageId())) {
                ni.setPageId(pageIdMap.get(it.getPageId()));
            }
            itemMapper.insert(ni);
        }
        return copy.getId();
    }

    /** 看板详情（校验查看权限并附带当前用户的可编辑/可管理标记）。 */
    public VisualDashboard dashboardDetail(String id) {
        String userId = access.currentUserId();
        VisualDashboard dashboard = getDashboard(id);
        access.requireView(dashboard, userId);
        dashboard.setCanEdit(access.canEdit(dashboard, userId));
        dashboard.setCanManage(access.canManage(dashboard, userId));
        return dashboard;
    }

    @Transactional(rollbackFor = Exception.class)
    public String createDashboard(VisualDashboard dashboard) {
        String userId = access.currentUserId();
        if (StrUtil.isBlank(dashboard.getName())) {
            throw new BusinessException("仪表板名称不能为空");
        }
        if (StrUtil.isNotBlank(dashboard.getProjectId())) {
            requireProjectMember(userId, dashboard.getProjectId());
        }
        // 只接受名称/描述/布局/刷新/项目字段，状态、版本号、创建人等由服务端控制
        VisualDashboard created = new VisualDashboard();
        created.setName(dashboard.getName().trim());
        created.setDescription(dashboard.getDescription());
        created.setLayout(dashboard.getLayout());
        created.setRefreshInterval(dashboard.getRefreshInterval() == null ? 60 : dashboard.getRefreshInterval());
        created.setProjectId(dashboard.getProjectId());
        created.setStatus(1);
        created.setVersion(0);
        created.setDeleted(0);
        created.setCreateBy(userId);
        dashboardMapper.insert(created);
        return created.getId();
    }

    @Transactional(rollbackFor = Exception.class)
    public void updateDashboard(VisualDashboard dashboard) {
        String userId = access.currentUserId();
        if (StrUtil.isBlank(dashboard.getId())) {
            throw new BusinessException("仪表板ID不能为空");
        }
        VisualDashboard existing = getDashboard(dashboard.getId());
        access.requireEdit(existing, userId);
        VisualDashboard update = new VisualDashboard();
        update.setId(existing.getId());
        if (dashboard.getName() != null && StrUtil.isNotBlank(dashboard.getName())) update.setName(dashboard.getName().trim());
        if (dashboard.getDescription() != null) update.setDescription(dashboard.getDescription());
        if (dashboard.getLayout() != null) update.setLayout(dashboard.getLayout());
        if (dashboard.getRefreshInterval() != null) update.setRefreshInterval(dashboard.getRefreshInterval());
        if (StrUtil.isNotBlank(dashboard.getProjectId()) && !dashboard.getProjectId().equals(existing.getProjectId())) {
            access.requireManage(existing, userId);
            requireProjectMember(userId, dashboard.getProjectId());
            update.setProjectId(dashboard.getProjectId());
        }
        dashboardMapper.updateById(update);
    }

    /** 删除看板：移入回收站（保留分析板/组件/页面/版本快照，可恢复）；协作、收藏与分享立即失效。 */
    @Transactional(rollbackFor = Exception.class)
    public void deleteDashboard(String id) {
        access.requireManage(getDashboard(id), access.currentUserId());
        VisualDashboard update = new VisualDashboard();
        update.setId(id);
        update.setDeleted(1);
        dashboardMapper.updateById(update);
        collaboratorMapper.delete(new LambdaQueryWrapper<VisualDashboardCollaborator>()
                .eq(VisualDashboardCollaborator::getDashboardId, id));
        favoriteMapper.delete(new LambdaQueryWrapper<VisualDashboardFavorite>()
                .eq(VisualDashboardFavorite::getDashboardId, id));
        shareMapper.delete(new LambdaQueryWrapper<VisualDashboardShare>()
                .eq(VisualDashboardShare::getDashboardId, id));
    }

    /** 回收站分页：管理员看全部已删除看板，普通用户看自己删除的看板。 */
    public PageResult<VisualDashboard> recycleBin(long current, long size, String keyword) {
        String userId = access.currentUserId();
        boolean admin = access.isAdmin(userId);
        Page<VisualDashboard> page = dashboardMapper.selectPage(new Page<>(current, size),
                new LambdaQueryWrapper<VisualDashboard>()
                        .eq(VisualDashboard::getDeleted, 1)
                        .eq(!admin, VisualDashboard::getCreateBy, userId)
                        .like(StrUtil.isNotBlank(keyword), VisualDashboard::getName, keyword)
                        .orderByDesc(VisualDashboard::getUpdateTime));
        for (VisualDashboard row : page.getRecords()) {
            boolean owner = userId.equals(row.getCreateBy());
            row.setCanManage(admin || owner);
            row.setCanEdit(false);
        }
        enrichDashboards(page.getRecords());
        return PageResult.of(page.getCurrent(), page.getSize(), page.getTotal(), page.getRecords());
    }

    /** 从回收站恢复看板。 */
    @Transactional(rollbackFor = Exception.class)
    public void restoreDashboard(String id) {
        String userId = access.currentUserId();
        VisualDashboard dashboard = getRawDashboard(id);
        if (!Integer.valueOf(1).equals(dashboard.getDeleted())) {
            throw new BusinessException("看板不在回收站中");
        }
        access.requireManage(dashboard, userId);
        VisualDashboard update = new VisualDashboard();
        update.setId(id);
        update.setDeleted(0);
        dashboardMapper.updateById(update);
    }

    /** 彻底删除回收站中的看板及其全部关联数据（不可恢复）。 */
    @Transactional(rollbackFor = Exception.class)
    public void purgeDashboard(String id) {
        String userId = access.currentUserId();
        VisualDashboard dashboard = getRawDashboard(id);
        if (!Integer.valueOf(1).equals(dashboard.getDeleted())) {
            throw new BusinessException("请先将看板删除到回收站再彻底删除");
        }
        access.requireManage(dashboard, userId);
        itemMapper.delete(new LambdaQueryWrapper<VisualDashboardItem>().eq(VisualDashboardItem::getDashboardId, id));
        boardMapper.delete(new LambdaQueryWrapper<VisualBoard>().eq(VisualBoard::getDashboardId, id));
        versionMapper.delete(new LambdaQueryWrapper<VisualDashboardVersion>().eq(VisualDashboardVersion::getDashboardId, id));
        pageMapper.delete(new LambdaQueryWrapper<VisualDashboardPage>().eq(VisualDashboardPage::getDashboardId, id));
        collaboratorMapper.delete(new LambdaQueryWrapper<VisualDashboardCollaborator>().eq(VisualDashboardCollaborator::getDashboardId, id));
        favoriteMapper.delete(new LambdaQueryWrapper<VisualDashboardFavorite>().eq(VisualDashboardFavorite::getDashboardId, id));
        shareMapper.delete(new LambdaQueryWrapper<VisualDashboardShare>().eq(VisualDashboardShare::getDashboardId, id));
        dashboardMapper.deleteById(id);
    }

    // ==================== 版本控制 ====================

    /** 上线：生成当前草稿的快照版本，并置为已上线 */
    @Transactional(rollbackFor = Exception.class)
    public Integer publish(String dashboardId, String remark) {
        String userId = access.currentUserId();
        VisualDashboard dashboard = getDashboard(dashboardId);
        access.requireManage(dashboard, userId);
        // 锁定看板行，避免并发发布生成重复版本号
        Integer lockedVersion = jdbc.queryForObject(
                "SELECT version FROM visual_dashboard WHERE id = ? FOR UPDATE", Integer.class, dashboardId);
        List<VisualDashboardItem> items = itemMapper.selectList(new LambdaQueryWrapper<VisualDashboardItem>()
                .eq(VisualDashboardItem::getDashboardId, dashboardId));
        List<VisualBoard> boards = boardMapper.selectList(new LambdaQueryWrapper<VisualBoard>()
                .eq(VisualBoard::getDashboardId, dashboardId)
                .orderByAsc(VisualBoard::getSortOrder));
        List<VisualDashboardPage> pages = pageMapper.selectList(new LambdaQueryWrapper<VisualDashboardPage>()
                .eq(VisualDashboardPage::getDashboardId, dashboardId)
                .orderByAsc(VisualDashboardPage::getSortOrder));
        int newVersion = (lockedVersion == null ? 0 : lockedVersion) + 1;

        VisualDashboardVersion version = new VisualDashboardVersion();
        version.setDashboardId(dashboardId);
        version.setVersion(newVersion);
        version.setName(dashboard.getName());
        version.setDescription(dashboard.getDescription());
        version.setLayout(dashboard.getLayout());
        version.setRefreshInterval(dashboard.getRefreshInterval());
        version.setItemsJson(writeJson(items));
        version.setBoardsJson(writeJson(boards));
        version.setPagesJson(writeJson(pages));
        version.setRemark(remark);
        version.setCreateBy(userId);
        versionMapper.insert(version);

        VisualDashboard update = new VisualDashboard();
        update.setId(dashboardId);
        update.setVersion(newVersion);
        update.setStatus(2);
        dashboardMapper.updateById(update);
        return newVersion;
    }

    /** 下线：回到草稿状态 */
    @Transactional(rollbackFor = Exception.class)
    public void unpublish(String dashboardId) {
        access.requireManage(getDashboard(dashboardId), access.currentUserId());
        VisualDashboard update = new VisualDashboard();
        update.setId(dashboardId);
        update.setStatus(1);
        dashboardMapper.updateById(update);
    }

    /** 版本列表 */
    public List<VisualDashboardVersion> versionList(String dashboardId) {
        access.requireView(getDashboard(dashboardId), access.currentUserId());
        List<VisualDashboardVersion> list = versionMapper.selectList(new LambdaQueryWrapper<VisualDashboardVersion>()
                .eq(VisualDashboardVersion::getDashboardId, dashboardId)
                .orderByDesc(VisualDashboardVersion::getVersion));
        fillPublisherNames(list);
        return list;
    }

    /** 版本快照详情 */
    public VisualDashboardVersion versionDetail(String versionId) {
        VisualDashboardVersion version = versionMapper.selectById(versionId);
        if (version == null) {
            throw new BusinessException(ResultCode.NOT_FOUND, "版本不存在: " + versionId);
        }
        access.requireView(getDashboard(version.getDashboardId()), access.currentUserId());
        fillPublisherNames(List.of(version));
        return version;
    }

    /** 补充发布人名称（历史版本 create_by 存的是用户ID） */
    private void fillPublisherNames(List<VisualDashboardVersion> versions) {
        if (versions == null || versions.isEmpty()) return;
        Map<String, String> users = new LinkedHashMap<>();
        try {
            for (var u : jdbc.queryForList("SELECT id, username FROM sys_user")) {
                users.put(String.valueOf(u.get("id")), String.valueOf(u.get("username")));
            }
        } catch (RuntimeException ignored) { }
        for (VisualDashboardVersion v : versions) {
            String by = v.getCreateBy();
            v.setPublisherName(by == null ? "-" : users.getOrDefault(by, by));
        }
    }

    /**
     * 查看态数据：默认只读最新发布快照。
     * @param draft true=编辑者草稿预览；versionId 非空=查看指定历史版本快照
     */
    public DashboardViewDto view(String dashboardId, boolean draft, String versionId) {
        String userId = access.currentUserId();
        VisualDashboard dashboard = getDashboard(dashboardId);
        access.requireView(dashboard, userId);
        boolean canEdit = access.canEdit(dashboard, userId);
        boolean canManage = access.canManage(dashboard, userId);
        if (draft && !canEdit) {
            throw new BusinessException(ResultCode.FORBIDDEN, "没有编辑权限，无法预览草稿");
        }
        DashboardViewDto dto = new DashboardViewDto();
        VisualDashboardVersion latest = versionMapper.selectOne(new LambdaQueryWrapper<VisualDashboardVersion>()
                .eq(VisualDashboardVersion::getDashboardId, dashboardId)
                .orderByDesc(VisualDashboardVersion::getVersion)
                .last("LIMIT 1"));
        dto.setLatestVersion(latest == null ? null : latest.getVersion());

        if (StrUtil.isNotBlank(versionId)) {
            VisualDashboardVersion v = versionDetail(versionId);
            if (!StrUtil.equals(v.getDashboardId(), dashboardId)) {
                throw new BusinessException("版本不属于该看板");
            }
            applySnapshot(dto, dashboard, v, "VERSION");
            decorateViewDashboard(dto, canEdit, canManage);
            return dto;
        }
        if (draft) {
            dto.setViewMode("DRAFT");
            dto.setDashboard(dashboard);
            dto.setBoards(boards(dashboardId));
            dto.setPages(pages(dashboardId));
            dto.setItems(items(dashboardId));
            if (latest != null) {
                dto.setPublishedVersion(latest.getVersion());
                dto.setPublishedAt(latest.getCreateTime());
                dto.setPublishNote(latest.getRemark());
            }
            decorateViewDashboard(dto, canEdit, canManage);
            return dto;
        }
        boolean online = Integer.valueOf(2).equals(dashboard.getStatus());
        if (online && latest != null) {
            applySnapshot(dto, dashboard, latest, "PUBLISHED");
            decorateViewDashboard(dto, canEdit, canManage);
            return dto;
        }
        // 兼容存量：已标记上线但无快照记录的历史看板，退回实时配置
        if (online) {
            dto.setViewMode("LEGACY");
            dto.setDashboard(dashboard);
            dto.setBoards(boards(dashboardId));
            dto.setPages(pages(dashboardId));
            dto.setItems(items(dashboardId));
            dto.setPublishedVersion(dashboard.getVersion());
            decorateViewDashboard(dto, canEdit, canManage);
            return dto;
        }
        // 未上线或已下线：不再返回历史快照内容（历史快照仅能通过 versionId 显式查看）
        dto.setViewMode("UNPUBLISHED");
        dto.setDashboard(dashboard);
        decorateViewDashboard(dto, canEdit, canManage);
        return dto;
    }

    private void decorateViewDashboard(DashboardViewDto dto, boolean canEdit, boolean canManage) {
        VisualDashboard meta = dto.getDashboard() == null ? new VisualDashboard() : dto.getDashboard();
        meta.setCanEdit(canEdit);
        meta.setCanManage(canManage);
        dto.setDashboard(meta);
    }

    private void applySnapshot(DashboardViewDto dto, VisualDashboard dashboard, VisualDashboardVersion v, String mode) {
        VisualDashboard meta = new VisualDashboard();
        meta.setId(dashboard.getId());
        meta.setName(v.getName() == null ? dashboard.getName() : v.getName());
        meta.setDescription(v.getDescription() == null ? dashboard.getDescription() : v.getDescription());
        meta.setLayout(v.getLayout() == null ? dashboard.getLayout() : v.getLayout());
        meta.setRefreshInterval(v.getRefreshInterval() == null ? dashboard.getRefreshInterval() : v.getRefreshInterval());
        meta.setStatus(2);
        meta.setVersion(v.getVersion());
        meta.setCreateBy(dashboard.getCreateBy());
        meta.setCreateTime(dashboard.getCreateTime());
        meta.setUpdateTime(dashboard.getUpdateTime());
        dto.setDashboard(meta);
        dto.setViewMode(mode);
        dto.setBoards(readBoards(v.getBoardsJson()));
        dto.setPages(readPages(v.getPagesJson()));
        dto.setItems(readItems(v.getItemsJson()));
        dto.setPublishedVersion(v.getVersion());
        dto.setPublishedAt(v.getCreateTime());
        dto.setPublishNote(v.getRemark());
    }

    private List<VisualDashboardPage> readPages(String pagesJson) {
        if (StrUtil.isBlank(pagesJson)) {
            return Collections.emptyList();
        }
        try {
            return objectMapper.readValue(pagesJson, new TypeReference<List<VisualDashboardPage>>() {
            });
        } catch (Exception e) {
            return Collections.emptyList();
        }
    }

    /** 回滚到指定版本：用快照覆盖仪表板信息与组件 */
    @Transactional(rollbackFor = Exception.class)
    public void rollback(String dashboardId, String versionId) {
        String userId = access.currentUserId();
        VisualDashboard dashboard = getDashboard(dashboardId);
        access.requireManage(dashboard, userId);
        VisualDashboardVersion version = versionDetail(versionId);
        if (!StrUtil.equals(version.getDashboardId(), dashboardId)) {
            throw new BusinessException("版本不属于该仪表板");
        }

        VisualDashboard update = new VisualDashboard();
        update.setId(dashboardId);
        update.setName(version.getName());
        update.setDescription(version.getDescription());
        update.setLayout(version.getLayout());
        update.setRefreshInterval(version.getRefreshInterval());
        update.setStatus(1);
        dashboardMapper.updateById(update);

        List<VisualDashboardItem> items = readItems(version.getItemsJson());
        itemMapper.delete(new LambdaQueryWrapper<VisualDashboardItem>()
                .eq(VisualDashboardItem::getDashboardId, dashboardId));
        for (VisualDashboardItem item : items) {
            // 保留快照中的组件/分析板/页面 ID，确保组件与标签页的引用关系不丢失
            item.setDashboardId(dashboardId);
            item.setCreateTime(null);
            if (StrUtil.isBlank(item.getId())) item.setId(null);
            itemMapper.insert(item);
        }

        if (StrUtil.isNotBlank(version.getBoardsJson())) {
            List<VisualBoard> boards = readBoards(version.getBoardsJson());
            boardMapper.delete(new LambdaQueryWrapper<VisualBoard>()
                    .eq(VisualBoard::getDashboardId, dashboardId));
            for (VisualBoard board : boards) {
                board.setDashboardId(dashboardId);
                board.setCreateTime(null);
                if (StrUtil.isBlank(board.getId())) board.setId(null);
                boardMapper.insert(board);
            }
        }

        if (StrUtil.isNotBlank(version.getPagesJson())) {
            List<VisualDashboardPage> pages = readPages(version.getPagesJson());
            pageMapper.delete(new LambdaQueryWrapper<VisualDashboardPage>()
                    .eq(VisualDashboardPage::getDashboardId, dashboardId));
            for (VisualDashboardPage page : pages) {
                page.setDashboardId(dashboardId);
                page.setCreateTime(null);
                if (StrUtil.isBlank(page.getId())) page.setId(null);
                pageMapper.insert(page);
            }
        }
    }

    private List<VisualBoard> readBoards(String boardsJson) {
        if (StrUtil.isBlank(boardsJson)) {
            return Collections.emptyList();
        }
        try {
            return objectMapper.readValue(boardsJson, new TypeReference<List<VisualBoard>>() {
            });
        } catch (Exception e) {
            throw new BusinessException("解析分析板快照失败: " + e.getMessage());
        }
    }

    private String writeJson(List<?> items) {
        try {
            return objectMapper.writeValueAsString(items == null ? Collections.emptyList() : items);
        } catch (Exception e) {
            throw new BusinessException("生成版本快照失败: " + e.getMessage());
        }
    }

    private List<VisualDashboardItem> readItems(String itemsJson) {
        if (StrUtil.isBlank(itemsJson)) {
            return Collections.emptyList();
        }
        try {
            return objectMapper.readValue(itemsJson, new TypeReference<List<VisualDashboardItem>>() {
            });
        } catch (Exception e) {
            throw new BusinessException("解析版本快照失败: " + e.getMessage());
        }
    }

    // ==================== 组件 ====================

    public List<VisualDashboardItem> items(String dashboardId) {
        access.requireView(getDashboard(dashboardId), access.currentUserId());
        return itemMapper.selectList(new LambdaQueryWrapper<VisualDashboardItem>()
                .eq(VisualDashboardItem::getDashboardId, dashboardId)
                .orderByAsc(VisualDashboardItem::getPosY)
                .orderByAsc(VisualDashboardItem::getPosX));
    }

    @Transactional(rollbackFor = Exception.class)
    public void saveItem(VisualDashboardItem item) {
        String userId = access.currentUserId();
        if (StrUtil.isBlank(item.getDashboardId())) {
            throw new BusinessException("仪表板ID不能为空");
        }
        VisualDashboard dashboard = getDashboard(item.getDashboardId());
        access.requireEdit(dashboard, userId);
        if (StrUtil.isBlank(item.getChartType())) {
            item.setChartType("TABLE");
        }
        if (StrUtil.isNotBlank(item.getBoardId())) {
            VisualBoard board = boardMapper.selectById(item.getBoardId());
            if (board == null || !dashboard.getId().equals(board.getDashboardId())) {
                throw new BusinessException("分析板不属于该看板: " + item.getBoardId());
            }
        }
        VisualDashboardItem existing = StrUtil.isBlank(item.getId()) ? null : itemMapper.selectById(item.getId());
        if (existing != null) {
            if (!dashboard.getId().equals(existing.getDashboardId())) {
                throw new BusinessException(ResultCode.FORBIDDEN, "不能将组件移动到其他看板");
            }
            itemMapper.updateById(copyItemFields(item, existing.getId(), existing.getDashboardId()));
        } else {
            VisualDashboardItem created = copyItemFields(item, item.getId(), dashboard.getId());
            if (StrUtil.isBlank(item.getId())) created.setId(null);
            itemMapper.insert(created);
        }
    }

    /** 组件字段白名单：忽略客户端提交的 createTime 等非配置字段 */
    private VisualDashboardItem copyItemFields(VisualDashboardItem src, String id, String dashboardId) {
        VisualDashboardItem t = new VisualDashboardItem();
        t.setId(id);
        t.setDashboardId(dashboardId);
        t.setBoardId(src.getBoardId());
        t.setPageId(src.getPageId());
        t.setTitle(src.getTitle());
        t.setChartType(src.getChartType());
        t.setDatasourceId(src.getDatasourceId());
        t.setQuerySql(src.getQuerySql());
        t.setDrillSql(src.getDrillSql());
        t.setConfig(src.getConfig());
        t.setDataConfig(src.getDataConfig());
        t.setStyleConfig(src.getStyleConfig());
        t.setPosX(src.getPosX());
        t.setPosY(src.getPosY());
        t.setWidth(src.getWidth());
        t.setHeight(src.getHeight());
        t.setZIndex(src.getZIndex());
        t.setBgColor(src.getBgColor());
        t.setBorderRadius(src.getBorderRadius());
        t.setBorderWidth(src.getBorderWidth());
        t.setBorderColor(src.getBorderColor());
        t.setLocked(src.getLocked());
        t.setVisible(src.getVisible());
        return t;
    }

    @Transactional(rollbackFor = Exception.class)
    public void deleteItem(String id) {
        VisualDashboardItem item = itemMapper.selectById(id);
        if (item == null) return;
        access.requireEdit(getDashboard(item.getDashboardId()), access.currentUserId());
        itemMapper.deleteById(id);
    }

    // ==================== 分析板 ====================

    /** 分析板列表 */
    public List<VisualBoard> boards(String dashboardId) {
        access.requireView(getDashboard(dashboardId), access.currentUserId());
        return boardMapper.selectList(new LambdaQueryWrapper<VisualBoard>()
                .eq(VisualBoard::getDashboardId, dashboardId)
                .orderByAsc(VisualBoard::getSortOrder));
    }

    @Transactional(rollbackFor = Exception.class)
    public String createBoard(VisualBoard board) {
        if (StrUtil.isBlank(board.getDashboardId())) {
            throw new BusinessException("仪表板ID不能为空");
        }
        access.requireEdit(getDashboard(board.getDashboardId()), access.currentUserId());
        if (StrUtil.isBlank(board.getBoardName())) {
            throw new BusinessException("分析板标题不能为空");
        }
        board.setStatus(board.getStatus() == null ? 1 : board.getStatus());
        board.setCollapse(board.getCollapse() == null ? 0 : board.getCollapse());
        board.setLocked(board.getLocked() == null ? 0 : board.getLocked());
        board.setRefreshInterval(board.getRefreshInterval() == null ? 60 : board.getRefreshInterval());
        board.setSortOrder(board.getSortOrder() == null ? 0 : board.getSortOrder());
        if (StrUtil.isBlank(board.getId()) || boardMapper.selectById(board.getId()) != null) {
            board.setId(null);
        }
        boardMapper.insert(board);
        return board.getId();
    }

    @Transactional(rollbackFor = Exception.class)
    public void updateBoard(VisualBoard board) {
        String userId = access.currentUserId();
        if (StrUtil.isBlank(board.getId())) {
            throw new BusinessException("分析板ID不能为空");
        }
        VisualBoard existing = boardMapper.selectById(board.getId());
        if (existing == null) {
            throw new BusinessException(ResultCode.NOT_FOUND, "分析板不存在: " + board.getId());
        }
        access.requireEdit(getDashboard(existing.getDashboardId()), userId);
        if (StrUtil.isNotBlank(board.getDashboardId()) && !existing.getDashboardId().equals(board.getDashboardId())) {
            throw new BusinessException(ResultCode.FORBIDDEN, "不能将分析板移动到其他看板");
        }
        boardMapper.updateById(copyBoardFields(board, existing.getId(), existing.getDashboardId()));
    }

    private VisualBoard copyBoardFields(VisualBoard src, String id, String dashboardId) {
        VisualBoard t = new VisualBoard();
        t.setId(id);
        t.setDashboardId(dashboardId);
        t.setBoardName(src.getBoardName());
        t.setSubtitle(src.getSubtitle());
        t.setIcon(src.getIcon());
        t.setBoardType(src.getBoardType());
        t.setLayout(src.getLayout());
        t.setFilters(src.getFilters());
        t.setLinkGlobal(src.getLinkGlobal());
        t.setRefreshInterval(src.getRefreshInterval());
        t.setCollapse(src.getCollapse());
        t.setLocked(src.getLocked());
        t.setSortOrder(src.getSortOrder());
        t.setStatus(src.getStatus());
        return t;
    }

    /** 删除分析板（级联删除其组件） */
    @Transactional(rollbackFor = Exception.class)
    public void deleteBoard(String id) {
        VisualBoard board = boardMapper.selectById(id);
        if (board == null) return;
        access.requireEdit(getDashboard(board.getDashboardId()), access.currentUserId());
        itemMapper.delete(new LambdaQueryWrapper<VisualDashboardItem>()
                .eq(VisualDashboardItem::getBoardId, id));
        boardMapper.deleteById(id);
    }

    /** 复制分析板（含其组件），返回新分析板ID */
    @Transactional(rollbackFor = Exception.class)
    public String duplicateBoard(String id) {
        VisualBoard source = boardMapper.selectById(id);
        if (source == null) {
            throw new BusinessException(ResultCode.NOT_FOUND, "分析板不存在: " + id);
        }
        access.requireEdit(getDashboard(source.getDashboardId()), access.currentUserId());
        VisualBoard copy = new VisualBoard();
        copy.setDashboardId(source.getDashboardId());
        copy.setBoardName(source.getBoardName() + "（副本）");
        copy.setSubtitle(source.getSubtitle());
        copy.setIcon(source.getIcon());
        copy.setBoardType(source.getBoardType());
        copy.setLayout(source.getLayout());
        copy.setRefreshInterval(source.getRefreshInterval());
        copy.setCollapse(0);
        copy.setLocked(source.getLocked());
        copy.setStatus(1);
        copy.setSortOrder(source.getSortOrder());
        boardMapper.insert(copy);

        List<VisualDashboardItem> items = itemMapper.selectList(new LambdaQueryWrapper<VisualDashboardItem>()
                .eq(VisualDashboardItem::getBoardId, id));
        for (VisualDashboardItem item : items) {
            item.setId(null);
            item.setCreateTime(null);
            item.setBoardId(copy.getId());
            itemMapper.insert(item);
        }
        return copy.getId();
    }

    // ==================== 数据执行 ====================

    /** 执行组件查询（可选传入分析板独立筛选 JSON，优先级高于全局筛选） */
    public QueryResult executeItem(String itemId, String filtersJson, String bizDate) {
        VisualDashboardItem item = requireItemForView(itemId);
        return executeItemInternal(item, filtersJson, bizDate);
    }

    private QueryResult executeItemInternal(VisualDashboardItem item, String filtersJson, String bizDate) {
        if (orders.supports(item)) {
            return orders.execute(item, bizDate);
        }
        if (StrUtil.isBlank(item.getDatasourceId()) || StrUtil.isBlank(item.getQuerySql())) {
            throw new BusinessException("组件未配置数据源或查询SQL");
        }
        String sql = item.getQuerySql();
        if (StrUtil.isNotBlank(filtersJson)) {
            sql = applyFilters(sql, filtersJson);
        }
        return executeOnDataSource(item.getDatasourceId(), sql);
    }

    private VisualDashboardItem requireItemForView(String itemId) {
        VisualDashboardItem item = requireItem(itemId);
        access.requireView(getDashboard(item.getDashboardId()), access.currentUserId());
        return item;
    }

    /**
     * 将分析板独立筛选配置包装进 SQL 的 WHERE 条件。
     * filtersJson 结构：{"timeRange":"30d","dateColumn":"order_date","conditions":[{"field":"category","op":"eq","value":"手机"}]}
     * 实现方式：SELECT * FROM (<原SQL>) t WHERE <条件>，字段名按白名单校验，值统一转义，防注入。
     */
    private String applyFilters(String sql, String filtersJson) {
        try {
            ObjectMapper mapper = new ObjectMapper();
            Map<String, Object> root = mapper.readValue(filtersJson, new TypeReference<Map<String, Object>>() {});
            List<String> where = new ArrayList<>();

            // 时间范围筛选（需配置日期列）
            String timeRange = root.get("timeRange") == null ? null : String.valueOf(root.get("timeRange"));
            String dateColumn = root.get("dateColumn") == null ? null : String.valueOf(root.get("dateColumn"));
            if (StrUtil.isNotBlank(timeRange) && StrUtil.isNotBlank(dateColumn) && !"all".equals(timeRange)) {
                String start = timeRangeStart(timeRange);
                if (start != null) {
                    where.add(safeColumn(dateColumn) + " >= '" + start + "'");
                }
            }

            // 条件筛选（eq/ne/gt/gte/lt/lte/contains/in）
            Object conds = root.get("conditions");
            if (conds instanceof List) {
                for (Object c : (List<?>) conds) {
                    if (!(c instanceof Map)) continue;
                    Map<?, ?> cond = (Map<?, ?>) c;
                    String field = cond.get("field") == null ? "" : String.valueOf(cond.get("field"));
                    String op = cond.get("op") == null ? "eq" : String.valueOf(cond.get("op"));
                    Object rawVal = cond.get("value");
                    if (StrUtil.isBlank(field) || rawVal == null) continue;
                    String column = safeColumn(field);
                    String value = String.valueOf(rawVal);
                    switch (op) {
                        case "ne":
                            where.add(column + " <> '" + escape(value) + "'");
                            break;
                        case "gt":
                            where.add(column + " > '" + escape(value) + "'");
                            break;
                        case "gte":
                            where.add(column + " >= '" + escape(value) + "'");
                            break;
                        case "lt":
                            where.add(column + " < '" + escape(value) + "'");
                            break;
                        case "lte":
                            where.add(column + " <= '" + escape(value) + "'");
                            break;
                        case "contains":
                            where.add(column + " LIKE '%" + escape(value) + "%'");
                            break;
                        case "in":
                            String[] items = value.split(",");
                            List<String> esc = new ArrayList<>();
                            for (String it : items) esc.add("'" + escape(it.trim()) + "'");
                            where.add(column + " IN (" + String.join(",", esc) + ")");
                            break;
                        default: // eq
                            where.add(column + " = '" + escape(value) + "'");
                    }
                }
            }

            if (where.isEmpty()) return sql;
            return "SELECT * FROM (" + sql + ") t WHERE " + String.join(" AND ", where);
        } catch (Exception e) {
            log.warn("应用分析板筛选失败，忽略筛选: {}", e.getMessage());
            return sql;
        }
    }

    /** 字段名白名单校验：仅允许字母数字下划线，防止注入 */
    private String safeColumn(String col) {
        return col.replaceAll("[^a-zA-Z0-9_\\u4e00-\\u9fa5]", "");
    }

    /** 单引号转义 */
    private String escape(String s) {
        return s == null ? "" : s.replace("'", "''");
    }

    /** 时间范围 → 起始日期字符串 yyyy-MM-dd */
    private String timeRangeStart(String timeRange) {
        LocalDate today = LocalDate.now();
        switch (timeRange) {
            case "today":
                return today.toString();
            case "yesterday":
                return today.minusDays(1).toString();
            case "7d":
                return today.minusDays(6).toString();
            case "30d":
                return today.minusDays(29).toString();
            case "month":
                return today.withDayOfMonth(1).toString();
            case "lastMonth":
                return today.minusMonths(1).withDayOfMonth(1).toString();
            case "year":
                return today.withDayOfMonth(1).withMonth(1).toString();
            default:
                return null;
        }
    }

    /** 即席分析查询（分析板）—— 含 SQL 审核 / 表权限 / 参数解析 / 行数上限 / 执行历史 */
    public AdhocExecuteResponse executeAdhoc(AdhocQueryRequest request) {
        if (StrUtil.isBlank(request.getDatasourceId())) {
            throw new BusinessException("数据源ID不能为空");
        }
        if (StrUtil.isBlank(request.getSql())) {
            throw new BusinessException("SQL 不能为空");
        }
        String userId = MetadataHolder.getUserId();

        // 1. SQL 审核（拦截 DDL / 危险操作 / 多语句注入）
        String sql = SqlAuditUtil.audit(request.getSql());
        // 2. 参数解析 ${param}
        sql = resolveParams(sql, request.getParams());

        // 3. 执行：审核、行/列权限改写、表权限校验统一由 PaaS 受控查询接口完成
        long start = System.currentTimeMillis();
        try {
            QueryResult data = biGateway.execute(request.getDatasourceId(), sql);
            long cost = System.currentTimeMillis() - start;
            if (data == null) data = new QueryResult();

            // 行数上限截断
            List<Map<String, Object>> rows = data.getRows();
            int original = rows == null ? 0 : rows.size();
            boolean truncated = false;
            if (rows != null && rows.size() > adhocMaxRows) {
                data.setRows(new ArrayList<>(rows.subList(0, adhocMaxRows)));
                truncated = true;
            }
            data.setRowCount(data.getRows() == null ? 0 : data.getRows().size());

            saveAdhocHistory(request, userId, sql, 1, cost, data.getRowCount(), null);
            AdhocExecuteResponse resp = new AdhocExecuteResponse();
            resp.setResult(data);
            resp.setTruncated(truncated);
            resp.setOriginalRowCount(truncated ? original : data.getRowCount());
            return resp;
        } catch (BusinessException be) {
            saveAdhocHistory(request, userId, sql, 0, System.currentTimeMillis() - start, 0, be.getMessage());
            throw be;
        } catch (Exception e) {
            long cost = System.currentTimeMillis() - start;
            saveAdhocHistory(request, userId, sql, 0, cost, 0, e.getMessage());
            throw new BusinessException("即席查询执行失败: " + e.getMessage());
        }
    }

    /** 解析 SQL 中的 ${param} 占位符：数字原样替换，其余加单引号转义；缺失参数直接报错 */
    private String resolveParams(String sql, Map<String, Object> params) {
        Pattern pattern = Pattern.compile("\\$\\{([a-zA-Z0-9_]+)}");
        Matcher matcher = pattern.matcher(sql);
        if (!matcher.find()) {
            // SQL 无占位符，直接返回
            return sql;
        }
        // SQL 含占位符：无论是否传参，都需校验并提供参数值，缺失即报错
        if (params == null) {
            params = Collections.emptyMap();
        }
        matcher.reset();
        StringBuffer sb = new StringBuffer();
        while (matcher.find()) {
            String key = matcher.group(1);
            if (!params.containsKey(key)) {
                throw new BusinessException("SQL 参数缺失: " + key);
            }
            Object val = params.get(key);
            matcher.appendReplacement(sb, Matcher.quoteReplacement(renderParamValue(val)));
        }
        matcher.appendTail(sb);
        return sb.toString();
    }

    private String renderParamValue(Object val) {
        if (val == null) {
            return "NULL";
        }
        String s = String.valueOf(val);
        if (s.matches("-?\\d+(\\.\\d+)?")) {
            return s; // 数字原样
        }
        return "'" + s.replace("'", "''") + "'"; // 字符串加引号
    }

    private void saveAdhocHistory(AdhocQueryRequest request, String userId, String sql,
                                   int status, long costMs, int rowCount, String error) {
        try {
            VisualAdhocHistory history = new VisualAdhocHistory();
            history.setAdhocId(request.getAdhocId());
            history.setUserId(userId);
            history.setDatasourceId(request.getDatasourceId());
            history.setSqlText(sql);
            history.setStatus(status);
            history.setCostMs(costMs);
            history.setRowCount(rowCount);
            history.setErrorMessage(error);
            adhocHistoryMapper.insert(history);
        } catch (Exception e) {
            log.warn("记录即席查询历史失败: {}", e.getMessage());
        }
    }

    /**
     * 组件下钻查询。
     * 优先使用组件配置的 drillSql（明细/次级聚合口径），否则回退到组件原查询SQL；
     * 将点击的维度列=值作为 WHERE 条件注入，再叠加分析板独立筛选。
     */
    public QueryResult drillItem(String itemId, DrillRequest request) {
        VisualDashboardItem item = requireItemForView(itemId);
        return drillItemInternal(item, request);
    }

    private QueryResult drillItemInternal(VisualDashboardItem item, DrillRequest request) {
        if (orders.supports(item)) {
            return orders.drill(request);
        }
        String column = request.getColumn();
        String value = request.getValue();
        String filtersJson = request.getFilters();
        if (StrUtil.isBlank(item.getDatasourceId()) || (StrUtil.isBlank(item.getQuerySql()) && StrUtil.isBlank(item.getDrillSql()))) {
            throw new BusinessException("组件未配置数据源或查询SQL");
        }
        String sql = StrUtil.isNotBlank(item.getDrillSql()) ? item.getDrillSql() : item.getQuerySql();
        sql = StrUtil.isBlank(sql) ? item.getQuerySql() : sql;
        List<String> where = new ArrayList<>();
        if (StrUtil.isNotBlank(column) && value != null) {
            where.add(safeColumn(column) + " = '" + escape(value) + "'");
        }
        if (StrUtil.isNotBlank(filtersJson)) {
            String wrapped = applyFilters(sql, filtersJson);
            // applyFilters 已注入条件，直接复用
            sql = wrapped;
        }
        if (!where.isEmpty()) {
            sql = "SELECT * FROM (" + sql + ") t WHERE " + String.join(" AND ", where);
        }
        return executeOnDataSource(item.getDatasourceId(), sql);
    }

    public String exportOrderDrill(String itemId, DrillRequest request) {
        VisualDashboardItem item = requireItemForView(itemId);
        if (!orders.supports(item)) {
            throw new BusinessException(ResultCode.NOT_FOUND, "该组件没有已发布的下钻结果");
        }
        return toCsv(orders.drill(request));
    }

    private VisualDashboardItem requireItem(String itemId) {
        VisualDashboardItem item = itemMapper.selectById(itemId);
        if (item == null) {
            throw new BusinessException(ResultCode.NOT_FOUND, "组件不存在: " + itemId);
        }
        return item;
    }

    private QueryResult executeOnDataSource(String datasourceId, String sql) {
        return biGateway.execute(datasourceId, sql);
    }

    // ==================== 即席查询收藏 ====================

    /** 保存（新增/更新）即席查询 */
    @Transactional(rollbackFor = Exception.class)
    public void saveAdhoc(AdhocSaveRequest request) {
        if (StrUtil.isBlank(request.getName())) {
            throw new BusinessException("查询名称不能为空");
        }
        if (StrUtil.isBlank(request.getDatasourceId())) {
            throw new BusinessException("数据源ID不能为空");
        }
        if (StrUtil.isBlank(request.getSql())) {
            throw new BusinessException("SQL 不能为空");
        }
        VisualAdhocQuery entity = new VisualAdhocQuery();
        entity.setName(request.getName());
        entity.setDatasourceId(request.getDatasourceId());
        entity.setSqlText(request.getSql());
        entity.setFolder(request.getFolder());
        try {
            entity.setParamsJson(request.getParams() == null ? null : objectMapper.writeValueAsString(request.getParams()));
        } catch (Exception e) {
            throw new BusinessException("参数序列化失败: " + e.getMessage());
        }
        String userId = access.currentUserId();
        if (StrUtil.isBlank(request.getId())) {
            entity.setCreateBy(userId);
            adhocQueryMapper.insert(entity);
        } else {
            VisualAdhocQuery existing = adhocQueryMapper.selectById(request.getId());
            if (existing == null) {
                throw new BusinessException(ResultCode.NOT_FOUND, "收藏查询不存在: " + request.getId());
            }
            if (StrUtil.isNotBlank(existing.getCreateBy()) && !existing.getCreateBy().equals(userId) && !access.isAdmin(userId)) {
                throw new BusinessException(ResultCode.FORBIDDEN, "无权修改他人的收藏查询");
            }
            entity.setId(request.getId());
            entity.setCreateBy(existing.getCreateBy());
            adhocQueryMapper.updateById(entity);
        }
    }

    /** 收藏查询分页（按当前用户隔离） */
    public PageResult<VisualAdhocQuery> adhocQueryPage(long current, long size, String keyword, String userId) {
        ensureSeedTemplates(userId);
        Page<VisualAdhocQuery> page = adhocQueryMapper.selectPage(new Page<>(current, size),
                new LambdaQueryWrapper<VisualAdhocQuery>()
                        .eq(StrUtil.isNotBlank(userId), VisualAdhocQuery::getCreateBy, userId)
                        .like(StrUtil.isNotBlank(keyword), VisualAdhocQuery::getName, keyword)
                        .orderByDesc(VisualAdhocQuery::getCreateTime));
        return PageResult.of(page.getCurrent(), page.getSize(), page.getTotal(), page.getRecords());
    }

    /**
     * 首次访问时为用户预置内置模板（种子模板），之后完全归属该用户、可增删改。
     * 仅当该用户当前没有任何模板记录时才注入，避免重复。
     */
    @Transactional(rollbackFor = Exception.class)
    public void ensureSeedTemplates(String userId) {
        if (StrUtil.isBlank(userId)) {
            return;
        }
        Long count = adhocQueryMapper.selectCount(
                new LambdaQueryWrapper<VisualAdhocQuery>().eq(VisualAdhocQuery::getCreateBy, userId));
        if (count != null && count > 0) {
            return;
        }
        for (SeedTemplate t : seedTemplates) {
            VisualAdhocQuery entity = new VisualAdhocQuery();
            entity.setName(t.name);
            entity.setDatasourceId(t.datasourceId);
            entity.setSqlText(t.sql);
            entity.setFolder("内置模板");
            entity.setCreateBy(userId);
            adhocQueryMapper.insert(entity);
        }
    }

    /** 内置种子模板（演示用，用户首次访问自动注入，可修改/删除） */
    private static final class SeedTemplate {
        final String name;
        final String datasourceId;
        final String sql;
        SeedTemplate(String name, String datasourceId, String sql) {
            this.name = name;
            this.datasourceId = datasourceId;
            this.sql = sql;
        }
    }

    private static final List<SeedTemplate> seedTemplates = Arrays.asList(
            new SeedTemplate("各省销售额 TOP10", null,
                    "SELECT province, SUM(amount) AS 销售额, SUM(qty) AS 销量, ROUND(SUM(profit)/SUM(amount)*100,2) AS 利润率\n" +
                    "FROM demo_fact_order\nGROUP BY province\nORDER BY 销售额 DESC\nLIMIT 10"),
            new SeedTemplate("按月销售趋势", null,
                    "SELECT DATE_FORMAT(order_date,'%Y-%m') AS 月份, SUM(amount) AS 销售额, SUM(profit) AS 利润\n" +
                    "FROM demo_fact_order\nGROUP BY DATE_FORMAT(order_date,'%Y-%m')\nORDER BY 月份"),
            new SeedTemplate("渠道×类目销售矩阵", null,
                    "SELECT c.channel AS 渠道, ca.category AS 类目, SUM(o.amount) AS 销售额\n" +
                    "FROM demo_fact_order o\nJOIN demo_dim_channel c ON o.channel_id = c.id\n" +
                    "JOIN demo_dim_category ca ON o.category_id = ca.id\nGROUP BY c.channel, ca.category\nORDER BY 渠道, 销售额 DESC"),
            new SeedTemplate("大区销售额占比", null,
                    "SELECT r.region AS 大区, SUM(o.amount) AS 销售额, COUNT(*) AS 订单数\n" +
                    "FROM demo_fact_order o\nJOIN demo_dim_region r ON o.region_id = r.id\nGROUP BY r.region\nORDER BY 销售额 DESC"),
            new SeedTemplate("高利润类目 TOP8", null,
                    "SELECT ca.category AS 类目, ROUND(AVG(o.profit),2) AS 平均利润, ROUND(AVG(o.profit)/AVG(o.amount)*100,2) AS 平均利润率\n" +
                    "FROM demo_fact_order o\nJOIN demo_dim_category ca ON o.category_id = ca.id\n" +
                    "GROUP BY ca.category\nORDER BY 平均利润 DESC\nLIMIT 8"),
            new SeedTemplate("近30天逐日订单(城市)", null,
                    "SELECT order_date AS 日期, city AS 城市, channel AS 渠道, category AS 类目, amount AS 金额, qty AS 数量, profit AS 利润\n" +
                    "FROM demo_daily_order\nORDER BY order_date DESC\nLIMIT 100"),
            new SeedTemplate("参数示例：指定月份销售额", null,
                    "SELECT province AS 省份, SUM(amount) AS 销售额\n" +
                    "FROM demo_fact_order\nWHERE DATE_FORMAT(order_date,'%Y-%m') = '${month}'\nGROUP BY province\nORDER BY 销售额 DESC"),
            new SeedTemplate("订单明细(含维度)", null,
                    "SELECT o.order_date AS 订单日期, o.province AS 省份, c.channel AS 渠道, ca.category AS 类目,\n" +
                    "       o.amount AS 金额, o.qty AS 数量, o.profit AS 利润\n" +
                    "FROM demo_fact_order o\nJOIN demo_dim_channel c ON o.channel_id = c.id\n" +
                    "JOIN demo_dim_category ca ON o.category_id = ca.id\nORDER BY o.order_date DESC\nLIMIT 100"));

    public VisualAdhocQuery getAdhocQuery(String id) {
        String userId = access.currentUserId();
        VisualAdhocQuery query = adhocQueryMapper.selectById(id);
        if (query == null) {
            throw new BusinessException(ResultCode.NOT_FOUND, "收藏查询不存在: " + id);
        }
        if (StrUtil.isNotBlank(query.getCreateBy()) && !query.getCreateBy().equals(userId) && !access.isAdmin(userId)) {
            throw new BusinessException(ResultCode.FORBIDDEN, "无权查看他人的收藏查询");
        }
        return query;
    }

    @Transactional(rollbackFor = Exception.class)
    public void deleteAdhocQuery(String id) {
        String userId = access.currentUserId();
        VisualAdhocQuery query = adhocQueryMapper.selectById(id);
        if (query == null) {
            throw new BusinessException(ResultCode.NOT_FOUND, "收藏查询不存在: " + id);
        }
        if (StrUtil.isNotBlank(query.getCreateBy()) && !query.getCreateBy().equals(userId) && !access.isAdmin(userId)) {
            throw new BusinessException(ResultCode.FORBIDDEN, "无权删除他人的收藏查询");
        }
        adhocQueryMapper.deleteById(id);
    }

    /** 收藏查询执行历史（分页） */
    public PageResult<VisualAdhocHistory> adhocHistoryPage(long current, long size, String userId) {
        Page<VisualAdhocHistory> page = adhocHistoryMapper.selectPage(new Page<>(current, size),
                new LambdaQueryWrapper<VisualAdhocHistory>()
                        .eq(StrUtil.isNotBlank(userId), VisualAdhocHistory::getUserId, userId)
                        .orderByDesc(VisualAdhocHistory::getCreateTime));
        return PageResult.of(page.getCurrent(), page.getSize(), page.getTotal(), page.getRecords());
    }

    /** 将即席查询存为仪表板组件，返回组件ID */
    @Transactional(rollbackFor = Exception.class)
    public String saveAdhocAsItem(SaveAsItemRequest request) {
        if (StrUtil.isBlank(request.getDashboardId())) {
            throw new BusinessException("目标仪表板ID不能为空");
        }
        access.requireEdit(getDashboard(request.getDashboardId()), access.currentUserId());
        if (StrUtil.isBlank(request.getTitle())) {
            throw new BusinessException("组件标题不能为空");
        }
        VisualDashboardItem item = new VisualDashboardItem();
        item.setDashboardId(request.getDashboardId());
        item.setTitle(request.getTitle());
        item.setChartType(StrUtil.isBlank(request.getChartType()) ? "TABLE" : request.getChartType());
        item.setDatasourceId(request.getDatasourceId());
        item.setQuerySql(request.getSql());
        item.setConfig(request.getConfig());
        item.setPosX(0);
        item.setPosY(0);
        item.setWidth(6);
        item.setHeight(4);
        itemMapper.insert(item);
        return item.getId();
    }

    // ==================== 草稿批量保存（原子事务） ====================

    @Transactional(rollbackFor = Exception.class)
    public DraftSaveResult saveDraft(String dashboardId, DraftSaveRequest req) {
        String userId = access.currentUserId();
        VisualDashboard dashboard = getDashboard(dashboardId);
        access.requireEdit(dashboard, userId);
        if (req == null) {
            throw new BusinessException("保存内容不能为空");
        }
        VisualDashboard update = new VisualDashboard();
        update.setId(dashboardId);
        if (StrUtil.isNotBlank(req.getName())) update.setName(req.getName().trim());
        if (req.getDescription() != null) update.setDescription(req.getDescription());
        if (req.getLayout() != null) update.setLayout(req.getLayout());
        if (req.getRefreshInterval() != null) update.setRefreshInterval(req.getRefreshInterval());
        if (StrUtil.isNotBlank(req.getProjectId()) && !req.getProjectId().equals(dashboard.getProjectId())) {
            access.requireManage(dashboard, userId);
            requireProjectMember(userId, req.getProjectId());
            update.setProjectId(req.getProjectId());
        }
        dashboardMapper.updateById(update);

        DraftSaveResult result = new DraftSaveResult();
        if (req.getRemovedItemIds() != null) {
            for (String rid : req.getRemovedItemIds()) {
                if (StrUtil.isBlank(rid)) continue;
                VisualDashboardItem existing = itemMapper.selectById(rid);
                if (existing != null && dashboardId.equals(existing.getDashboardId())) {
                    itemMapper.deleteById(rid);
                }
            }
        }
        if (req.getRemovedBoardIds() != null) {
            for (String rid : req.getRemovedBoardIds()) {
                if (StrUtil.isBlank(rid)) continue;
                VisualBoard existing = boardMapper.selectById(rid);
                if (existing != null && dashboardId.equals(existing.getDashboardId())) {
                    itemMapper.delete(new LambdaQueryWrapper<VisualDashboardItem>().eq(VisualDashboardItem::getBoardId, rid));
                    boardMapper.deleteById(rid);
                }
            }
        }
        if (req.getBoards() != null) {
            for (VisualBoard b : req.getBoards()) {
                if (b == null) continue;
                String clientId = b.getId();
                VisualBoard existing = StrUtil.isNotBlank(clientId) ? boardMapper.selectById(clientId) : null;
                if (existing != null && !dashboardId.equals(existing.getDashboardId())) {
                    throw new BusinessException(ResultCode.FORBIDDEN, "分析板不属于该看板");
                }
                if (existing != null) {
                    VisualBoard t = copyBoardFields(b, existing.getId(), dashboardId);
                    if (StrUtil.isBlank(t.getBoardName())) t.setBoardName(existing.getBoardName());
                    boardMapper.updateById(t);
                } else {
                    VisualBoard t = copyBoardFields(b, null, dashboardId);
                    if (StrUtil.isBlank(t.getBoardName())) t.setBoardName("新标签页");
                    if (t.getStatus() == null) t.setStatus(1);
                    if (t.getCollapse() == null) t.setCollapse(0);
                    if (t.getLocked() == null) t.setLocked(0);
                    if (t.getRefreshInterval() == null) t.setRefreshInterval(60);
                    if (t.getSortOrder() == null) t.setSortOrder(0);
                    boardMapper.insert(t);
                    if (StrUtil.isNotBlank(clientId)) result.getBoardIdMap().put(clientId, t.getId());
                }
            }
        }
        if (req.getItems() != null) {
            for (VisualDashboardItem it : req.getItems()) {
                if (it == null) continue;
                String clientId = it.getId();
                if (StrUtil.isNotBlank(it.getBoardId())) {
                    String mapped = result.getBoardIdMap().getOrDefault(it.getBoardId(), it.getBoardId());
                    it.setBoardId(mapped);
                    VisualBoard b = boardMapper.selectById(mapped);
                    if (b == null || !dashboardId.equals(b.getDashboardId())) {
                        throw new BusinessException("分析板不属于该看板: " + mapped);
                    }
                }
                VisualDashboardItem existing = StrUtil.isNotBlank(clientId) ? itemMapper.selectById(clientId) : null;
                if (existing != null) {
                    if (!dashboardId.equals(existing.getDashboardId())) {
                        throw new BusinessException(ResultCode.FORBIDDEN, "组件不属于该看板");
                    }
                    VisualDashboardItem t = copyItemFields(it, existing.getId(), dashboardId);
                    if (StrUtil.isBlank(t.getChartType())) t.setChartType(existing.getChartType());
                    itemMapper.updateById(t);
                } else {
                    VisualDashboardItem t = copyItemFields(it, null, dashboardId);
                    if (StrUtil.isBlank(t.getChartType())) t.setChartType("TABLE");
                    itemMapper.insert(t);
                    if (StrUtil.isNotBlank(clientId)) result.getItemIdMap().put(clientId, t.getId());
                }
            }
        }
        result.setBoards(boardMapper.selectList(new LambdaQueryWrapper<VisualBoard>()
                .eq(VisualBoard::getDashboardId, dashboardId)
                .orderByAsc(VisualBoard::getSortOrder)));
        result.setItems(itemMapper.selectList(new LambdaQueryWrapper<VisualDashboardItem>()
                .eq(VisualDashboardItem::getDashboardId, dashboardId)
                .orderByAsc(VisualDashboardItem::getPosY)
                .orderByAsc(VisualDashboardItem::getPosX)));
        return result;
    }

    // ==================== 受控分享（只读发布快照） ====================

    @Transactional(rollbackFor = Exception.class)
    public ShareDto createShare(ShareCreateRequest req) {
        String userId = access.currentUserId();
        if (req == null || StrUtil.isBlank(req.getDashboardId())) {
            throw new BusinessException("看板ID不能为空");
        }
        VisualDashboard dashboard = getDashboard(req.getDashboardId());
        access.requireManage(dashboard, userId);
        if (!Integer.valueOf(2).equals(dashboard.getStatus())) {
            throw new BusinessException("请先发布上线后再创建分享链接");
        }
        VisualDashboardShare share = new VisualDashboardShare();
        share.setDashboardId(dashboard.getId());
        share.setToken((UUID.randomUUID().toString().replace("-", "")
                + UUID.randomUUID().toString().replace("-", "")).substring(0, 48));
        if (StrUtil.isNotBlank(req.getPassword())) {
            String pwd = req.getPassword().trim();
            if (pwd.length() > 32) {
                throw new BusinessException("提取码长度不能超过 32 位");
            }
            share.setPasswordHash(sha256("visual-share:" + pwd));
        }
        if (req.getExpireDays() != null && req.getExpireDays() > 0) {
            share.setExpireAt(LocalDateTime.now().plusDays(Math.min(req.getExpireDays(), 3650)));
        }
        share.setRevoked(0);
        share.setCreateBy(userId);
        shareMapper.insert(share);
        return toShareDto(share);
    }

    public List<ShareDto> listShares(String dashboardId) {
        access.requireManage(getDashboard(dashboardId), access.currentUserId());
        List<VisualDashboardShare> list = shareMapper.selectList(new LambdaQueryWrapper<VisualDashboardShare>()
                .eq(VisualDashboardShare::getDashboardId, dashboardId)
                .orderByDesc(VisualDashboardShare::getCreateTime));
        List<ShareDto> result = new ArrayList<>();
        for (VisualDashboardShare s : list) result.add(toShareDto(s));
        return result;
    }

    @Transactional(rollbackFor = Exception.class)
    public void revokeShare(String shareId) {
        String userId = access.currentUserId();
        VisualDashboardShare share = shareMapper.selectById(shareId);
        if (share == null) {
            throw new BusinessException(ResultCode.NOT_FOUND, "分享链接不存在: " + shareId);
        }
        access.requireManage(getDashboard(share.getDashboardId()), userId);
        share.setRevoked(1);
        shareMapper.updateById(share);
    }

    public ShareMetaDto shareMeta(String token) {
        access.currentUserId();
        ShareMetaDto meta = new ShareMetaDto();
        VisualDashboardShare share = findShareByToken(token);
        if (share == null) {
            meta.setValid(false);
            meta.setReason("分享链接不存在或已被删除");
            return meta;
        }
        if (Integer.valueOf(1).equals(share.getRevoked())) {
            meta.setValid(false);
            meta.setReason("分享链接已取消");
            return meta;
        }
        if (share.getExpireAt() != null && share.getExpireAt().isBefore(LocalDateTime.now())) {
            meta.setValid(false);
            meta.setReason("分享链接已过期");
            return meta;
        }
        VisualDashboard dashboard;
        try {
            dashboard = getDashboard(share.getDashboardId());
        } catch (BusinessException e) {
            meta.setValid(false);
            meta.setReason("看板不存在或已删除");
            return meta;
        }
        meta.setDashboardName(dashboard.getName());
        meta.setHasPassword(StrUtil.isNotBlank(share.getPasswordHash()));
        meta.setExpireAt(share.getExpireAt());
        meta.setCreatorName(usernameOf(share.getCreateBy()));
        VisualDashboardVersion latest = latestVersion(dashboard.getId());
        meta.setPublishedVersion(latest == null ? dashboard.getVersion() : latest.getVersion());
        if (!Integer.valueOf(2).equals(dashboard.getStatus())) {
            meta.setValid(false);
            meta.setReason("看板已下线或尚未发布");
            return meta;
        }
        meta.setValid(true);
        return meta;
    }

    public DashboardViewDto shareView(String token, String password) {
        access.currentUserId();
        VisualDashboardShare share = verifyShare(token, password);
        VisualDashboard dashboard = getDashboard(share.getDashboardId());
        DashboardViewDto dto = new DashboardViewDto();
        dto.setShared(true);
        VisualDashboardVersion latest = latestVersion(dashboard.getId());
        dto.setLatestVersion(latest == null ? null : latest.getVersion());
        if (latest != null) {
            applySnapshot(dto, dashboard, latest, "PUBLISHED");
        } else {
            // 兼容上线但无快照的存量看板：分享只读展示实时配置
            dto.setViewMode("LEGACY");
            dto.setDashboard(dashboard);
            dto.setBoards(boardMapper.selectList(new LambdaQueryWrapper<VisualBoard>()
                    .eq(VisualBoard::getDashboardId, dashboard.getId()).orderByAsc(VisualBoard::getSortOrder)));
            dto.setPages(pageMapper.selectList(new LambdaQueryWrapper<VisualDashboardPage>()
                    .eq(VisualDashboardPage::getDashboardId, dashboard.getId()).orderByAsc(VisualDashboardPage::getSortOrder)));
            dto.setItems(itemMapper.selectList(new LambdaQueryWrapper<VisualDashboardItem>()
                    .eq(VisualDashboardItem::getDashboardId, dashboard.getId())
                    .orderByAsc(VisualDashboardItem::getPosY).orderByAsc(VisualDashboardItem::getPosX)));
            dto.setPublishedVersion(dashboard.getVersion());
        }
        decorateViewDashboard(dto, false, false);
        return dto;
    }

    public QueryResult executeShareItem(String token, String password, String itemId, String filtersJson, String bizDate) {
        access.currentUserId();
        VisualDashboardShare share = verifyShare(token, password);
        VisualDashboardItem item = requireShareItem(share, itemId);
        return executeItemInternal(item, filtersJson, bizDate);
    }

    public QueryResult drillShareItem(String token, String password, String itemId, DrillRequest request) {
        access.currentUserId();
        VisualDashboardShare share = verifyShare(token, password);
        VisualDashboardItem item = requireShareItem(share, itemId);
        return drillItemInternal(item, request);
    }

    public String exportShareOrderDrill(String token, String password, String itemId, DrillRequest request) {
        access.currentUserId();
        VisualDashboardShare share = verifyShare(token, password);
        VisualDashboardItem item = requireShareItem(share, itemId);
        if (!orders.supports(item)) {
            throw new BusinessException(ResultCode.NOT_FOUND, "该组件没有已发布的下钻结果");
        }
        return toCsv(orders.drill(request));
    }

    private VisualDashboardItem requireShareItem(VisualDashboardShare share, String itemId) {
        VisualDashboardItem item = requireItem(itemId);
        if (!share.getDashboardId().equals(item.getDashboardId())) {
            throw new BusinessException(ResultCode.NOT_FOUND, "组件不存在: " + itemId);
        }
        return item;
    }

    private VisualDashboardShare findShareByToken(String token) {
        if (StrUtil.isBlank(token)) return null;
        return shareMapper.selectOne(new LambdaQueryWrapper<VisualDashboardShare>()
                .eq(VisualDashboardShare::getToken, token)
                .last("LIMIT 1"));
    }

    private VisualDashboardVersion latestVersion(String dashboardId) {
        return versionMapper.selectOne(new LambdaQueryWrapper<VisualDashboardVersion>()
                .eq(VisualDashboardVersion::getDashboardId, dashboardId)
                .orderByDesc(VisualDashboardVersion::getVersion)
                .last("LIMIT 1"));
    }

    private VisualDashboardShare verifyShare(String token, String password) {
        VisualDashboardShare share = findShareByToken(token);
        if (share == null || Integer.valueOf(1).equals(share.getRevoked())) {
            throw new BusinessException(ResultCode.NOT_FOUND, "分享链接不存在或已取消");
        }
        if (share.getExpireAt() != null && share.getExpireAt().isBefore(LocalDateTime.now())) {
            throw new BusinessException(ResultCode.FORBIDDEN, "分享链接已过期");
        }
        VisualDashboard dashboard = getDashboard(share.getDashboardId());
        if (!Integer.valueOf(2).equals(dashboard.getStatus())) {
            throw new BusinessException(ResultCode.FORBIDDEN, "看板已下线或尚未发布");
        }
        if (StrUtil.isNotBlank(share.getPasswordHash())) {
            if (StrUtil.isBlank(password)) {
                throw new BusinessException(ResultCode.FORBIDDEN, "请输入提取码");
            }
            if (!share.getPasswordHash().equals(sha256("visual-share:" + password.trim()))) {
                throw new BusinessException(ResultCode.FORBIDDEN, "提取码错误");
            }
        }
        return share;
    }

    private ShareDto toShareDto(VisualDashboardShare share) {
        ShareDto dto = new ShareDto();
        dto.setId(share.getId());
        dto.setDashboardId(share.getDashboardId());
        dto.setToken(share.getToken());
        dto.setHasPassword(StrUtil.isNotBlank(share.getPasswordHash()));
        dto.setExpireAt(share.getExpireAt());
        dto.setRevoked(Integer.valueOf(1).equals(share.getRevoked()));
        dto.setCreateBy(share.getCreateBy());
        dto.setCreatorName(usernameOf(share.getCreateBy()));
        dto.setCreateTime(share.getCreateTime());
        return dto;
    }

    private String usernameOf(String userId) {
        if (StrUtil.isBlank(userId)) return "-";
        try {
            List<String> names = jdbc.queryForList("SELECT username FROM sys_user WHERE id = ?", String.class, userId);
            return names.isEmpty() ? userId : names.get(0);
        } catch (RuntimeException e) {
            return userId;
        }
    }

    private static String sha256(String text) {
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            return HexFormat.of().formatHex(md.digest(text.getBytes(StandardCharsets.UTF_8)));
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    /** 查询结果转 CSV（含 UTF-8 BOM，避免 Excel 中文乱码） */
    public String toCsv(QueryResult result) {
        StringBuilder sb = new StringBuilder("﻿");
        if (result.getColumns() != null) {
            sb.append(result.getColumns().stream()
                    .map(ColumnInfo::getColumnName)
                    .map(this::csvEscape)
                    .collect(java.util.stream.Collectors.joining(",")));
            sb.append("\r\n");
        }
        if (result.getRows() != null) {
            for (Map<String, Object> row : result.getRows()) {
                sb.append(result.getColumns().stream()
                        .map(c -> String.valueOf(row.get(c.getColumnName())))
                        .map(this::csvEscape)
                        .collect(java.util.stream.Collectors.joining(",")));
                sb.append("\r\n");
            }
        }
        return sb.toString();
    }

    private String csvEscape(String value) {
        String v = value == null ? "" : value;
        if (v.contains(",") || v.contains("\"") || v.contains("\n")) {
            return "\"" + v.replace("\"", "\"\"") + "\"";
        }
        return v;
    }
}
