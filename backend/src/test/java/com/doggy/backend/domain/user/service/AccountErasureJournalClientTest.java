package com.doggy.backend.domain.user.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.Timeout;
import org.junit.jupiter.api.io.TempDir;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.net.StandardProtocolFamily;
import java.net.UnixDomainSocketAddress;
import java.nio.channels.Channels;
import java.nio.channels.ServerSocketChannel;
import java.nio.file.Path;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.Executors;

import static org.assertj.core.api.Assertions.assertThat;

class AccountErasureJournalClientTest {
    @TempDir Path folder;

    @Test @Timeout(5)
    void exchangesNewlineDelimitedJsonWithUnixSocketServer() throws Exception {
        Path path = folder.resolve("journal.sock");
        try (var server = ServerSocketChannel.open(StandardProtocolFamily.UNIX);
             var executor = Executors.newVirtualThreadPerTaskExecutor()) {
            server.bind(UnixDomainSocketAddress.of(path));
            var received = executor.submit(() -> {
                try (var connection = server.accept()) {
                    String line = new BufferedReader(new InputStreamReader(Channels.newInputStream(connection))).readLine();
                    var output = Channels.newOutputStream(connection);
                    output.write("{\"ok\":true}\n".getBytes(java.nio.charset.StandardCharsets.UTF_8));
                    output.flush();
                    return new ObjectMapper().readTree(line).path("operation").asText();
                }
            });
            var client = new AccountErasureJournalClient(new ObjectMapper(), path.toString());
            var record = new AccountErasureRecord(UUID.randomUUID().toString(), 1L, 1000L,
                    "2026-12-08T00:00:00Z", null, null, null, List.of());
            client.send("prepare", record);
            assertThat(received.get()).isEqualTo("prepare");
        }
    }
}
