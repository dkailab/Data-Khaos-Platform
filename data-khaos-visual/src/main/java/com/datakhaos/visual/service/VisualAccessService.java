package com.datakhaos.visual.service;

import cn.hutool.core.util.StrUtil;
import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.datakhaos.common.constant.CommonConstants;
import com.datakhaos.common.exception.BusinessException;
import com.datakhaos.common.model.ResultCode;
import com.datakhaos.common.security.MetadataHolder;
import com.datakhaos.permission.api.model.ProjectGroupDto;
import com.datakhaos.permission.api.model.UserPermissionDto;
import com.datakhaos.permission.api.service.PermissionApiClient;
import com.datakhaos.visual.entity.VisualDashboard;
import com.datakhaos.visual.entity.VisualDashboardCollaborator;
import com.datakhaos.visual.entity.VisualDataset;
import com.datakhaos.visual.mapper.VisualDashboardCollaboratorMapper;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;

import java.util.Collections;
import java.util.List;

/**
 * BI 资源访问控制：统一判定看板（所有者 / 平台管理员 / 协作成员 / 项目组成员）
 * 与数据集（平台管理员 / 所有者）的查看、编辑、管理权限。
 */
@Service
@RequiredArgsConstructor
public class VisualAccessService {

    private final VisualDashboardCollaboratorMapper collaboratorMapper;
    private final PermissionApiClient permissions;

    /** 当前请求必须已登录（网关已验签，这里做兜底）。 */
    public String currentUserId() {
        String userId = MetadataHolder.getUserId();
        if (StrUtil.isBlank(userId)) {
            throw new BusinessException(ResultCode.UNAUTHORIZED);
        }
        return userId;
    }

    public UserPermissionDto permissionOf(String userId) {
        if (StrUtil.isBlank(userId)) return new UserPermissionDto();
        try {
            UserPermissionDto p = permissions.getUserPermission(userId);
            return p == null ? new UserPermissionDto() : p;
        } catch (RuntimeException e) {
            // 权限服务不可用时按最小权限处理
            return new UserPermissionDto();
        }
    }

    public boolean isAdmin(String userId) {
        if (StrUtil.isBlank(userId)) return false;
        if (MetadataHolder.isSuperAdmin()) return true;
        if (CommonConstants.DEFAULT_ADMIN_ID.equals(userId)) return true;
        List<String> roles = permissionOf(userId).getRoles();
        return roles != null && roles.contains(CommonConstants.SUPER_ADMIN);
    }

    public List<String> projectGroupIds(String userId) {
        if (StrUtil.isBlank(userId)) return Collections.emptyList();
        List<ProjectGroupDto> groups = permissionOf(userId).getProjectGroups();
        if (groups == null) return Collections.emptyList();
        return groups.stream().map(ProjectGroupDto::getId).filter(StrUtil::isNotBlank).toList();
    }

    public String collaboratorRole(String dashboardId, String userId) {
        if (StrUtil.isBlank(dashboardId) || StrUtil.isBlank(userId)) return null;
        VisualDashboardCollaborator c = collaboratorMapper.selectOne(new LambdaQueryWrapper<VisualDashboardCollaborator>()
                .eq(VisualDashboardCollaborator::getDashboardId, dashboardId)
                .eq(VisualDashboardCollaborator::getUserId, userId)
                .last("LIMIT 1"));
        if (c == null) return null;
        return StrUtil.isBlank(c.getRole()) ? "VIEWER" : c.getRole().toUpperCase();
    }

    public boolean isOwner(VisualDashboard dashboard, String userId) {
        return dashboard != null && StrUtil.isNotBlank(userId) && userId.equals(dashboard.getCreateBy());
    }

    public boolean canView(VisualDashboard dashboard, String userId) {
        if (dashboard == null || StrUtil.isBlank(userId)) return false;
        if (isAdmin(userId) || isOwner(dashboard, userId)) return true;
        if (collaboratorRole(dashboard.getId(), userId) != null) return true;
        return StrUtil.isNotBlank(dashboard.getProjectId()) && projectGroupIds(userId).contains(dashboard.getProjectId());
    }

    public boolean canEdit(VisualDashboard dashboard, String userId) {
        if (dashboard == null || StrUtil.isBlank(userId)) return false;
        if (isAdmin(userId) || isOwner(dashboard, userId)) return true;
        return "EDITOR".equals(collaboratorRole(dashboard.getId(), userId));
    }

    public boolean canManage(VisualDashboard dashboard, String userId) {
        if (dashboard == null || StrUtil.isBlank(userId)) return false;
        return isAdmin(userId) || isOwner(dashboard, userId);
    }

    public void requireView(VisualDashboard dashboard, String userId) {
        if (!canView(dashboard, userId)) {
            throw new BusinessException(ResultCode.FORBIDDEN, "没有查看该看板的权限");
        }
    }

    public void requireEdit(VisualDashboard dashboard, String userId) {
        if (!canEdit(dashboard, userId)) {
            throw new BusinessException(ResultCode.FORBIDDEN, "没有编辑该看板的权限");
        }
    }

    public void requireManage(VisualDashboard dashboard, String userId) {
        if (!canManage(dashboard, userId)) {
            throw new BusinessException(ResultCode.FORBIDDEN, "只有看板所有者或管理员可以执行该操作");
        }
    }

    /** 数据集管理权限：管理员或数据集所有者（ownerId 为空的历史数据集仅管理员可管理）。 */
    public boolean canManageDataset(VisualDataset dataset, String userId) {
        if (dataset == null || StrUtil.isBlank(userId)) return false;
        if (isAdmin(userId)) return true;
        return StrUtil.isNotBlank(dataset.getOwnerId()) && dataset.getOwnerId().equals(userId);
    }

    public void requireDatasetManage(VisualDataset dataset, String userId) {
        if (!canManageDataset(dataset, userId)) {
            throw new BusinessException(ResultCode.FORBIDDEN, "只有数据集所有者或管理员可以操作该数据集");
        }
    }
}