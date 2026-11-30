package com.thapar.auto.repository;

import com.thapar.auto.domain.AuthSession;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;

public interface AuthSessionRepository extends JpaRepository<AuthSession, String> {

    @Modifying
    @Query("DELETE FROM AuthSession s WHERE s.expiresAt <= :now")
    int deleteExpired(@Param("now") Instant now);

    /** Revokes every session for one principal (used when an account is merged or removed). */
    @Modifying
    @Query("DELETE FROM AuthSession s WHERE s.principalId = :principalId")
    int deleteByPrincipalId(@Param("principalId") String principalId);
}
