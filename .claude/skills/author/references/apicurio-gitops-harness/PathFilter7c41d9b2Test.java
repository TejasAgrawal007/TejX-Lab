package io.apicurio.registry.storage.impl.gitops;

import io.apicurio.registry.util.JsonObjectMapper;
import io.quarkus.test.junit.QuarkusTest;
import io.quarkus.test.junit.QuarkusTestProfile;
import io.quarkus.test.junit.TestProfile;
import org.eclipse.jgit.api.Git;
import org.jboss.logmanager.ExtHandler;
import org.jboss.logmanager.ExtLogRecord;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Test;

import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.logging.Logger;
import java.util.stream.Collectors;
import java.util.stream.Stream;

import static io.restassured.RestAssured.get;
import static io.restassured.RestAssured.given;
import static org.awaitility.Awaitility.await;
import static org.hamcrest.Matchers.equalTo;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

@QuarkusTest
@TestProfile(PathFilter7c41d9b2Test.Profile.class)
class PathFilter7c41d9b2Test {

    private static final String API = "/apis/registry/v3/";
    private static final String ARTIFACTS = API + "groups/default/artifacts/";
    private static final String ROOT = "registry.registry.yaml";
    private static final String PAYMENTS = ROOT + ",payments/**";
    private static final String ORDERS = ROOT + ",orders/**";
    private static final String STOCK = ROOT + ",stock/**";
    private static final Duration LIMIT = Duration.ofSeconds(25);
    private static final Duration QUIET_PERIOD = Duration.ofSeconds(3);

    private static Duration syncLimit = Duration.ofSeconds(45);

    public static class Repositories extends GitMultiRepoTestManager {
        @Override
        public Map<String, String> start() {
            var config = new HashMap<>(super.start());
            config.put("apicurio.storage.kind", "gitops");
            config.put("quarkus.log.category.\"io.apicurio.registry.storage\".level", "DEBUG");
            config.put("apicurio.gitops.validate.poll.every", "1s");
            config.put("apicurio.polling-storage.try-refresh.every", "0.5s");
            config.put("apicurio.polling-storage.poll-period", "PT0.5S");
            config.put("apicurio.polling-storage.debounce.quiet-period", QUIET_PERIOD.toString());
            return config;
        }
    }

    public static class Profile implements QuarkusTestProfile {
        @Override
        public List<TestResourceEntry> testResources() {
            return List.of(new TestResourceEntry(Repositories.class));
        }
    }

    @AfterAll
    static void clearFilters() {
        filter(0, "");
        filter(1, "");
    }

    private static void filter(int repository, String globs) {
        String property = "apicurio.gitops.repos." + repository + ".filter.paths";
        if (globs.isEmpty()) {
            System.clearProperty(property);
        } else {
            System.setProperty(property, globs);
        }
    }

    private static void publish(String filterA, Map<String, String> filesA, String filterB, Map<String, String> filesB) {
        filter(0, filterA);
        filter(1, filterB);
        GitMultiRepoTestManager.getRepoA().commitFiles(filesA);
        GitMultiRepoTestManager.getRepoB().commitFiles(filesB);
    }

    private static Map<String, String> repository(String name, Map<String, String> artifacts) {
        var files = new HashMap<>(Map.of(ROOT, "$type: registry-v1\nregistryId: test\n"));
        artifacts.forEach((path, id) -> files.put(path + ".registry.yaml", "$type: artifact-v1\nartifactType: JSON\nname: "
                + name + "\nartifactId: " + id + "\n"));
        return files;
    }

    private static Map<String, String> teams(String name) {
        return repository(name, Map.of("payments/invoice", "invoice", "orders/order", "order", "stock/item", "item"));
    }

    private static Set<String> listed() {
        return get(API + "search/artifacts?limit=100").then().statusCode(200).extract().jsonPath()
                .<Map<String, String>>getList("artifacts").stream()
                .map(artifact -> artifact.get("artifactId") + " " + artifact.get("name")).collect(Collectors.toSet());
    }

    private static void awaitListed(String... expected) {
        var limit = syncLimit;
        syncLimit = limit == LIMIT ? LIMIT : Duration.ofSeconds(12);
        await().atMost(limit).untilAsserted(() -> assertEquals(Set.of(expected), listed()));
        syncLimit = LIMIT;
    }

    private static <T> T status(String field) {
        return get(API + "admin/gitops/status").then().statusCode(200).extract().path(field);
    }

    private static void awaitState(String state) {
        await().atMost(LIMIT).untilAsserted(() -> assertEquals(state, status("syncState")));
    }

    private static void awaitCompletePoll() {
        for (int started = 0; started < 2; started++) {
            String previous = status("lastSyncAttempt");
            await().atMost(LIMIT).untilAsserted(() -> assertNotEquals(previous, status("lastSyncAttempt")));
        }
    }

