package com.thapar.auto.exception;

import org.springframework.http.HttpStatus;

/** The request was valid but the current state does not allow it. */
public class ConflictException extends ApiException {
    public ConflictException(String message) { super(HttpStatus.CONFLICT, message); }
}
