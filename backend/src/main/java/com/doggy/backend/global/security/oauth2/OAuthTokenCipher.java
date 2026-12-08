package com.doggy.backend.global.security.oauth2;

import com.doggy.backend.global.image.ImageStorageProperties;
import org.springframework.stereotype.Component;

import javax.crypto.Cipher;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import java.nio.ByteBuffer;
import java.nio.channels.FileChannel;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.LinkOption;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
import java.nio.file.attribute.PosixFilePermissions;
import java.security.SecureRandom;
import java.util.Base64;
import java.util.Set;

@Component
public class OAuthTokenCipher {
    private final byte[] key;
    private final SecureRandom random = new SecureRandom();

    @org.springframework.beans.factory.annotation.Autowired
    public OAuthTokenCipher(ImageStorageProperties images) {
        this(images.uploadPath().getParent().resolve("private").resolve("oauth-token.key"));
    }

    OAuthTokenCipher(Path path) {
        try {
            Files.createDirectories(path.getParent(), PosixFilePermissions.asFileAttribute(PosixFilePermissions.fromString("rwx------")));
            var permissions = PosixFilePermissions.fromString("rw-------");
            try (var channel = FileChannel.open(path,
                    Set.of(StandardOpenOption.CREATE, StandardOpenOption.READ, StandardOpenOption.WRITE, LinkOption.NOFOLLOW_LINKS),
                    PosixFilePermissions.asFileAttribute(permissions)); var lock = channel.lock()) {
                if (!Files.getPosixFilePermissions(path, LinkOption.NOFOLLOW_LINKS).equals(permissions)) {
                    throw new IllegalStateException("OAuth token key must have mode 0600");
                }
                if (channel.size() == 0) {
                    byte[] generated = new byte[32];
                    random.nextBytes(generated);
                    ByteBuffer buffer = ByteBuffer.wrap(generated);
                    while (buffer.hasRemaining()) channel.write(buffer);
                    channel.force(true);
                }
                if (channel.size() != 32) throw new IllegalStateException("Invalid OAuth token key");
                key = new byte[32];
                channel.position(0);
                ByteBuffer buffer = ByteBuffer.wrap(key);
                while (buffer.hasRemaining()) if (channel.read(buffer) < 0) throw new IllegalStateException("Incomplete OAuth token key");
            }
        } catch (java.io.IOException e) {
            throw new IllegalStateException("OAuth token key unavailable", e);
        }
    }

    public String encrypt(String context, String plaintext) {
        try {
            byte[] nonce = new byte[12];
            random.nextBytes(nonce);
            Cipher cipher = cipher(Cipher.ENCRYPT_MODE, context, nonce);
            byte[] encrypted = cipher.doFinal(plaintext.getBytes(StandardCharsets.UTF_8));
            return Base64.getEncoder().encodeToString(ByteBuffer.allocate(nonce.length + encrypted.length).put(nonce).put(encrypted).array());
        } catch (java.security.GeneralSecurityException e) {
            throw new IllegalStateException("OAuth token encryption failed");
        }
    }

    public String decrypt(String context, String encoded) {
        try {
            byte[] bytes = Base64.getDecoder().decode(encoded);
            if (bytes.length < 28 || bytes.length > 65_536) throw new IllegalArgumentException();
            byte[] nonce = java.util.Arrays.copyOf(bytes, 12);
            return new String(cipher(Cipher.DECRYPT_MODE, context, nonce).doFinal(bytes, 12, bytes.length - 12), StandardCharsets.UTF_8);
        } catch (java.security.GeneralSecurityException | IllegalArgumentException e) {
            throw new IllegalStateException("OAuth token decryption failed");
        }
    }

    private Cipher cipher(int mode, String context, byte[] nonce) throws java.security.GeneralSecurityException {
        Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
        cipher.init(mode, new SecretKeySpec(key, "AES"), new GCMParameterSpec(128, nonce));
        cipher.updateAAD(context.getBytes(StandardCharsets.UTF_8));
        return cipher;
    }
}
