package com.doggy.backend.domain.user.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import java.util.List;

import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

class AccountErasureJournalTest {
    @Test
    void uncertainTransactionOutcomeNeverCancelsErasureIntent() {
        var jdbc = mock(JdbcTemplate.class);
        var client = mock(AccountErasureJournalClient.class);
        when(jdbc.queryForObject(anyString(), eq(Long.class), eq(1L))).thenReturn(1000L);
        var journal = new AccountErasureJournal(jdbc, new ObjectMapper(), client, mock(PlatformTransactionManager.class), false);
        TransactionSynchronizationManager.initSynchronization();
        TransactionSynchronizationManager.setActualTransactionActive(true);
        try {
            journal.prepare(1L, null, null, List.of());
            for (var synchronization : TransactionSynchronizationManager.getSynchronizations()) {
                synchronization.afterCompletion(TransactionSynchronization.STATUS_UNKNOWN);
            }
            verify(client).send(eq("prepare"), any());
            verifyNoMoreInteractions(client);
        } finally {
            TransactionSynchronizationManager.setActualTransactionActive(false);
            TransactionSynchronizationManager.clearSynchronization();
        }
    }
}
