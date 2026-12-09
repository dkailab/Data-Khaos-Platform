package com.datakhaos.gov;

import org.mybatis.spring.annotation.MapperScan;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

/** 跨域治理服务。 */
@SpringBootApplication
@MapperScan("com.datakhaos.gov.mapper")
public class GovApplication {

    public static void main(String[] args) {
        SpringApplication.run(GovApplication.class, args);
        System.out.println("""

                ==========================================
                 Data Khaos - 跨域治理已启动 :8091
                ==========================================
                """);
    }
}
