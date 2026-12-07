package com.doggy.backend.domain.user.controller;

import com.doggy.backend.domain.user.dto.DeleteAccountRequest;
import com.doggy.backend.domain.user.service.AccountDeletionService;
import com.doggy.backend.global.ratelimit.RateLimitService;
import com.doggy.backend.global.security.UserPrincipal;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

@RestController
@RequiredArgsConstructor
public class AccountDeletionController {
    private final AccountDeletionService service;
    private final RateLimitService limits;

    @DeleteMapping("/api/users/me")
    public ResponseEntity<Void> delete(@AuthenticationPrincipal UserPrincipal principal,
                                       HttpServletRequest servletRequest,
                                       @Valid @RequestBody DeleteAccountRequest request) {
        limits.checkLogin(servletRequest, "delete-account:" + principal.getId());
        service.delete(principal.getId(), request);
        return ResponseEntity.noContent().build();
    }
}