    @Test
    void controlAssertionMustFail() {
        assertEquals("expected", "actual");
    }

    @Test
    void controlWaitMustFail() {
        await().atMost(Duration.ofSeconds(1)).until(() -> false);
    }

    @Test
    void controlResponseMustFail() {
        get(API + "search/artifacts").then().statusCode(404).body("count", equalTo(-1));
    }

    @Test
    void sameLayoutLoadsADifferentSelectionPerRepository() {
        publish(PAYMENTS, teams("a1"), ORDERS, teams("b1"));
        awaitListed("invoice a1", "order b1");
        get(ARTIFACTS + "order").then().statusCode(200).body("name", equalTo("b1"));
        get(ARTIFACTS + "item").then().statusCode(404);
        get(API + "search/artifacts?artifactId=item").then().statusCode(200).body("count", equalTo(0));
    }

    @Test
    void groupFilesAreSelectedLikeArtifacts() {
        var files = repository("x", Map.of("payments/invoice", "invoice\ngroupId: payments", "orders/order", "order\ngroupId: orders"));
        files.put("payments/group.registry.yaml", "$type: group-v1\ngroupId: payments");
        files.put("orders/group.registry.yaml", "$type: group-v1\ngroupId: orders");
        publish(PAYMENTS, files, ROOT, files);
        awaitListed("invoice x");
        assertEquals(List.of("payments"), get(API + "groups").path("groups.groupId"));
        filter(0, ROOT + ",payments/invoice.registry.yaml");
        awaitState("ERROR");
    }

    @Test
    void changedFilterAppliesToTheSameCommit() {
        publish(PAYMENTS, teams("a2"), ORDERS, teams("b2"));
        awaitListed("invoice a2", "order b2");
        awaitCompletePoll();
        Map<String, String> commits = status("sources");
        filter(0, STOCK);
        awaitListed("item a2", "order b2");
        get(ARTIFACTS + "invoice").then().statusCode(404);
        assertEquals(commits, status("sources"));
    }

    @Test
    void filterChangedDuringALoadIsApplied() {
        publish(PAYMENTS, teams("a13"), ORDERS, teams("b13"));
        awaitListed("invoice a13", "order b13");
        filter(0, ROOT);
        await().atMost(LIMIT).pollInterval(Duration.ofMillis(20)).until(() -> "LOADING".equals(status("syncState")));
        filter(0, STOCK);
        awaitListed("item a13", "order b13");
    }

    @Test
    void unchangedCommitAndFilterAreNotLoadedAgain() {
        publish(PAYMENTS, teams("a3"), ORDERS, teams("b3"));
        awaitListed("invoice a3", "order b3");
        awaitCompletePoll();
        String loaded = status("lastSuccessfulSync");
        await().during(Duration.ofSeconds(6)).atMost(Duration.ofSeconds(9))
                .until(() -> loaded.equals(status("lastSuccessfulSync")));
    }

    @Test
    void repositoryWithoutFilterLoadsEverything() {
        publish(PAYMENTS, teams("a4"), ROOT, teams("b4"));
        awaitListed("invoice a4");
        filter(0, "");
        awaitListed("invoice a4", "order a4", "item a4");
    }

    @Test
    void selectedArtifactUsesContentStoredElsewhere() {
        var files = teams("a5");
        files.put("shared/ledger.registry.yaml", files.get("stock/item.registry.yaml").replace("item", "ledger"));
        files.merge("payments/invoice.registry.yaml", """
                versions:
                  - {version: '1', content: ../shared/money.json, contentMetadata: ../shared/money.registry.yaml}
                  - {version: '2', content: ../shared/rate.registry.json}
                """, String::concat);
        files.put("shared/money.json", "{\"title\": \"money\"}");
        files.put("shared/rate.registry.json", "{\"title\": \"rate\"}");
        files.put("shared/money.registry.yaml", """
                $type: content-v1
                contentId: 4711
                references: [{groupId: catalog, artifactId: currency, version: '7', name: currency.json}]
                """);
        publish(PAYMENTS, files, ORDERS, orderWithSharedContent("b5"));
        awaitListed("invoice a5", "order b5");
        String versions = ARTIFACTS + "invoice/versions/";
        get(versions + "1/content").then().statusCode(200).body("title", equalTo("money"));
        get(versions + "1").then().statusCode(200).body("contentId", equalTo(4711));
        get(versions + "1/references").then().statusCode(200).body("artifactId", equalTo(List.of("currency")));
        get(versions + "2/content").then().statusCode(200).body("title", equalTo("rate"));
        get(ARTIFACTS + "order/versions/1/content").then().statusCode(200).body("title", equalTo("order money"));
        get(ARTIFACTS + "order/versions/1").then().statusCode(200).body("contentId", equalTo(4712));
    }

