package com.datakhaos.chat.config;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.web.client.RestTemplate;

/**
 * 问数出网客户端：连接与读超时独立配置，超时不重试，直接给出明确失败状态。
 */
@Configuration
public class ChatHttpConfig {

    @Bean("chatRestTemplate")
    public RestTemplate chatRestTemplate(
            @Value("${data-khaos.chat.connect-timeout:2000}") int connectTimeout,
            @Value("${data-khaos.chat.read-timeout:8000}") int readTimeout) {
        SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(connectTimeout);
        factory.setReadTimeout(readTimeout);
        return new RestTemplate(factory);
    }
}
