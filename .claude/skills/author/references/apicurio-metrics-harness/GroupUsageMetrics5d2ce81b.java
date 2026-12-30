package io.apicurio.registry.metrics;

import java.time.Duration;
import java.util.List;
import java.util.regex.Pattern;
import java.util.stream.Stream;

import static io.restassured.RestAssured.given;
import static org.awaitility.Awaitility.await;
import static org.junit.jupiter.api.Assertions.assertEquals;

final class GroupUsageMetrics5d2ce81b {

    static final String REFRESH = "apicurio.storage.metrics.cache.check-period.ms";
    private static final String JSON = "{\"title\":\"%s\"}";

    private GroupUsageMetrics5d2ce81b() {
    }

    static void awaitUsage(int port, String group, Double... expected) {
        awaitUsage(Duration.ofSeconds(20), port, group, expected);
    }

    static void awaitUsage(Duration limit, int port, String group, Double... expected) {
        await().atMost(limit).pollInterval(Duration.ofMillis(250)).untilAsserted(
                () -> assertEquals(List.of(expected), read(scrape(port), group), "Usage of " + group));
    }

    static String scrape(int port) {
        return given().baseUri("http://localhost:" + port).basePath("").when().get("/metrics").then()
                .statusCode(200).extract().asString();
    }

    static List<Double> read(String scrape, String group) {
        return Stream.of("artifacts", "versions", "content_bytes")
                .flatMap(metric -> Pattern.compile("^storage_group_" + metric + "\\{(?:[^}]*,)?group_id=\""
                        + Pattern.quote(group) + "\"[^}]*} (\\S+)", Pattern.MULTILINE).matcher(scrape).results())
                .map(match -> Double.valueOf(match.group(1))).toList();
    }

    static String json(int length) {
        return JSON.formatted("x".repeat(length - JSON.formatted("").length()));
    }
}
