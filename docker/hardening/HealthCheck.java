import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;

/**
 * Lightweight container-local HTTP healthcheck for distroless eXist-db images.
 *
 * Replaces upstream's `org.exist.start.Main client --user guest` healthcheck,
 * which fails when RpcServlet useDefaultUser=false and spawns a full JVM
 * inheriting JAVA_TOOL_OPTIONS (-XX:MaxRAMPercentage=75.0) every 30s.
 *
 * Hits JMXServlet (/exist/status?c=instances) over container-internal 127.0.0.1
 * (JMXServlet denies non-loopback requests with 403), requiring no credentials
 * and no XQuery evaluation, and verifies both HTTP 2xx and OPERATIONAL status.
 */
public final class HealthCheck {
    private static final String DEFAULT_URL = "http://127.0.0.1:8080/exist/status?c=instances";
    private static final String EXPECTED_STATUS = "<jmx:Status>OPERATIONAL</jmx:Status>";
    private static final int TIMEOUT_MS = 3000;

    public static void main(String[] args) throws Exception {
        String target = args.length > 0 ? args[0] : DEFAULT_URL;
        HttpURLConnection conn = (HttpURLConnection) new URL(target).openConnection();
        conn.setRequestMethod("GET");
        conn.setConnectTimeout(TIMEOUT_MS);
        conn.setReadTimeout(TIMEOUT_MS);
        int code = conn.getResponseCode();
        if (code < 200 || code >= 300) {
            System.err.println("Unhealthy HTTP " + code + " from " + target);
            System.exit(1);
        }
        String body;
        try (InputStream in = conn.getInputStream()) {
            body = new String(in.readAllBytes(), StandardCharsets.UTF_8);
        }
        if (!body.contains(EXPECTED_STATUS)) {
            System.err.println("Unhealthy database status from " + target);
            System.exit(1);
        }
    }
}
