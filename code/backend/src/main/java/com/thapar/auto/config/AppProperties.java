package com.thapar.auto.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import java.util.List;

/**
 * Typed configuration. Every deployment-specific value is bound here rather
 * than hard-coded, so nothing secret or environment-dependent lives in source.
 */
@ConfigurationProperties(prefix = "app")
public class AppProperties {

    private int farePerSeat = 10;
    private int privateFare = 40;
    private String allowedEmailDomain = "@thapar.edu";
    private int sessionTtlDays = 30;
    private boolean demoMode = false;
    private int maxFailedLogins = 5;
    private int lockoutMinutes = 15;
    private List<String> corsAllowedOrigins = List.of();
    private String uploadsDir = "./uploads";

    public int getPrivateFare() { return privateFare; }
    public void setPrivateFare(int v) { this.privateFare = v; }

    public int getFarePerSeat() { return farePerSeat; }
    public void setFarePerSeat(int v) { this.farePerSeat = v; }

    public String getAllowedEmailDomain() { return allowedEmailDomain; }
    public void setAllowedEmailDomain(String v) { this.allowedEmailDomain = v; }

    public int getSessionTtlDays() { return sessionTtlDays; }
    public void setSessionTtlDays(int v) { this.sessionTtlDays = v; }

    public boolean isDemoMode() { return demoMode; }
    public void setDemoMode(boolean v) { this.demoMode = v; }

    public int getMaxFailedLogins() { return maxFailedLogins; }
    public void setMaxFailedLogins(int v) { this.maxFailedLogins = v; }

    public int getLockoutMinutes() { return lockoutMinutes; }
    public void setLockoutMinutes(int v) { this.lockoutMinutes = v; }

    public List<String> getCorsAllowedOrigins() { return corsAllowedOrigins; }
    public void setCorsAllowedOrigins(List<String> v) { this.corsAllowedOrigins = v; }

    public String getUploadsDir() { return uploadsDir; }
    public void setUploadsDir(String v) { this.uploadsDir = v; }
}
