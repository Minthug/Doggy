package com.doggy.backend.domain.user.dto;

import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.NotNull;

public record DeleteAccountRequest(
        @NotNull @Pattern(regexp = "탈퇴", message = "탈퇴 확인 문구를 입력해주세요") String confirmation,
        String password
) {}
