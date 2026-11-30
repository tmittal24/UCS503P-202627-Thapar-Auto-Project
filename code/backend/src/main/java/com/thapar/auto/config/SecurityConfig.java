package com.thapar.auto.config;

import com.thapar.auto.security.TokenAuthenticationFilter;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.method.configuration.EnableMethodSecurity;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.CorsConfigurationSource;
import org.springframework.web.cors.UrlBasedCorsConfigurationSource;

import java.util.List;

/**
 * Authorisation rules for every route.
 *
 * The prototype left twelve of its seventeen endpoints open, including one that
 * returned every passenger's name and email without a token and another that
 * mutated trip state with no driver check. Here the default is deny: only the
 * handful of genuinely public routes are permitted, and everything else
 * requires the right role.
 */
@Configuration
@EnableMethodSecurity
public class SecurityConfig {

    private final AppProperties props;

    public SecurityConfig(AppProperties props) {
        this.props = props;
    }

    @Bean
    public SecurityFilterChain filterChain(HttpSecurity http, TokenAuthenticationFilter tokenFilter)
            throws Exception {
        http
            .cors(Customizer.withDefaults())
            // No cookies or server-side HTTP session: every request carries its
            // own bearer token, so CSRF has no ambient authority to exploit.
            .csrf(csrf -> csrf.disable())
            .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
            .httpBasic(b -> b.disable())
            .formLogin(f -> f.disable())
            .authorizeHttpRequests(auth -> auth
                // --- public: sign-in and the open catalogue ---
                .requestMatchers(HttpMethod.POST,
                        "/api/auth/student/register", "/api/auth/student/login",
                        "/api/auth/driver/register", "/api/auth/driver/login").permitAll()
                .requestMatchers(HttpMethod.GET, "/api/locations").permitAll()
                // Demo sign-in. The controller only exists in demo mode; when it
                // is off these paths simply 404.
                .requestMatchers("/api/demo/**").permitAll()
                .requestMatchers(HttpMethod.GET, "/", "/api/health").permitAll()
                .requestMatchers(HttpMethod.GET, "/uploads/**").permitAll()

                // --- students ---
                .requestMatchers("/api/students/**", "/api/bookings/**", "/api/availability")
                    .hasRole("STUDENT")

                // --- drivers ---
                .requestMatchers("/api/drivers/me/**", "/api/autos/mine/**").hasRole("DRIVER")

                // --- either role ---
                .requestMatchers(HttpMethod.POST, "/api/auth/logout").authenticated()
                .requestMatchers(HttpMethod.GET, "/api/auth/me").authenticated()
                .requestMatchers(HttpMethod.GET, "/api/drivers/*").authenticated()

                .anyRequest().denyAll())
            .exceptionHandling(e -> e
                .authenticationEntryPoint((req, res, ex) -> writeError(res, 401,
                        "Please sign in again to continue"))
                .accessDeniedHandler((req, res, ex) -> writeError(res, 403,
                        "You do not have access to this resource")))
            .addFilterBefore(tokenFilter, UsernamePasswordAuthenticationFilter.class);

        return http.build();
    }

    private static void writeError(jakarta.servlet.http.HttpServletResponse res, int status, String message)
            throws java.io.IOException {
        res.setStatus(status);
        res.setContentType(MediaType.APPLICATION_JSON_VALUE);
        res.getWriter().write("{\"error\":\"" + message + "\",\"status\":" + status + "}");
    }

    @Bean
    public CorsConfigurationSource corsConfigurationSource() {
        CorsConfiguration config = new CorsConfiguration();
        // Explicit origins, never "*": the API is called with a bearer token and
        // a wildcard origin on a credentialed API is a standing invitation.
        config.setAllowedOrigins(props.getCorsAllowedOrigins());
        config.setAllowedMethods(List.of("GET", "POST", "PATCH", "DELETE", "OPTIONS"));
        config.setAllowedHeaders(List.of("Authorization", "Content-Type"));
        config.setMaxAge(3600L);

        UrlBasedCorsConfigurationSource source = new UrlBasedCorsConfigurationSource();
        source.registerCorsConfiguration("/**", config);
        return source;
    }
}
