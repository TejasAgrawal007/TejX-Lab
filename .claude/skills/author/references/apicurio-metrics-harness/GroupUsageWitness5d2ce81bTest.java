package io.apicurio.registry.metrics;

import io.apicurio.registry.AbstractResourceTestBase;
import io.apicurio.registry.types.ArtifactType;
import io.apicurio.registry.types.ContentTypes;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.TestProfile;
import org.junit.jupiter.api.Test;

import java.util.List;

import static io.apicurio.registry.metrics.GroupUsageMetrics5d2ce81b.awaitUsage;
import static io.apicurio.registry.metrics.GroupUsageMetrics5d2ce81b.json;
import static io.apicurio.registry.metrics.GroupUsageMetrics5d2ce81b.read;
import static io.apicurio.registry.metrics.GroupUsageMetrics5d2ce81b.scrape;
import static org.junit.jupiter.api.Assertions.assertEquals;

@QuarkusTest
@TestProfile(GroupUsageScrape5d2ce81bTest.Profile.class)
class GroupUsageWitness5d2ce81bTest extends AbstractResourceTestBase {

    @Test
    void wrongExpectationIsReportedWithTheRealUsage() throws Exception {
        createArtifact("ledger", "orders", ArtifactType.JSON, json(40), ContentTypes.APPLICATION_JSON);
        awaitUsage(managementTestPort, "ledger", 1.0, 1.0, 40.0);
        assertEquals(List.of(1.0, 1.0, 41.0), read(scrape(managementTestPort), "ledger"), "Usage of ledger");
    }
}
