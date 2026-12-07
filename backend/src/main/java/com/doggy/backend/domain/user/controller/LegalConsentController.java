package com.doggy.backend.domain.user.controller;

import com.doggy.backend.domain.user.dto.LegalConsentRequest;
import com.doggy.backend.domain.user.service.LegalConsentService;
import com.doggy.backend.global.security.UserPrincipal;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

@RestController
@RequiredArgsConstructor
public class LegalConsentController {
    private final LegalConsentService service;

    @GetMapping("/api/auth/terms")
    public LegalConsentService.Documents documents() {
        return service.documents();
    }

    @GetMapping("/api/users/me/consents")
    public LegalConsentService.Status status(@AuthenticationPrincipal UserPrincipal principal) {
        return service.status(principal.getId());
    }

    @PostMapping("/api/users/me/consents")
    public LegalConsentService.Status accept(@AuthenticationPrincipal UserPrincipal principal,
                                            @Valid @RequestBody LegalConsentRequest request) {
        return service.accept(principal.getId(), request);
    }
}
