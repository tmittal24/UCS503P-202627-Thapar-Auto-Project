package com.thapar.auto;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import com.thapar.auto.config.AppProperties;

@SpringBootApplication
@EnableConfigurationProperties(AppProperties.class)
public class ThaparAutoApplication {
    public static void main(String[] args) {
        SpringApplication.run(ThaparAutoApplication.class, args);
    }
}
