package com.datakhaos.query.dto;

import lombok.Data;
import lombok.EqualsAndHashCode;

@Data
@EqualsAndHashCode(callSuper = true)
public class QueryJobRequest extends QueryExecuteRequest {
    private String requestId;

    /** 可选：任务归属的项目组；提供时必须为当前用户所在项目组 */
    private String projectId;
}