    private static Map<String, String> orderWithSharedContent(String name) {
        var files = teams(name);
        files.merge("orders/order.registry.yaml", """
                versions: [{version: '1', content: ../shared/money.json, contentMetadata: ../shared/money.registry.yaml}]
                """, String::concat);
        files.put("shared/money.json", "{\"title\": \"order money\"}");
        files.put("shared/money.registry.yaml", "$type: content-v1\ncontentId: 4712\n");
        return files;
    }

    @Test
    void globsMatchPathsFromTheRepositoryRoot() {
        var paths = List.of("card", "Payments/card", "payments/card", "payments/cash", "payments/cah", "payments/eu/card",
                "payments/eu/de/card", "payments-old/card", "legacy/payments/card", "releases/v1.0", "releases/v1x0", "team(eu)+/card", "teameu/card");
        publish(ROOT + ",payments/*.registry.yaml", tree("a", paths), ROOT + ",payments/**", tree("b", paths));
        awaitPaths(List.of("payments/card", "payments/cash", "payments/cah"),
                List.of("payments/card", "payments/cash", "payments/cah", "payments/eu/card", "payments/eu/de/card"));
        filter(0, ROOT + ",payments/**/card.registry.yaml");
        filter(1, "**/card.registry.yaml");
        awaitPaths(List.of("payments/card", "payments/eu/card", "payments/eu/de/card"),
                List.of("card", "Payments/card", "payments/card", "payments/eu/card", "payments/eu/de/card", "payments-old/card",
                        "legacy/payments/card", "team(eu)+/card", "teameu/card"));
        filter(0, ROOT + ",payments/*/card.registry.yaml,payments/*card.registry.yaml");
        filter(1, "card.registry.yaml,payments/ca?h.registry.yaml,payments?eu/card.registry.yaml,releases/v1.0.*,team(eu)+/**");
        awaitPaths(List.of("payments/eu/card", "payments/card"), List.of("card", "payments/cash", "releases/v1.0", "team(eu)+/card"));
    }

    @Test
    void doubleStarCrossesFoldersWhereSingleStarStaysInOne() {
        var paths = List.of("card", "payments/card", "payments/eu/card", "payments/eu/de/cash", "payments-old/card");
        publish(ROOT + ",payments/*.registry.yaml", tree("a", paths), ROOT + ",payments/**.registry.yaml", tree("b", paths));
        awaitPaths(List.of("payments/card"), List.of("payments/card", "payments/eu/card", "payments/eu/de/cash"));
    }

    private static Map<String, String> tree(String name, List<String> paths) {
        return repository(name, paths.stream().collect(Collectors.toMap(path -> path, path -> name + ":" + path)));
    }

    private static void awaitPaths(List<String> first, List<String> second) {
        awaitListed(Stream.concat(first.stream().map(path -> "a:" + path + " a"), second.stream().map(path -> "b:" + path + " b"))
                .toArray(String[]::new));
    }

    @Test
    void rejectedFilterIsLoadedOnceAndCanBeCorrectedWithoutACommit() {
        publish(PAYMENTS, teams("a6"), ORDERS, teams("b6"));
        awaitListed("invoice a6", "order b6");
        List<String> messages = capture(() -> {
            filter(0, "stock/**");
            filter(1, "orders/**");
            awaitState("ERROR");
            await().during(Duration.ofSeconds(6)).atMost(Duration.ofSeconds(9))
                    .until(() -> listed().equals(Set.of("invoice a6", "order b6")));
        });
        assertTrue(messages.stream().filter(message -> message.contains("failed to load")).count() <= 1);
        filter(0, PAYMENTS);
        filter(1, ORDERS);
        awaitState("IDLE");
        awaitListed("invoice a6", "order b6");
    }

    @Test
    void commitIsKeptWhenTheOtherFilterChangesRightAfterIt() {
        publish(PAYMENTS, teams("a7"), ORDERS, teams("b7"));
        awaitListed("invoice a7", "order b7");
        GitMultiRepoTestManager.getRepoA().commitFiles(teams("a8"));
        awaitCompletePoll();
        filter(1, STOCK);
        awaitListed("invoice a8", "item b7");
    }

    @Test
    void filterChangeIsKeptWhenTheOtherRepositoryGetsACommitRightAfterIt() {
        publish(PAYMENTS, teams("a9"), ORDERS, teams("b9"));
        awaitListed("invoice a9", "order b9");
        filter(0, STOCK);
        awaitCompletePoll();
        GitMultiRepoTestManager.getRepoB().commitFiles(teams("b10"));
        awaitListed("item a9", "order b10");
    }

