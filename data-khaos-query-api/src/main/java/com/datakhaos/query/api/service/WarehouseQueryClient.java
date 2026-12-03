package com.datakhaos.query.api.service;

import com.datakhaos.common.constant.CommonConstants;
import com.datakhaos.common.exception.BusinessException;
import com.datakhaos.common.model.R;
import com.datakhaos.common.model.ResultCode;
import com.datakhaos.query.api.model.OrderRegionGmv;
import org.springframework.core.ParameterizedTypeReference;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestTemplate;

public class WarehouseQueryClient {
    private final RestTemplate http;

    public WarehouseQueryClient(RestTemplate http) {
        this.http = http;
    }

    public OrderRegionGmv orderRegionGmv(String userId, String bizDate) {
        HttpHeaders headers = new HttpHeaders();
        headers.set(CommonConstants.HEADER_USER_ID, userId);
        R<OrderRegionGmv> body;
        try {
            body = http.exchange("http://data-khaos-query" + OrderRegionGmv.PATH + "?bizDate={bizDate}",
                    HttpMethod.GET, new HttpEntity<>(headers),
                    new ParameterizedTypeReference<R<OrderRegionGmv>>() {}, bizDate).getBody();
        } catch (RestClientException e) {
            throw unavailable();
        }
        if (body == null) {
            throw unavailable();
        }
        if (body.getCode() != ResultCode.SUCCESS.getCode()) {
            throw new BusinessException(body.getCode(), body.getMsg());
        }
        OrderRegionGmv result = body.getData();
        if (result == null || !bizDate.equals(result.bizDate()) || result.publicationId() == null
                || result.qualitySnapshotId() == null || result.rows() == null) {
            throw unavailable();
        }
        return result;
    }

    private static BusinessException unavailable() {
        return new BusinessException(ResultCode.SYSTEM_ERROR, "暂时无法读取数仓发布，请重试");
    }
}
