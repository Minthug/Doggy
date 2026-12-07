package com.doggy.backend.global.config;

import com.doggy.backend.global.image.ImageStorageProperties;
import com.doggy.backend.global.image.AccountImageDeletionService;
import org.springframework.core.io.Resource;
import org.springframework.web.servlet.resource.PathResourceResolver;
import java.io.IOException;
import lombok.RequiredArgsConstructor;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.ResourceHandlerRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

@Configuration
@RequiredArgsConstructor
public class WebConfig implements WebMvcConfigurer {

    private final ImageStorageProperties imageStorageProperties;
    private final AccountImageDeletionService accountImageDeletionService;

    @Override
    public void addResourceHandlers(ResourceHandlerRegistry registry) {
        registry.addResourceHandler(imageStorageProperties.getPublicPath() + "/**")
                .addResourceLocations(imageStorageProperties.uploadPath().toUri().toString())
                .resourceChain(false)
                .addResolver(new PathResourceResolver() {
                    @Override
                    protected Resource getResource(String resourcePath, Resource location) throws IOException {
                        String rootName = resourcePath.split("/", 2)[0];
                        if (accountImageDeletionService.isPending(rootName)) return null;
                        return super.getResource(resourcePath, location);
                    }
                });
    }
}
