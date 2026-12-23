package com.datakhaos.visual.dto;

import lombok.Data;

import java.io.Serializable;
import java.time.LocalDateTime;

/**
 * 看板分享链接视图（管理端）。
 */
@Data
public class ShareDto implements Serializable {

    private static final long serialVersionUID = 1L;

    private String id;

    private String dashboardId;

    private String token;

    private boolean hasPassword;

    private LocalDateTime expireAt;

    private boolean revoked;

    private String createBy;

    private String creatorName;

    private LocalDateTime createTime;
}