package com.doggy.backend.domain.user.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.nio.channels.Channels;
import java.nio.channels.SocketChannel;
import java.net.StandardProtocolFamily;
import java.net.UnixDomainSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.Map;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

@Component
public class AccountErasureJournalClient {
    private final ObjectMapper json;
    private final String socket;

    public AccountErasureJournalClient(ObjectMapper json,
            @Value("${doggy.erasure.journal-socket:/run/doggy-erasure/journal.sock}") String socket) {
        this.json = json;
        this.socket = socket;
    }

    public void send(String operation, AccountErasureRecord record) {
        try (var channel = SocketChannel.open(StandardProtocolFamily.UNIX);
             var executor = Executors.newVirtualThreadPerTaskExecutor()) {
            var request = executor.submit(() -> {
                channel.connect(UnixDomainSocketAddress.of(socket));
                byte[] body = json.writeValueAsBytes(Map.of("operation", operation, "record", record));
                if (body.length > 1_048_576) throw new IllegalArgumentException("Erasure record too large");
                var output = Channels.newOutputStream(channel);
                output.write(body);
                output.write('\n');
                output.flush();
                String reply = new BufferedReader(new InputStreamReader(Channels.newInputStream(channel), StandardCharsets.UTF_8)).readLine();
                if (reply == null || !json.readTree(reply).path("ok").asBoolean()) {
                    throw new IllegalStateException("External erasure journal rejected request");
                }
                return null;
            });
            try {
                request.get(15, TimeUnit.SECONDS);
            } catch (Exception e) {
                channel.close();
                request.cancel(true);
                throw e;
            }
        } catch (Exception e) {
            throw new IllegalStateException("탈퇴 재삭제 기록을 서버 밖에 보관하지 못했습니다", e);
        }
    }
}
