package com.datakhaos.query.api.service;

import com.datakhaos.common.exception.BusinessException;
import com.datakhaos.common.model.R;
import com.datakhaos.common.model.ResultCode;
import com.datakhaos.query.api.model.OrderRegionGmv;
import lombok.extern.slf4j.Slf4j;
import org.springframework.core.ParameterizedTypeReference;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.client.HttpStatusCodeException;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestTemplate;

/**
 * 订单地区成交额契约客户端。
 *
 * <p>调用方传入当前用户的 {@code Authorization}，经 PaaS 网关验身后读取已发布分区；
 * 不再直接向查询服务传递 {@code X-User-Id}。</p>
 */
@Slf4j
public class WarehouseQueryClient {
    private final RestTemplate http;
    private final String baseUrl;

    public WarehouseQueryClient(RestTemplate http, String baseUrl) {
        this.http = http;
        this.baseUrl = baseUrl;
    }

    public OrderRegionGmv orderRegionGmv(String authorization, String bizDate) {
        HttpHeaders headers = new HttpHeaders();
        headers.set(HttpHeaders.AUTHORIZATION, authorization);
        R<OrderRegionGmv> body;
        try {
            ResponseEntity<R<OrderRegionGmv>> response = http.exchange(
                    baseUrl + OrderRegionGmv.PATH + "?bizDate={bizDate}",
                    HttpMethod.GET, new HttpEntity<>(headers),
                    new ParameterizedTypeReference<R<OrderRegionGmv>>() {
                    }, bizDate);
            body = response.getBody();
        } catch (HttpStatusCodeException e) {
            log.warn("[warehouse] 读取发布返回异常状态: status={}, bizDate={}", e.getStatusCode(), bizDate);
            throw translate(e);
        } catch (RestClientException e) {
            log.warn("[warehouse] 读取发布调用失败: bizDate={}, error={}", bizDate, e.getMessage());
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

    private static BusinessException translate(HttpStatusCodeException e) {
        if (e.getStatusCode() == HttpStatus.UNAUTHORIZED) {
            return new BusinessException(ResultCode.UNAUTHORIZED);
        }
        if (e.getStatusCode() == HttpStatus.FORBIDDEN) {
            return new BusinessException(ResultCode.FORBIDDEN, "无权访问该业务日的发布数据");
        }
        if (e.getStatusCode() == HttpStatus.NOT_FOUND) {
            return new BusinessException(ResultCode.NOT_FOUND, "该业务日没有可查询的发布");
        }
        return unavailable();
    }

    private static BusinessException unavailable() {
        return new BusinessException(ResultCode.SYSTEM_ERROR, "暂时无法读取数仓发布，请重试");
    }
}
