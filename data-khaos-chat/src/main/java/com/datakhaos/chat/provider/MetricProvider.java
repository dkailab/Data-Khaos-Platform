package com.datakhaos.chat.provider;

import com.datakhaos.chat.dto.RegisteredQuery;

/**
 * 已登记只读契约的取数入口。实现必须转发调用方令牌，且不得执行未登记的查询。
 */
public interface MetricProvider {

    /**
     * @param query          已登记的查询定义
     * @param bizDate        业务日（yyyy-MM-dd）
     * @param authorization  当前用户的 Authorization 头
     */
    MetricResult fetch(RegisteredQuery query, String bizDate, String authorization);
}
