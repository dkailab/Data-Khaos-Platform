package com.datakhaos.chat.provider;

import com.datakhaos.chat.dto.RegisteredQuery;
import com.datakhaos.common.model.R;
import com.datakhaos.common.model.ResultCode;
import com.datakhaos.query.api.model.OrderRegionGmv;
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
import org.springframework.web.util.UriComponentsBuilder;

import java.math.BigDecimal;
import java.util.ArrayList;
import java.util.List;

/**
 * 经 PaaS 网关调用已登记契约。只支持 {@code region_gmv}（订单地区成交额）这一首发口径。
 */
@Slf4j
@Component
public class HttpMetricProvider implements MetricProvider {

    public static final String REGION_GMV = "region_gmv";

    private final RestTemplate http;
    private final String gatewayUrl;

    public HttpMetricProvider(RestTemplate chatRestTemplate,
                              @Value("${data-khaos.chat.gateway-url:http://data-khaos-gateway}") String gatewayUrl) {
        this.http = chatRestTemplate;
        this.gatewayUrl = gatewayUrl;
    }

    @Override
    public MetricResult fetch(RegisteredQuery query, String bizDate, String authorization) {
        if (!REGION_GMV.equals(query.metricCode())) {
            throw new MetricProviderException("NOT_REGISTERED",
                    "问数暂未接入指标: " + query.metricCode());
        }
        String url = UriComponentsBuilder.fromHttpUrl(gatewayUrl + query.contractPath())
                .queryParam("bizDate", bizDate)
                .toUriString();

        HttpHeaders headers = new HttpHeaders();
        headers.set(HttpHeaders.AUTHORIZATION, authorization);
        R<OrderRegionGmv> body;
        try {
            ResponseEntity<R<OrderRegionGmv>> response = http.exchange(url, HttpMethod.GET,
                    new HttpEntity<>(headers), new ParameterizedTypeReference<>() {
                    });
            body = response.getBody();
        } catch (HttpStatusCodeException e) {
            log.warn("[chat] 契约返回异常状态: status={}, path={}, bizDate={}", e.getStatusCode(), url, bizDate);
            throw translateStatus(e);
        } catch (RestClientException e) {
            log.warn("[chat] 契约调用失败: bizDate={}, error={}", bizDate, e.getMessage());
            throw new MetricProviderException("UPSTREAM_ERROR", "PaaS 查询暂不可用，请稍后重试");
        } catch (Exception e) {
            // 网关负载均衡等待、连接中断等可能抛出非 RestClientException，统一映射为明确失败
            log.warn("[chat] 契约调用异常: bizDate={}, error={}", bizDate, e.getClass().getSimpleName(), e.getMessage());
            throw new MetricProviderException("UPSTREAM_ERROR", "PaaS 查询暂不可用，请稍后重试");
        }
        if (body == null) {
            throw new MetricProviderException("UPSTREAM_ERROR", "问数上游返回为空");
        }
        if (body.getCode() != ResultCode.SUCCESS.getCode()) {
            String status = MetricProviderException.mapBusinessFailure(body.getCode(), body.getMsg());
            // 网关自身故障（SYSTEM_ERROR）返回笼统文案，这里折叠为明确的用户可读失败
            String message = body.getCode() == ResultCode.SYSTEM_ERROR.getCode()
                    ? "PaaS 查询暂不可用，请稍后重试"
                    : body.getMsg();
            throw new MetricProviderException(status, message, body.getCode(), null);
        }
        return toResult(body.getData());
    }

    private MetricProviderException translateStatus(HttpStatusCodeException e) {
        int status = e.getRawStatusCode();
        if (status == 401 || status == 403) {
            return new MetricProviderException("NO_PERMISSION", "没有该数据的查询权限");
        }
        if (status == 404) {
            return new MetricProviderException("NO_DATA", "该业务日没有可查询的发布");
        }
        return new MetricProviderException("UPSTREAM_ERROR", "问数上游返回异常状态: " + status);
    }

    private MetricResult toResult(OrderRegionGmv data) {
        if (data == null || data.rows() == null) {
            throw new MetricProviderException("NO_DATA", "该业务日没有可查询的发布");
        }
        BigDecimal total = BigDecimal.ZERO;
        List<MetricResult.RegionRow> rows = new ArrayList<>();
        for (OrderRegionGmv.RegionAmount row : data.rows()) {
            BigDecimal amount = row.gmv() == null ? BigDecimal.ZERO : new BigDecimal(row.gmv());
            rows.add(new MetricResult.RegionRow(row.region(), amount));
            total = total.add(amount);
        }
        return new MetricResult(total, data.truncated(), data.publicationId(),
                data.qualitySnapshotId(), data.publishedAt(), rows);
    }
}
