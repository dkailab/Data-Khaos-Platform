package com.datakhaos.workflow.service;

import com.datakhaos.common.exception.BusinessException;
import com.datakhaos.common.model.R;
import com.datakhaos.common.model.ResultCode;
import com.datakhaos.common.security.MetadataHolder;
import com.datakhaos.permission.api.model.ProjectWorkspaceDto;
import com.datakhaos.workflow.entity.WorkflowDef;
import com.datakhaos.workflow.entity.WorkflowRun;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.core.ParameterizedTypeReference;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestTemplate;

import java.util.List;
import java.util.Objects;

/** Permission validates the bearer token and resolves the role in the workflow's project. */
@Component
public class WorkflowProjectAccess {
    private static final String PROJECT_GROUP = "http://data-khaos-permission/api/permission/project-group";
    private static final String WORKSPACE = PROJECT_GROUP + "/{projectId}/workspace";
    private static final String PROJECT_HEADER = "X-Project-Group-Id";
    private static final String DEVELOP = "task:develop";

    private final RestTemplate http;
    private final ObjectProvider<HttpServletRequest> requests;

    public WorkflowProjectAccess(@Qualifier("orchestrationRestTemplate") RestTemplate http,
                                 ObjectProvider<HttpServletRequest> requests) {
        this.http = http;
        this.requests = requests;
    }

    public void requireAction(String projectId, String capability) {
        if (projectId == null || projectId.isBlank()) {
            return;
        }
        HttpServletRequest request = requests.getIfAvailable();
        String authorization = authorization(request);
        if (authorization == null) {
            // 内部系统调用（调度触发实时作业）没有用户 JWT，以超级管理员身份直连；
            // 网关进来的请求始终携带 Authorization，仍走完整项目权限校验。
            if (MetadataHolder.isSuperAdmin()) {
                return;
            }
            throw new BusinessException(ResultCode.UNAUTHORIZED);
        }
        String selected = request.getHeader(PROJECT_HEADER);
        if (selected != null && !projectId.equals(selected)) {
            throw new BusinessException(ResultCode.NOT_FOUND, "工作流不属于当前项目");
        }

        ProjectWorkspaceDto workspace = lookup(WORKSPACE, authorization,
                new ParameterizedTypeReference<R<ProjectWorkspaceDto>>() {}, projectId).getData();
        if (workspace == null || !Objects.equals(projectId, workspace.projectGroupId())
                || workspace.capabilities() == null) {
            throw unavailable();
        }
        if (!workspace.capabilities().contains(capability)) {
            throw new BusinessException(ResultCode.FORBIDDEN, "当前角色缺少该项目的工作流操作权限");
        }
    }

    public void requireRunAccess(WorkflowDef definition, WorkflowRun run) {
        String currentProject = definition.getProjectId();
        String runProject = run.getProjectGroupId();
        requireAction(currentProject, DEVELOP);
        if (runProject != null && !runProject.isBlank() && !Objects.equals(currentProject, runProject)) {
            requireAction(runProject, DEVELOP);
        }
    }

    public RunPageScope runPageScope() {
        HttpServletRequest request = requests.getIfAvailable();
        String authorization = authorization(request);
        if (authorization == null) {
            if (MetadataHolder.isSystemCaller()) {
                return new RunPageScope(true, List.of(), false);
            }
            throw new BusinessException(ResultCode.UNAUTHORIZED);
        }
        String selected = request.getHeader(PROJECT_HEADER);
        if (selected != null) {
            if (selected.isBlank()) {
                throw new BusinessException(ResultCode.VALIDATE_FAILED, "项目标识不能为空");
            }
            requireAction(selected, DEVELOP);
            return new RunPageScope(false, List.of(selected), false);
        }
        List<ProjectWorkspaceDto> workspaces = lookup(PROJECT_GROUP + "/me", authorization,
                new ParameterizedTypeReference<R<List<ProjectWorkspaceDto>>>() {}).getData();
        if (workspaces == null) {
            throw unavailable();
        }
        List<String> projects = workspaces.stream()
                .filter(workspace -> workspace != null && workspace.projectGroupId() != null
                        && !workspace.projectGroupId().isBlank() && workspace.capabilities() != null
                        && workspace.capabilities().contains(DEVELOP))
                .map(ProjectWorkspaceDto::projectGroupId).distinct().toList();
        return new RunPageScope(false, projects, true);
    }

    private String authorization(HttpServletRequest request) {
        String value = request == null ? null : request.getHeader(HttpHeaders.AUTHORIZATION);
        return value == null || value.isBlank() ? null : value;
    }

    private <T> R<T> lookup(String url, String authorization, ParameterizedTypeReference<R<T>> type,
                            Object... pathVariables) {
        HttpHeaders headers = new HttpHeaders();
        headers.set(HttpHeaders.AUTHORIZATION, authorization);
        R<T> response;
        try {
            response = http.exchange(url, HttpMethod.GET, new HttpEntity<Void>(headers), type, pathVariables).getBody();
        } catch (RestClientException e) {
            throw unavailable();
        }
        if (response == null) {
            throw unavailable();
        }
        if (response.getCode() == ResultCode.UNAUTHORIZED.getCode()) {
            throw new BusinessException(ResultCode.UNAUTHORIZED);
        }
        if (response.getCode() == ResultCode.NOT_FOUND.getCode() || response.getCode() == ResultCode.FORBIDDEN.getCode()) {
            throw new BusinessException(ResultCode.NOT_FOUND, "工作流不存在或不可访问");
        }
        if (response.getCode() != 0) {
            throw unavailable();
        }
        return response;
    }

    public record RunPageScope(boolean internal, List<String> projects, boolean includeLegacy) {}

    private BusinessException unavailable() {
        return new BusinessException(ResultCode.SYSTEM_ERROR, "项目权限暂不可用，请重试");
    }
}
