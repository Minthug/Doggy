package com.doggy.backend.domain.user.repository;

import com.doggy.backend.domain.user.entity.UserConsent;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface UserConsentRepository extends JpaRepository<UserConsent, Long> {
    @Query(value = "SELECT COUNT(*) = 2 FROM user_consents WHERE user_id = :userId "
            + "AND version = :version AND document_key IN ('TERMS', 'PRIVACY')", nativeQuery = true)
    boolean hasRequiredConsents(@Param("userId") Long userId, @Param("version") String version);

    @Modifying
    @Query(value = "INSERT INTO user_consents (user_id, document_key, version, accepted_at) "
            + "VALUES (:userId, :document, :version, CURRENT_TIMESTAMP) "
            + "ON CONFLICT (user_id, document_key, version) DO NOTHING", nativeQuery = true)
    void record(@Param("userId") Long userId, @Param("document") String document,
                @Param("version") String version);
}
