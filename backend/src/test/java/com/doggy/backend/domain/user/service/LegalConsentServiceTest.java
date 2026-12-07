package com.doggy.backend.domain.user.service;

import com.doggy.backend.domain.user.dto.LegalConsentRequest;
import com.doggy.backend.domain.user.dto.SignUpRequest;
import com.doggy.backend.domain.user.repository.UserConsentRepository;
import com.doggy.backend.domain.user.repository.UserRepository;
import com.doggy.backend.global.exception.BusinessException;
import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.*;
import static org.mockito.Mockito.*;

class LegalConsentServiceTest {
    private final UserConsentRepository repository = mock(UserConsentRepository.class);
    private final LegalConsentService service = new LegalConsentService(repository);

    @Test
    void missingOrRejectedOrOutdatedConsentNeverCreatesRecords() {
        for (var request : new LegalConsentRequest[]{null,
                new LegalConsentRequest(LegalConsentService.VERSION, false, true, false),
                new LegalConsentRequest(LegalConsentService.VERSION, true, null, false),
                new LegalConsentRequest("2026-12-04-draft", true, true, false),
                new LegalConsentRequest("2026-12-04-draft.2", true, true, false),
                new LegalConsentRequest("2026-12-04-draft.3", true, true, false),
                new LegalConsentRequest("2026-12-04-draft.4", true, true, false),
                new LegalConsentRequest("old-version", true, true, false)}) {
            assertThatThrownBy(() -> service.accept(1L, request)).isInstanceOf(BusinessException.class);
        }
        verifyNoInteractions(repository);
    }

    @Test
    void requiredConsentDoesNotImplyOptionalConsent() {
        service.accept(1L, new LegalConsentRequest(LegalConsentService.VERSION, true, true, false));
        verify(repository).record(1L, "TERMS", LegalConsentService.VERSION);
        verify(repository).record(1L, "PRIVACY", LegalConsentService.VERSION);
        verifyNoMoreInteractions(repository);
    }

    @Test
    void explicitOptionalConsentHasItsOwnRecord() {
        service.accept(1L, new LegalConsentRequest(LegalConsentService.VERSION, true, true, true));
        verify(repository).record(1L, "ADDITIONAL_INFO", LegalConsentService.VERSION);
    }

    @Test
    void documentsAreReadableAndClearlyMarkedAsDrafts() {
        var documents = service.documents();
        assertThat(documents.draft()).isTrue();
        assertThat(documents.documents()).hasSize(3).allSatisfy(document -> {
            assertThat(document.content()).isNotBlank().contains("초안");
        });
        assertThat(documents.documents().stream().filter(LegalConsentService.Document::required)).hasSize(2);
    }

    @Test
    void signupRejectsMissingConsentBeforeCreatingUser() {
        var users = mock(UserRepository.class);
        var userService = new UserService(users, null, null, null, null, null, service);
        var request = new SignUpRequest("dummy@example.com", "password123", "더미", null, null, null, null);
        assertThatThrownBy(() -> userService.signUp(request, null)).isInstanceOf(BusinessException.class);
        verifyNoInteractions(users, repository);
    }

    @Test
    void signupRejectsOptionalFieldsWithoutTheirConsent() {
        var users = mock(UserRepository.class);
        var userService = new UserService(users, null, null, null, null, null, service);
        var request = new SignUpRequest("dummy@example.com", "password123", "더미", "01012345678", null, null,
                new LegalConsentRequest(LegalConsentService.VERSION, true, true, false));
        assertThatThrownBy(() -> userService.signUp(request, null)).isInstanceOf(BusinessException.class);
        verifyNoInteractions(users, repository);
    }
}
