package com.thapar.auto.security;

import com.thapar.auto.exception.AuthException;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;

/** Convenience accessor for the authenticated principal. */
@Component
public class CurrentUser {

    public AuthPrincipal require() {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth == null || !(auth.getPrincipal() instanceof AuthPrincipal principal)) {
            throw new AuthException("Please sign in again to continue");
        }
        return principal;
    }

    public String requireStudentId() {
        AuthPrincipal p = require();
        if (!p.isStudent()) throw new AuthException("This action is for students");
        return p.id();
    }

    public String requireDriverId() {
        AuthPrincipal p = require();
        if (!p.isDriver()) throw new AuthException("This action is for drivers");
        return p.id();
    }
}
