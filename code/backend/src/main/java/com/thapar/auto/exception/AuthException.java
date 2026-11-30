package com.thapar.auto.exception;

import org.springframework.http.HttpStatus;

/**
 * Authentication failure. The message given to the client is deliberately
 * vague; the specific cause is logged instead, so error text cannot be used to
 * probe which part of a forged token was wrong.
 */
public class AuthException extends ApiException {
    public AuthException(String message) { super(HttpStatus.UNAUTHORIZED, message); }
    public AuthException(HttpStatus status, String message) { super(status, message); }
}
