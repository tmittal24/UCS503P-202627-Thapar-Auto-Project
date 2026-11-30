package com.thapar.auto.exception;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.validation.FieldError;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.MissingServletRequestParameterException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.servlet.mvc.method.annotation.ResponseEntityExceptionHandler;
import org.springframework.web.context.request.WebRequest;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatusCode;
import org.springframework.lang.Nullable;
import org.springframework.web.multipart.MaxUploadSizeExceededException;
import jakarta.validation.ConstraintViolationException;

import java.util.LinkedHashMap;
import java.util.Map;
import java.util.stream.Collectors;

/**
 * Single place that turns every failure into the same JSON shape, {"error": ...}.
 *
 * The prototype had no equivalent: an oversized upload or any unguarded throw
 * escaped as an HTML stack trace, so clients received two different error
 * formats depending on how the request failed.
 */
@RestControllerAdvice
public class GlobalExceptionHandler extends ResponseEntityExceptionHandler {

    private static final Logger log = LoggerFactory.getLogger(GlobalExceptionHandler.class);

    private static ResponseEntity<Map<String, Object>> body(HttpStatus status, String message) {
        Map<String, Object> payload = new LinkedHashMap<>();
        payload.put("error", message);
        payload.put("status", status.value());
        return ResponseEntity.status(status).body(payload);
    }

    @ExceptionHandler(ApiException.class)
    public ResponseEntity<Map<String, Object>> handleApi(ApiException ex) {
        return body(ex.getStatus(), ex.getMessage());
    }

    /**
     * Every exception Spring MVC raises itself -- unreadable body, missing
     * parameter, wrong method, unsupported media type, failed @Valid -- arrives
     * here through the base class.
     *
     * Previously the catch-all @ExceptionHandler(Exception.class) below matched
     * them first, because ExceptionHandlerExceptionResolver runs ahead of
     * DefaultHandlerExceptionResolver. That turned every one of those client
     * errors into a 500. Extending ResponseEntityExceptionHandler and
     * overriding this funnel restores the right status while keeping the single
     * {"error","status"} response shape.
     */
    @Override
    protected ResponseEntity<Object> handleExceptionInternal(
            Exception ex, @Nullable Object bodyValue, HttpHeaders headers,
            HttpStatusCode statusCode, WebRequest request) {

        HttpStatus status = HttpStatus.valueOf(statusCode.value());
        String message;
        if (ex instanceof MethodArgumentNotValidException manv) {
            message = manv.getBindingResult().getFieldErrors().stream()
                    .map(f -> f.getField() + " " + defaultMessage(f))
                    .collect(Collectors.joining("; "));
        } else if (ex instanceof MissingServletRequestParameterException missing) {
            message = "Missing required parameter: " + missing.getParameterName();
        } else if (ex instanceof HttpMessageNotReadableException) {
            message = "Request body is missing or malformed";
        } else if (ex instanceof MaxUploadSizeExceededException) {
            message = "Uploaded file is too large";
        } else {
            message = status.getReasonPhrase();
        }
        if (message.isBlank()) message = status.getReasonPhrase();

        Map<String, Object> payload = new LinkedHashMap<>();
        payload.put("error", message);
        payload.put("status", status.value());
        return new ResponseEntity<>(payload, headers, status);
    }

    private String defaultMessage(FieldError f) {
        return f.getDefaultMessage() == null ? "is invalid" : f.getDefaultMessage();
    }

    /**
     * Constraint failures on @RequestParam/@PathVariable arrive as this, not as
     * MethodArgumentNotValidException. Without an explicit handler they fall
     * through to the catch-all and surface as 500 instead of 400.
     */
    @ExceptionHandler(ConstraintViolationException.class)
    public ResponseEntity<Map<String, Object>> handleConstraint(ConstraintViolationException ex) {
        String message = ex.getConstraintViolations().stream()
                .map(v -> {
                    String path = v.getPropertyPath().toString();
                    String field = path.contains(".") ? path.substring(path.lastIndexOf('.') + 1) : path;
                    return field + " " + v.getMessage();
                })
                .collect(Collectors.joining("; "));
        return body(HttpStatus.BAD_REQUEST, message.isBlank() ? "Invalid request" : message);
    }

    /** A domain rule refused the action in the current state (e.g. cancel after boarding). */
    @ExceptionHandler(IllegalStateException.class)
    public ResponseEntity<Map<String, Object>> handleState(IllegalStateException ex) {
        return body(HttpStatus.CONFLICT, ex.getMessage());
    }

    /** A domain value was out of range (e.g. a 7-star rating). */
    @ExceptionHandler(IllegalArgumentException.class)
    public ResponseEntity<Map<String, Object>> handleArgument(IllegalArgumentException ex) {
        return body(HttpStatus.BAD_REQUEST, ex.getMessage());
    }

    /** Anything unanticipated: log in full, disclose nothing. */
    @ExceptionHandler(Exception.class)
    public ResponseEntity<Map<String, Object>> handleUnexpected(Exception ex) {
        log.error("Unhandled exception", ex);
        return body(HttpStatus.INTERNAL_SERVER_ERROR, "Something went wrong, please try again");
    }
}
