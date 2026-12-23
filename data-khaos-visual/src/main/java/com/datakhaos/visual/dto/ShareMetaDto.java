package com.datakhaos.visual.dto;

import lombok.Data;

import java.io.Serializable;
import java.time.LocalDateTime;

/**
 * 分享链接元信息（打开分享页时校验有效性并判断是否需要提取码）。
 */
@Data
public class ShareMetaDto implements Serializable {

    private static final long serialVersionUID = 1L;

    private boolean valid;

    private String reason;

    private String dashboardName;

    private boolean hasPassword;

    private LocalDateTime expireAt;

    private String creatorName;

    private Integer publishedVersion;
}