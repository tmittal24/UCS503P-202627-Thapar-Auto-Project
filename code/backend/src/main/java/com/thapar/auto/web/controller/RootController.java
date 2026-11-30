package com.thapar.auto.web.controller;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Public landing response for the bare host, so opening the API's address in
 * a browser explains what it is instead of answering 401.
 */
@RestController
public class RootController {

    @GetMapping("/")
    public Map<String, String> root() {
        Map<String, String> body = new LinkedHashMap<>();
        body.put("service", "Thapar Auto API");
        body.put("status", "UP");
        body.put("health", "/api/health");
        body.put("stops", "/api/locations");
        body.put("app", "https://tushkum.github.io/thapar-auto/app/");
        body.put("docs", "https://github.com/TushKum/thapar-auto");
        return body;
    }
}
