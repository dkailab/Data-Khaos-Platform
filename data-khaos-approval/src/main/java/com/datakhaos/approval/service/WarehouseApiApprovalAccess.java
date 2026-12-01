package com.datakhaos.approval.service;

import com.datakhaos.approval.entity.AppApply;
import com.datakhaos.approval.mapper.AppApplyMapper;
import com.datakhaos.common.exception.BusinessException;
import com.datakhaos.common.model.ResultCode;
import com.datakhaos.common.security.JwtUtil;
import com.datakhaos.permission.api.service.PermissionApiClient;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpHeaders;
import org.springframework.stereotype.Component;

import java.util.Date;
import java.util.Objects;

@Component
class WarehouseApiApprovalAccess {
    private static final String APPLY = "approval:apply";
    private static final String APPROVE = "approval:approve";

    private final AppApplyMapper applications;
    private final PermissionApiClient permissions;
    private final HttpServletRequest request;
    private final String secret;

    WarehouseApiApprovalAccess(AppApplyMapper applications, PermissionApiClient permissions,
                               HttpServletRequest request, @Value("${data-khaos.jwt.secret}") String secret) {
        this.applications = applications;
        this.permissions = permissions;
        this.request = request;
        this.secret = secret;
    }

    void requireApplicant(AppApply apply, String actor) {
        requireAuthenticated(actor);
        requireCapability(project(apply), actor, APPLY);
        requireCurrentDraft(apply);
    }

    void requireApprover(AppApply apply, String actor) {
        requireAuthenticated(actor);
        requireDifferentApplicant(apply, actor);
        requireCapability(project(apply), actor, APPROVE);
    }

    void requireTransferTarget(AppApply apply, String recipient) {
        requireDifferentApplicant(apply, recipient);
        requireCapability(project(apply), recipient, APPROVE);
    }

    void requireCurrentDraft(AppApply apply) {
        Integer revision = apply.getTargetRevision();
        if (revision == null || revision < 1) {
            throw new BusinessException(ResultCode.VALIDATE_FAILED, "数仓 API 审批需要填写草稿修订号");
        }
        if (!Objects.equals(revision, applications.warehouseDraftRevision(apply.getTargetId()))) {
            throw new BusinessException(ResultCode.VALIDATE_FAILED, "数仓 API 草稿已变化，请按当前修订号重新申请");
        }
    }

    boolean isAuthorizedDecision(AppApply apply, String approverId) {
        return approverId != null && !approverId.equals(apply.getApplicantId())
                && hasCapability(project(apply), approverId, APPROVE);
    }

    void requireAuthenticated(String actor) {
        String authorization = request.getHeader(HttpHeaders.AUTHORIZATION);
        if (authorization == null || !authorization.startsWith("Bearer ")) {
            throw new BusinessException(ResultCode.UNAUTHORIZED);
        }
        String token = authorization.substring("Bearer ".length());
        Date expiry = JwtUtil.getExpiresAt(token);
        if (actor == null || !JwtUtil.verify(token, secret) || expiry == null || !expiry.after(new Date())
                || !actor.equals(JwtUtil.getUid(token, secret))) {
            throw new BusinessException(ResultCode.UNAUTHORIZED);
        }
    }

    private void requireDifferentApplicant(AppApply apply, String actor) {
        if (Objects.equals(actor, apply.getApplicantId())) {
            throw new BusinessException(ResultCode.FORBIDDEN, "申请人不能审批自己的数仓 API 版本");
        }
    }

    private String project(AppApply apply) {
        String project = applications.warehouseProject(apply.getTargetId());
        if (project == null) {
            throw new BusinessException(ResultCode.NOT_FOUND, "数仓 API 版本不存在或不可访问");
        }
        return project;
    }

    private void requireCapability(String project, String actor, String capability) {
        if (!hasCapability(project, actor, capability)) {
            throw new BusinessException(ResultCode.FORBIDDEN, "当前账号缺少目标项目的数仓 API 审批权限");
        }
    }

    private boolean hasCapability(String project, String actor, String capability) {
        var permission = permissions.getUserPermission(actor);
        if (!actor.equals(permission.getUserId())) {
            throw new BusinessException(ResultCode.SYSTEM_ERROR, "项目权限暂不可用，请重试");
        }
        return Boolean.TRUE.equals(permission.getActive()) && permission.getProjectGroups() != null
                && permission.getProjectGroups().stream().anyMatch(group ->
                        project.equals(group.getId()) && group.getCapabilityFlags() != null
                                && group.getCapabilityFlags().contains(capability));
    }
}
