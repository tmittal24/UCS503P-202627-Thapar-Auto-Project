package com.thapar.auto.security;

import com.thapar.auto.domain.PrincipalType;

/** The authenticated caller, resolved from a bearer token on every request. */
public record AuthPrincipal(String id, PrincipalType type) {

    public boolean isStudent() { return type == PrincipalType.STUDENT; }
    public boolean isDriver()  { return type == PrincipalType.DRIVER; }

    public String authority() { return "ROLE_" + type.name(); }
}
