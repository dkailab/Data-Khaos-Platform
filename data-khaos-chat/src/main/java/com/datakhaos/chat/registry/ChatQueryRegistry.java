package com.datakhaos.chat.registry;

import com.datakhaos.chat.dto.RegisteredQuery;
import com.datakhaos.common.model.R;
import com.datakhaos.common.model.ResultCode;
import com.datakhaos.mart.api.model.ChatQueryDto;
import com.datakhaos.chat.provider.MetricProviderException;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.ParameterizedTypeReference;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.ResponseEntity;
import org.springframework.stereotype.Component;
import org.springframework.web.client.HttpStatusCodeException;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestTemplate;

import java.util.List;

/**
 * 问数登记查询表（只读）。
 *
 * <p>BIChat 只执行这里返回的契约路径；登记不可用时直接失败，不降级为本猜。</p>
 */
@Slf4j
@Component
public class ChatQueryRegistry {

    private final RestTemplate http;
    private final String registryUrl;
    private final long cacheTtlMillis;

    private volatile List<RegisteredQuery> cached = List.of();
    private volatile long cachedAt;

    public ChatQueryRegistry(RestTemplate chatRestTemplate,
                             @Value("${data-khaos.chat.gateway-url:http://data-khaos-gateway}") String gatewayUrl,
                             @Value("${data-khaos.chat.registry-path:/api/mart/chat/queries}") String registryPath,
                             @Value("${data-khaos.chat.registry-cache-ms:30000}") long cacheTtlMillis) {
        this.http = chatRestTemplate;
        this.registryUrl = gatewayUrl + registryPath;
        this.cacheTtlMillis = cacheTtlMillis;
    }

    public RegisteredQuery require(String metricCode, String authorization) {
        return find(metricCode, authorization)
                .orElseThrow(() -> new MetricProviderException("NOT_REGISTERED", "指标未登记为可问数口径: " + metricCode));
    }

    public java.util.Optional<RegisteredQuery> find(String metricCode, String authorization) {
        return list(authorization).stream()
                .filter(q -> q.metricCode().equals(metricCode) && q.enabled() && q.pathSafe())
                .findFirst();
    }

    public List<RegisteredQuery> list(String authorization) {
        long now = System.currentTimeMillis();
        if (!cached.isEmpty() && now - cachedAt < cacheTtlMillis) {
            return cached;
        }
        HttpHeaders headers = new HttpHeaders();
        headers.set(HttpHeaders.AUTHORIZATION, authorization);
        R<List<ChatQueryDto>> body;
        try {
            ResponseEntity<R<List<ChatQueryDto>>> response = http.exchange(registryUrl, HttpMethod.GET,
                    new HttpEntity<>(headers), new ParameterizedTypeReference<>() {
                    });
            body = response.getBody();
        } catch (HttpStatusCodeException e) {
            log.warn("[chat] 问数登记表返回异常状态: {}", e.getStatusCode());
            throw new MetricProviderException("UPSTREAM_ERROR", "问数登记表暂不可用");
        } catch (RestClientException e) {
            log.warn("[chat] 问数登记表调用失败: {}", e.getMessage());
            throw new MetricProviderException("UPSTREAM_ERROR", "问数登记表暂不可用");
        }
        if (body == null || body.getCode() != ResultCode.SUCCESS.getCode()) {
            throw new MetricProviderException("UPSTREAM_ERROR", "问数登记表返回异常");
        }
        List<RegisteredQuery> mapped = body.getData() == null ? List.of() : body.getData().stream()
                .map(dto -> new RegisteredQuery(dto.getId(), dto.getMetricCode(), dto.getMetricName(),
                        dto.getQueryName(), dto.getContractPath(), dto.getDimensions(),
                        dto.getDefaultDimension(), dto.getUnit(), dto.getStatus(), dto.getDescription()))
                .toList();
        cached = mapped;
        cachedAt = now;
        return mapped;
    }
}
