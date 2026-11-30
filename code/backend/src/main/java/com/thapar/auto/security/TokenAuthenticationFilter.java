package com.thapar.auto.security;

import com.thapar.auto.service.SessionService;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.lang.NonNull;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Resolves the bearer token on every request into an authenticated principal.
 *
 * It never rejects anything itself: an absent or invalid token simply leaves
 * the context anonymous, and SecurityConfig's rules decide whether that is
 * acceptable for the route. That keeps authorisation decisions in one place.
 */
@Component
public class TokenAuthenticationFilter extends OncePerRequestFilter {

    private static final Pattern BEARER = Pattern.compile("^Bearer\\s+(\\S+)$", Pattern.CASE_INSENSITIVE);

    private final SessionService sessions;

    public TokenAuthenticationFilter(SessionService sessions) {
        this.sessions = sessions;
    }

    @Override
    protected void doFilterInternal(@NonNull HttpServletRequest request,
                                    @NonNull HttpServletResponse response,
                                    @NonNull FilterChain chain) throws ServletException, IOException {
        String header = request.getHeader("Authorization");
        if (header != null && SecurityContextHolder.getContext().getAuthentication() == null) {
            Matcher m = BEARER.matcher(header.trim());
            if (m.matches()) {
                sessions.resolve(m.group(1)).ifPresent(principal -> {
                    var auth = new UsernamePasswordAuthenticationToken(
                            principal, null,
                            List.of(new SimpleGrantedAuthority(principal.authority())));
                    SecurityContextHolder.getContext().setAuthentication(auth);
                });
            }
        }
        chain.doFilter(request, response);
    }
}
