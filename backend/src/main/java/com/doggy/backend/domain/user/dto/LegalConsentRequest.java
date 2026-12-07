package com.doggy.backend.domain.user.dto;

import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;

public record LegalConsentRequest(
        @NotBlank String version,
        @NotNull @AssertTrue Boolean termsAccepted,
        @NotNull @AssertTrue Boolean privacyAccepted,
        boolean additionalInfoAccepted
) {}
