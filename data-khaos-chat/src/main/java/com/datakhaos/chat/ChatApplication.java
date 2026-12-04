package com.datakhaos.chat;

import org.mybatis.spring.annotation.MapperScan;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

/**
 * 只读问数服务。
 */
@SpringBootApplication
@MapperScan("com.datakhaos.chat.mapper")
public class ChatApplication {

    public static void main(String[] args) {
        SpringApplication.run(ChatApplication.class, args);
        System.out.println("""

                ==========================================
                 Data Khaos - BIChat 只读问数已启动 :8090
                ==========================================
                """);
    }
}
