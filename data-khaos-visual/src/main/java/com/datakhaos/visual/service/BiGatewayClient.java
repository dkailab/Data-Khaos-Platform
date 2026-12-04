package com.datakhaos.visual.service;

import cn.hutool.core.util.StrUtil;
import com.datakhaos.common.exception.BusinessException;
import com.datakhaos.common.model.R;
import com.datakhaos.common.model.ResultCode;
import com.datakhaos.datasource.api.model.QueryResult;
import com.datakhaos.query.api.model.OrderRegionGmv;
import com.datakhaos.query.api.service.WarehouseQueryClient;
import jakarta.servlet.http.HttpServletRequest;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.cloud.client.ServiceInstance;
import org.springframework.cloud.client.loadbalancer.LoadBalancerClient;
import org.springframework.core.ParameterizedTypeReference;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.HttpStatusCodeException;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestTemplate;

import java.net.URI;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * BI 访问 PaaS 的统一入口：转发当前用户的登录令牌，经网关验身后由 PaaS 执行查询和数据授权。
 *
 * <p>网关地址可配置为注册中心服务名（默认 {@code http://data-khaos-gateway}），
 * 也可配置为独立部署的绝对地址；服务名按注册中心实例解析，绝对地址直接使用。</p>
 */
@Slf4j
@Component
public class BiGatewayClient {

    private final RestTemplate http;
    private final LoadBalancerClient loadBalancer;
    private final HttpServletRequest request;
    private final String gatewayUrl;
    private final String queryPath;

    public BiGatewayClient(LoadBalancerClient loadBalancer,
                           HttpServletRequest request,
                           @Value("${data-khaos.bi.gateway-url:http://data-khaos-gateway}") String gatewayUrl,
                           @Value("${data-khaos.bi.query-path:/api/query/execute}") String queryPath) {
        this.loadBalancer = loadBalancer;
        this.request = request;
        this.gatewayUrl = gatewayUrl;
        this.queryPath = normalizePath(queryPath);
        var factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(3000);
        factory.setReadTimeout(30000);
        this.http = new RestTemplate(factory);
    }

    /** 通过 PaaS 受控查询接口执行 SQL（审核、行/列权限改写、表权限校验均由 PaaS 完成）。 */
    public QueryResult execute(String datasourceId, String sql) {
        if (StrUtil.isBlank(datasourceId)) {
            throw new BusinessException("数据源ID不能为空");
        }
        if (StrUtil.isBlank(sql)) {
            throw new BusinessException("SQL 不能为空");
        }
        Map<String, Object> payload = new LinkedHashMap<>();
        payload.put("datasourceId", datasourceId);
        payload.put("sql", sql);
        HttpHeaders headers = new HttpHeaders();
        headers.set(HttpHeaders.AUTHORIZATION, authorization());
        headers.setContentType(MediaType.APPLICATION_JSON);
        String url = baseUrl() + queryPath;
        try {
            ResponseEntity<R<QueryResult>> response = http.exchange(url, HttpMethod.POST,
                    new HttpEntity<>(payload, headers),
                    new ParameterizedTypeReference<R<QueryResult>>() {
                    });
            R<QueryResult> body = response.getBody();
            if (body == null) {
                throw unavailable();
            }
            if (body.getCode() != ResultCode.SUCCESS.getCode()) {
                throw new BusinessException(body.getCode(), body.getMsg());
            }
            return body.getData() == null ? new QueryResult() : body.getData();
        } catch (HttpStatusCodeException e) {
            log.warn("[bi] 受控查询返回异常状态: status={}, path={}", e.getStatusCode(), queryPath);
            throw translate(e);
        } catch (RestClientException e) {
            log.warn("[bi] PaaS 查询调用失败: {}", e.getMessage());
            throw unavailable();
        }
    }

    /** 读取订单地区成交额发布数据，走网关的数据契约路由。 */
    public OrderRegionGmv orderRegionGmv(String bizDate) {
        return orderRegionGmv(authorization(), bizDate);
    }

    OrderRegionGmv orderRegionGmv(String authorization, String bizDate) {
        return new WarehouseQueryClient(http, baseUrl()).orderRegionGmv(authorization, bizDate);
    }

    private String authorization() {
        String authorization = request.getHeader(HttpHeaders.AUTHORIZATION);
        if (StrUtil.isBlank(authorization) || !authorization.startsWith("Bearer ")) {
            throw new BusinessException(ResultCode.UNAUTHORIZED);
        }
        return authorization;
    }

    /**
     * 解析网关地址：无点号的主机名视为注册中心服务名，其余（域名、IP、localhost）按绝对地址使用。
     */
    private String baseUrl() {
        String configured = StrUtil.isBlank(gatewayUrl) ? "" : gatewayUrl.trim();
        URI uri;
        try {
            uri = URI.create(configured);
        } catch (IllegalArgumentException e) {
            throw unavailable();
        }
        String host = uri.getHost();
        if (host == null) {
            throw unavailable();
        }
        String path = uri.getPath() == null ? "" : uri.getPath();
        boolean serviceName = !host.contains(".") && !"localhost".equalsIgnoreCase(host);
        if (!serviceName) {
            return trimTrailing(uri.getScheme() + "://" + host + port(uri) + path);
        }
        try {
            ServiceInstance instance = loadBalancer.choose(host);
            if (instance == null) {
                log.warn("[bi] 未发现网关实例: {}", host);
                throw unavailable();
            }
            return trimTrailing(uri.getScheme() + "://" + instance.getHost() + ":" + instance.getPort() + path);
        } catch (BusinessException e) {
            throw e;
        } catch (RuntimeException e) {
            log.warn("[bi] 解析网关实例失败: {}", e.getMessage());
            throw unavailable();
        }
    }

    private static String port(URI uri) {
        return uri.getPort() < 0 ? "" : ":" + uri.getPort();
    }

    private static String trimTrailing(String url) {
        String result = url;
        while (result.endsWith("/")) {
            result = result.substring(0, result.length() - 1);
        }
        return result;
    }

    private static String normalizePath(String path) {
        if (StrUtil.isBlank(path)) {
            return "/api/query/execute";
        }
        String result = path.trim();
        return result.startsWith("/") ? result : "/" + result;
    }

    private static BusinessException translate(HttpStatusCodeException e) {
        if (e.getStatusCode() == HttpStatus.UNAUTHORIZED) {
            return new BusinessException(ResultCode.UNAUTHORIZED);
        }
        if (e.getStatusCode() == HttpStatus.FORBIDDEN) {
            return new BusinessException(ResultCode.FORBIDDEN, "没有该数据的查询权限");
        }
        return unavailable();
    }

    private static BusinessException unavailable() {
        return new BusinessException(ResultCode.SYSTEM_ERROR, "PaaS 查询暂不可用，请稍后重试");
    }
}
