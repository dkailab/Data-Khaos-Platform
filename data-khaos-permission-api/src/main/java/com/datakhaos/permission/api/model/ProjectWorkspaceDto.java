package com.datakhaos.permission.api.model;

import java.util.List;

public record ProjectWorkspaceDto(String projectGroupId, String name, boolean primary,
                                  String roleCode, List<String> capabilities) {

    /** 平台管理员的角色标识：不依赖项目内成员角色，能力位取全部启用角色的并集 */
    public static final String PLATFORM_ADMIN_ROLE = "SUPER_ADMIN";

    public static ProjectWorkspaceDto of(ProjectGroupDto group) {
        return new ProjectWorkspaceDto(group.getId(), group.getProjectName(), Boolean.TRUE.equals(group.getPrimary()),
                group.getRoleCode(), List.copyOf(group.getCapabilityFlags()));
    }

    /** 平台管理员视角：项目名称取自项目组，能力位为全量能力 */
    public static ProjectWorkspaceDto platformAdmin(String projectGroupId, String name, boolean primary,
                                                    List<String> capabilities) {
        return new ProjectWorkspaceDto(projectGroupId, name, primary, PLATFORM_ADMIN_ROLE, List.copyOf(capabilities));
    }
}
