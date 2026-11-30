package com.thapar.auto.exception;

import org.springframework.http.HttpStatus;

/** Base type for failures that map onto a deliberate HTTP status and message. */
public class ApiException extends RuntimeException {
    private final HttpStatus status;

    public ApiException(HttpStatus status, String message) {
        super(message);
        this.status = status;
    }

    public HttpStatus getStatus() { return status; }
}
