package com.datakhaos.visual.dto;

import lombok.Data;

import java.io.Serializable;

/**
 * 创建看板分享链接请求。
 */
@Data
public class ShareCreateRequest implements Serializable {

    private static final long serialVersionUID = 1L;

    private String dashboardId;

    /** 有效天数；为空或 <=0 表示长期有效 */
    private Integer expireDays;

    /** 提取码（可选） */
    private String password;
}