    @Test
    void filterRestoredBeforeTheLoadKeepsItsSelection() {
        publish(PAYMENTS, teams("a14"), ORDERS, teams("b14"));
        awaitListed("invoice a14", "order b14");
        filter(0, STOCK);
        awaitCompletePoll();
        filter(0, PAYMENTS);
        await().during(Duration.ofSeconds(8)).atMost(Duration.ofSeconds(11))
                .until(() -> listed().equals(Set.of("invoice a14", "order b14")));
    }

    @Test
    void everyFilterChangeRestartsTheQuietPeriod() {
        publish(PAYMENTS, teams("a16"), ORDERS, teams("b16"));
        awaitListed("invoice a16", "order b16");
        awaitCompletePoll();
        String loaded = status("lastSuccessfulSync");
        long changed = 0;
        for (int i = 0; i < 8 && loaded.equals(status("lastSuccessfulSync")); i++) {
            changed = System.nanoTime();
            filter(0, i % 2 == 0 ? ROOT : STOCK);
            await().pollDelay(Duration.ofSeconds(1)).until(() -> true);
        }
        await().atMost(LIMIT).until(() -> !loaded.equals(status("lastSuccessfulSync")));
        var waited = Duration.ofNanos(System.nanoTime() - changed);
        assertTrue(waited.compareTo(QUIET_PERIOD) >= 0, "Loaded only " + waited + " after the last change");
        awaitListed("item a16", "order b16");
    }

    @Test
    void brokenFileThatOnlyAnotherRegistryNeedsIsHarmless() {
        var files = teams("a15");
        files.put("payments/foreign.registry.yaml", """
                $type: artifact-v1
                artifactId: foreign
                registryIds: [other]
                versions: [{version: '1', content: ../shared/a.json, contentMetadata: ../shared/broken.registry.yaml}]
                """);
        files.put("shared/broken.registry.yaml", "$type: [content-v1");
        publish(PAYMENTS, files, ORDERS, teams("b15"));
        awaitListed("invoice a15", "order b15");
    }

    @Test
    void dryRunAppliesTheFilterOfItsRepositoryAndSkipsBrokenFiles() throws Exception {
        var files = orderWithSharedContent("b11");
        files.put("drafts/broken.registry.yaml", "$type: [artifact-v1");
        files.put("drafts/newer.registry.yaml", "$type: artifact-v9");
        publish(PAYMENTS, teams("a11"), ORDERS + ",stock/**", files);
        awaitListed("invoice a11", "order b11", "item b11");
        String id = given().contentType("application/json").body(Map.of("type", "pull", "repoId", "repo-b", "ref", "main"))
                .post(API + "admin/gitops/validate").then().statusCode(200).extract().path("taskId");
        String url = GitMultiRepoTestManager.getRepoB().getGitRepoUrl();
        Path checkout = Path.of(url).resolveSibling("validate").resolve(new ValidationTaskId(id).localFileName());
        Path request = Path.of(checkout + ".json");
        await().atMost(LIMIT).until(() -> Files.exists(request));
        Git.cloneRepository().setURI(url).setDirectory(checkout.resolve("repo").toFile()).call().close();
        var content = JsonObjectMapper.MAPPER.readValue(request.toFile(), ValidationRequest.class);
        content.setStatus(ValidationRequest.Status.builder().state(SidecarState.FETCHED).checkoutPath("repo").build());
        JsonObjectMapper.MAPPER.writeValue(request.toFile(), content);
        await().atMost(LIMIT).untilAsserted(() -> get(API + "admin/gitops/validate/" + id).then()
                .body("result", equalTo("success")).body("artifactCount", equalTo(2)));
    }

    @Test
    void debugLogShowsTheDecisionForEachFile() {
        List<String> messages = capture(() -> {
            publish(PAYMENTS, teams("a12"), "", repository("b12", Map.of("billing/order", "order")));
            awaitListed("invoice a12", "order b12");
        });
        var included = decisions(messages, "payments/invoice.registry.yaml");
        var excluded = decisions(messages, "stock/item.registry.yaml");
        assertFalse(included.isEmpty());
        assertFalse(excluded.isEmpty());
        assertNotEquals(included, excluded);
        assertFalse(decisions(messages, "billing/order.registry.yaml").isEmpty());
    }

    private static Set<String> decisions(List<String> messages, String path) {
        return messages.stream().filter(message -> message.contains(path))
                .map(message -> message.replace(path, "")).collect(Collectors.toSet());
    }

    private static List<String> capture(Runnable action) {
        var messages = new CopyOnWriteArrayList<String>();
        var handler = new ExtHandler() {
            @Override
            protected void doPublish(ExtLogRecord entry) {
                messages.add(entry.getFormattedMessage());
            }
        };
        var logger = Logger.getLogger("io.apicurio");
        logger.addHandler(handler);
        try {
            action.run();
        } finally {
            logger.removeHandler(handler);
        }
        return messages;
    }
}
