package com.doggy.backend.global.security.oauth2;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.attribute.PosixFilePermissions;
import static org.assertj.core.api.Assertions.*;

class OAuthTokenCipherTest {
    @TempDir Path folder;
    @Test void survivesRestartAndBindsCiphertextToItsAuthIdentity() throws Exception {
        Path key = folder.resolve("oauth-token.key");
        var cipher = new OAuthTokenCipher(key);
        String encrypted = cipher.encrypt("1:GOOGLE:alice", "secret-provider-token");
        assertThat(encrypted).doesNotContain("secret-provider-token");
        assertThat(cipher.encrypt("1:GOOGLE:alice", "secret-provider-token")).isNotEqualTo(encrypted);
        assertThat(new OAuthTokenCipher(key).decrypt("1:GOOGLE:alice", encrypted)).isEqualTo("secret-provider-token");
        assertThatThrownBy(() -> cipher.decrypt("2:GOOGLE:bob", encrypted)).isInstanceOf(IllegalStateException.class);
        byte[] bytes = java.util.Base64.getDecoder().decode(encrypted); bytes[bytes.length - 1] ^= 1;
        assertThatThrownBy(() -> cipher.decrypt("1:GOOGLE:alice", java.util.Base64.getEncoder().encodeToString(bytes))).isInstanceOf(IllegalStateException.class);
        assertThat(Files.getPosixFilePermissions(key)).isEqualTo(PosixFilePermissions.fromString("rw-------"));
    }
    @Test void rejectsSymlinksAndPubliclyReadableKeys() throws Exception {
        Path actual = folder.resolve("actual"); Files.write(actual, new byte[32]);
        Path link = folder.resolve("link"); Files.createSymbolicLink(link, actual);
        assertThatThrownBy(() -> new OAuthTokenCipher(link)).isInstanceOf(IllegalStateException.class);
        Files.setPosixFilePermissions(actual, PosixFilePermissions.fromString("rw-r--r--"));
        assertThatThrownBy(() -> new OAuthTokenCipher(actual)).isInstanceOf(IllegalStateException.class);
    }
}
