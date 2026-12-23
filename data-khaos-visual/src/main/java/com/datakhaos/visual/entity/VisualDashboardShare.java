package com.datakhaos.visual.entity;

import com.baomidou.mybatisplus.annotation.TableName;
import com.datakhaos.common.entity.BaseEntity;
import lombok.Data;
import lombok.EqualsAndHashCode;

import java.time.LocalDateTime;

/**
 * 看板只读分享链接（登录用户凭 token 查看已发布快照，可设置提取码与有效期）。
 */
@Data
@EqualsAndHashCode(callSuper = true)
@TableName("visual_dashboard_share")
public class VisualDashboardShare extends BaseEntity {

    private String dashboardId;

    /** 分享令牌（URL 中的不可猜测字符串） */
    private String token;

    /** 提取码哈希（SHA-256）；为空表示无需提取码 */
    private String passwordHash;

    /** 失效时间；为空表示长期有效 */
    private LocalDateTime expireAt;

    /** 是否已取消 0:有效 1:已取消 */
    private Integer revoked;

    private String createBy;
}