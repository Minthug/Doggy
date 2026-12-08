package com.doggy.backend;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;
import org.springframework.data.jpa.repository.config.EnableJpaAuditing;
import org.springframework.scheduling.annotation.EnableScheduling;

@EnableJpaAuditing
@ConfigurationPropertiesScan
@SpringBootApplication
public class BackendApplication {

    @org.springframework.context.annotation.Configuration
    @org.springframework.boot.autoconfigure.condition.ConditionalOnProperty(name = "doggy.restore.erasure", havingValue = "false", matchIfMissing = true)
    @EnableScheduling
    static class Scheduling {}

	public static void main(String[] args) {
		SpringApplication.run(BackendApplication.class, args);
	}

}
