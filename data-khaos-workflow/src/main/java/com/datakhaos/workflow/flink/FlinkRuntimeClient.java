package com.datakhaos.workflow.flink;

import cn.hutool.crypto.digest.DigestUtil;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.HashMap;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;
import java.util.Optional;
import java.util.UUID;
import java.util.regex.Pattern;

@Component
public class FlinkRuntimeClient {
    private static final Pattern JOB_ID = Pattern.compile("[0-9a-f]{32}");
    private static final Pattern JAR_ID = Pattern.compile("[A-Za-z0-9][A-Za-z0-9_.-]{0,250}\\.jar");
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(3)).build();
    private final ObjectMapper json;
    private final String projectId;
    private final String sqlGateway;
    private final String jobManager;
    private final String clusterKey;
    private final Set<String> allowedJars;
    private final boolean simulate;
    /** 模拟模式下的伪运行：jobId -> [开始时间戳, 终态标记] */
    private final java.util.concurrent.ConcurrentHashMap<String, long[]> simJobs = new java.util.concurrent.ConcurrentHashMap<>();
    private final java.util.concurrent.ConcurrentHashMap<String, String> simNames = new java.util.concurrent.ConcurrentHashMap<>();

    public FlinkRuntimeClient(ObjectMapper json, @Value("${FLINK_RUN_PROJECT_ID:}") String projectId,
                              @Value("${FLINK_RUN_SQL_GATEWAY:}") String sqlGateway,
                              @Value("${FLINK_RUN_JOBMANAGER:}") String jobManager,
                              @Value("${FLINK_RUN_ALLOWED_JARS:}") String allowedJars,
                              @Value("${FLINK_RUN_SIMULATE:false}") boolean simulate) {
        this.json = json;
        this.projectId = projectId.strip();
        this.sqlGateway = endpoint(sqlGateway);
        this.jobManager = endpoint(jobManager);
        this.allowedJars = Arrays.stream(allowedJars.split(",")).map(String::strip).filter(id -> !id.isEmpty())
                .collect(Collectors.toUnmodifiableSet());
        if (!this.allowedJars.stream().allMatch(FlinkRuntimeClient::validJarId)) {
            throw new IllegalArgumentException("FLINK_RUN_ALLOWED_JARS 包含无效的 JAR ID");
        }
        this.simulate = simulate;
        this.clusterKey = DigestUtil.sha256Hex(this.projectId + "\n" + this.sqlGateway + "\n" + this.jobManager);
    }

    public boolean enabled(String project) {
        // 模拟模式：绑定项目即可执行，用于本地联调与验收（不连接真实集群）
        return bound(project) && (simulate || !sqlGateway.isEmpty());
    }

    public boolean bound(String project) {
        // 模拟模式只需绑定项目，不要求真实 JobManager
        return projectId.equals(project) && !projectId.isEmpty() && (simulate || !jobManager.isEmpty());
    }

    public boolean jarEnabled(String project) {
        return bound(project) && !allowedJars.isEmpty();
    }

    public static boolean validJarId(String value) {
        return value != null && JAR_ID.matcher(value).matches();
    }

    public boolean jarAllowed(String id) {
        return allowedJars.contains(id);
    }

    public void requireJar(String id) {
        if (!jarAllowed(id)) throw unavailable("JAR 未获准在当前集群运行");
        JsonNode files = call(jobManager, "GET", "/jars", null).path("files");
        if (!files.isArray()) throw unavailable("Flink 未返回 JAR 制品列表");
        for (JsonNode file : files) {
            if (id.equals(file.path("id").asText())) return;
        }
        throw unavailable("集群上找不到指定 JAR，请核对制品 ID");
    }

    public void submitJar(FlinkDefinition definition, String expectedJobId, String recoveryPath) {
        var jar = definition.jarJob();
        if (!jarAllowed(jar.jarId())) throw unavailable("JAR 未获准在当前集群运行");
        checkJobId(expectedJobId);
        Map<String, Object> payload = new HashMap<>();
        payload.put("jobId", expectedJobId);
        payload.put("entryClass", jar.entryClass());
        payload.put("programArgsList", jar.arguments());
        payload.put("parallelism", definition.parallelism());
        payload.put("flinkConfiguration", Map.of("execution.runtime-mode",
                definition.mode().name().toLowerCase(Locale.ROOT)));
        if (recoveryPath != null) {
            payload.put("savepointPath", recoveryPath);
            payload.put("allowNonRestoredState", false);
        }
        String accepted = call(jobManager, "POST", "/jars/" + jar.jarId() + "/run", payload, Duration.ofSeconds(22))
                .path("jobid").asText();
        if (!expectedJobId.equals(accepted)) throw unavailable("Flink 返回的运行 ID 不匹配");
    }

    public Optional<EngineJob> findById(String id) {
        if (simulate) return simState(id);
        checkJobId(id);
        JsonNode jobs = call(jobManager, "GET", "/jobs/overview", null).path("jobs");
        if (!jobs.isArray()) throw unavailable("Flink 未返回作业列表");
        for (JsonNode row : jobs) {
            if (id.equals(row.path("jid").asText())) return Optional.of(engine(id, row.path("state").asText()));
        }
        return Optional.empty();
    }

    public String clusterKey() {
        return clusterKey;
    }

    public String open(String name, String recoveryPath) {
        if (simulate) {
            String session = "sim-session-" + DigestUtil.sha256Hex(projectId + name).substring(0, 8);
            simNames.put(session, name);
            return session;
        }
        Map<String, String> properties = recoveryPath == null ? Map.of("table.dml-sync", "false")
                : Map.of("table.dml-sync", "false", "execution.state-recovery.path", recoveryPath);
        return handle(call(sqlGateway, "POST", "/v2/sessions",
                Map.of("sessionName", name, "properties", properties)), "sessionHandle");
    }

    private String execute(String session, String statement, long deadline) {
        return execute(session, statement, remaining(deadline));
    }

    private String execute(String session, String statement, Duration timeout) {
        return handle(call(sqlGateway, "POST", sessionPath(session) + "/statements",
                Map.of("statement", statement), timeout), "operationHandle");
    }

    public void awaitSetup(String session, String statement, long deadline) {
        awaitStatement(session, statement, deadline, "Flink 未通过准备语句校验");
    }

    public void awaitInsertPlan(String session, String insert, long deadline) {
        awaitStatement(session, "EXPLAIN PLAN FOR " + insert, deadline, "Flink 无法生成 INSERT 执行计划");
    }

    private void awaitStatement(String session, String statement, long deadline, String rejected) {
        if (simulate) return;
        String operation = execute(session, statement, deadline);
        String path = sessionPath(session) + "/operations/" + operation + "/status";
        while (before(deadline)) {
            String status = call(sqlGateway, "GET", path, null, remaining(deadline)).path("status").asText();
            if ("FINISHED".equals(status)) return;
            if ("ERROR".equals(status)) throw new RuntimeFailure(rejected, true);
            if (!"RUNNING".equals(status) && !"PENDING".equals(status) && !"INITIALIZED".equals(status)) {
                throw unavailable("Flink 返回非预期的 SQL 操作状态");
            }
            pause();
        }
        throw unavailable("Flink SQL 检查超时");
    }

    public String submitInsert(String session, String statement, long deadline) {
        if (simulate) {
            String op = "op-" + UUID.randomUUID();
            String id = jobIdOf(op);
            String name = simNames.values().stream().reduce((first, second) -> second).orElse("");
            simJobs.put(id, new long[]{System.currentTimeMillis()});
            simNames.put(id, name);
            return op;
        }
        Duration timeout;
        try {
            timeout = remaining(deadline);
        } catch (RuntimeFailure e) {
            throw new SubmitNotSent();
        }
        return execute(session, statement, timeout);
    }

    public Optional<String> awaitJobId(String session, String operation, long deadline) {
        if (simulate) return Optional.of(jobIdOf(operation));
        while (before(deadline)) {
            SubmissionResult result = submissionResult(session, operation, remaining(deadline));
            if (!result.pending()) {
                return result.jobId();
            }
            pause();
        }
        return Optional.empty();
    }

    public Optional<String> submittedJobId(String session, String operation) {
        if (simulate) return Optional.of(jobIdOf(operation));
        return submissionResult(session, operation, Duration.ofSeconds(4)).jobId();
    }

    private SubmissionResult submissionResult(String session, String operation, Duration timeout) {
        String path = sessionPath(session) + "/operations/" + normalizeHandle(operation) + "/result/0?rowFormat=JSON";
        JsonNode result = call(sqlGateway, "GET", path, null, timeout);
        String id = result.path("jobID").asText();
        if (!JOB_ID.matcher(id).matches()) {
            id = result.path("results").path("data").path(0).path("fields").path(0).asText();
        }
        if (JOB_ID.matcher(id).matches()) {
            return new SubmissionResult(Optional.of(id), false);
        }
        return new SubmissionResult(Optional.empty(), "NOT_READY".equals(result.path("resultType").asText()));
    }

    public Preview preview(String session, String query, long deadline) {
        if (simulate) {
            var values = List.<JsonNode>of(json.getNodeFactory().textNode("模拟网关：无真实数据输出"));
            return new Preview(List.of("note"), List.of(values), false);
        }
        var columns = new ArrayList<String>();
        var rows = new ArrayList<List<JsonNode>>();
        String operation = sessionPath(session) + "/operations/" + execute(session,
                "SELECT * FROM (" + query + ") AS dk_preview LIMIT 101", deadline);
        int page = 0;
        boolean ended = false;
        try {
            while (before(deadline)) {
                JsonNode result = call(sqlGateway, "GET", operation + "/result/" + page + "?rowFormat=JSON",
                        null, remaining(deadline));
                JsonNode payload = result.path("results");
                if (columns.isEmpty()) {
                    for (JsonNode column : payload.path("columns")) columns.add(column.path("name").asText());
                    if (columns.size() > 80) throw unavailable("调试结果最多支持 80 列");
                }
                for (JsonNode row : payload.path("data")) {
                    if (rows.size() == 100) return new Preview(columns, rows, true);
                    var values = new ArrayList<JsonNode>();
                    for (JsonNode value : row.path("fields")) values.add(previewCell(value));
                    rows.add(values);
                }
                switch (result.path("resultType").asText()) {
                    case "EOS":
                        ended = true;
                        return new Preview(columns, rows, false);
                    case "PAYLOAD":
                        page++;
                        break;
                    case "NOT_READY":
                        pause();
                        break;
                    default:
                        throw unavailable("Flink 未返回有效调试结果");
                }
            }
            throw unavailable("查询调试超时，请缩小输入范围");
        } finally {
            if (!ended) {
                try {
                    call(sqlGateway, "POST", operation + "/cancel", Map.of());
                } catch (RuntimeFailure ignored) {
                    // The caller also closes the isolated gateway session.
                }
            }
        }
    }

    private JsonNode previewCell(JsonNode node) {
        if (node.isNull() || node.isBoolean() || node.isNumber()) return node;
        String value = node.isTextual() ? node.asText() : node.toString();
        return json.getNodeFactory().textNode(value.length() <= 2048 ? value : value.substring(0, 2048) + "…");
    }

    public record Preview(List<String> columns, List<List<JsonNode>> rows, boolean truncated) {}

    public void close(String session) {
        if (simulate) return;
        call(sqlGateway, "DELETE", sessionPath(session), null);
    }

    public Optional<EngineJob> findByName(String name) {
        if (simulate) { var id = simNames.entrySet().stream().filter(e -> name.equals(e.getValue())).map(java.util.Map.Entry::getKey).findFirst().orElse(null); return id == null ? Optional.empty() : simState(id); }
        JsonNode jobs = call(jobManager, "GET", "/jobs/overview", null).path("jobs");
        if (!jobs.isArray()) throw unavailable("Flink 未返回作业列表");
        EngineJob found = null;
        for (JsonNode row : jobs) {
            if (name.equals(row.path("name").asText())) {
                if (found != null) throw unavailable("Flink 返回多个同名运行，需人工核查");
                found = engine(row.path("jid").asText(), row.path("state").asText());
            }
        }
        return Optional.ofNullable(found);
    }

    public EngineJob job(String id) {
        if (simulate) return simState(id).orElseThrow(() -> unavailable("模拟运行不存在"));
        checkJobId(id);
        JsonNode node = call(jobManager, "GET", "/jobs/" + id, null);
        return engine(node.path("jid").asText(), node.path("state").asText());
    }

    public FlinkCheckpointView checkpoints(String id) {
        checkJobId(id);
        return FlinkCheckpointView.from(call(jobManager, "GET", "/jobs/" + id + "/checkpoints", null));
    }

    public FlinkPressureSample pressure(String id) {
        return FlinkPressureSample.from(jobDetails(id), System.currentTimeMillis());
    }

    public FlinkMetricsView metrics(String id, String vertexId) {
        var vertices = FlinkMetricsView.vertices(jobDetails(id));
        var selected = vertices.stream()
                .filter(vertex -> vertexId == null || vertex.id().equals(vertexId))
                .findFirst().orElse(null);
        FlinkMetricsView.Sample sample = null;
        if (selected != null && "RUNNING".equals(selected.status())) {
            String metricsPath = metricsPath(id, selected.id());
            // Flink 1.20 may return an empty result if any requested metric is absent.
            var metrics = FlinkMetricsView.availableMetrics(call(jobManager, "GET", metricsPath, null));
            if (!metrics.get().isEmpty()) {
                var snapshot = call(jobManager, "GET", metricsPath + "?get=" + metrics.get()
                        + "&agg=sum,avg,max,min", null);
                sample = FlinkMetricsView.sample(snapshot, metrics.operatorMetricsTruncated());
            }
        }
        return new FlinkMetricsView(vertices, selected == null ? null : selected.id(),
                sample);
    }

    /**
     * 采集每个运行中算子的累计进出记录数，供管道阶段计数对账使用。
     * 与 per-second 速率不同，numRecordsIn/Out 是累计计数器，可以做相邻阶段的差值断言。
     */
    public List<StageCount> stageCounts(String jobId) {
        JsonNode job = jobDetails(jobId);
        List<StageCount> counts = new ArrayList<>();
        // JobDetails 的 vertices 按拓扑顺序返回（Flink REST 契约），据此记录阶段序号，
        // 让质量侧不必依赖采样 SQL 的 ORDER BY 就能按管道顺序对账。
        int order = 0;
        for (JsonNode vertex : job.path("vertices")) {
            if (!"RUNNING".equals(vertex.path("status").asText())) continue;
            String vertexId = vertex.path("id").asText();
            String path = metricsPath(jobId, vertexId) + "?get=numRecordsIn,numRecordsOut&agg=sum";
            JsonNode metrics = call(jobManager, "GET", path, null);
            Long in = sumMetric(metrics, "numRecordsIn");
            Long out = sumMetric(metrics, "numRecordsOut");
            if (in == null || out == null) continue;
            counts.add(new StageCount(vertexId, vertex.path("name").asText(vertexId), in, out, order++));
        }
        return counts;
    }

    /** Flink 1.20 的聚合指标首项是 sum；找不到目标指标时返回 null，避免把缺失当 0。 */
    private static Long sumMetric(JsonNode metrics, String name) {
        if (!metrics.isArray()) return null;
        for (JsonNode metric : metrics) {
            String id = metric.path("id").asText();
            if (id.contains(name) && !id.contains("PerSecond")) {
                return metric.path("value").asLong();
            }
        }
        return null;
    }

    /** stageOrder 为作业拓扑中的相对次序，用于质量侧还原管道上游→下游。 */
    public record StageCount(String vertexId, String stage, long recordsIn, long recordsOut, int stageOrder) {}

    public Optional<FlinkEventTimeSample> eventTime(String jobId, String vertexId) {
        checkJobId(vertexId);
        JsonNode job = jobDetails(jobId);
        for (JsonNode vertex : job.path("vertices")) {
            if (!vertexId.equals(vertex.path("id").asText())) continue;
            JsonNode metrics = json.createArrayNode();
            if ("RUNNING".equals(job.path("state").asText()) && "RUNNING".equals(vertex.path("status").asText())) {
                String path = metricsPath(jobId, vertexId);
                metrics = call(jobManager, "GET", path + "?get=currentInputWatermark&agg=min", null);
                if (!metrics.isArray()) throw unavailable("Flink 未返回有效水位线样本");
            }
            return Optional.of(FlinkEventTimeSample.from(vertex, metrics, Instant.now()));
        }
        return Optional.empty();
    }

    public KafkaReading kafkaLag(String jobId, String vertexId) {
        JsonNode job = jobDetails(jobId);
        String state = job.path("state").asText();
        var vertex = FlinkMetricsView.vertices(job).stream().filter(v -> v.id().equals(vertexId)).findFirst().orElse(null);
        if (!"RUNNING".equals(state) || vertex == null || !"RUNNING".equals(vertex.status())) {
            return new KafkaReading(state, null, false, null);
        }
        String path = metricsPath(jobId, vertex.id());
        var request = FlinkMetricsView.kafkaMetrics(call(jobManager, "GET", path, null));
        if (request.operatorMetricsTruncated() || request.get().isEmpty()) {
            return new KafkaReading(state, vertex.name(), false, null);
        }
        var values = call(jobManager, "GET", path + "?get=" + request.get() + "&agg=max", null);
        return new KafkaReading(state, vertex.name(), true, FlinkMetricsView.kafkaLag(values, request));
    }

    private JsonNode jobDetails(String id) {
        checkJobId(id);
        JsonNode job = call(jobManager, "GET", "/jobs/" + id, null);
        if (!id.equals(job.path("jid").asText()) || !job.path("vertices").isArray()) {
            throw unavailable("Flink 未返回有效执行图");
        }
        return job;
    }

    private String metricsPath(String id, String vertex) {
        return "/jobs/" + id + "/vertices/" + vertex + "/subtasks/metrics";
    }

    public record KafkaReading(String jobState, String vertexName, boolean supported, Long lag) {}

    public void cancel(String id) {
        if (simulate) { simTerminal(id); return; }
        checkJobId(id);
        call(jobManager, "PATCH", "/jobs/" + id + "?mode=cancel", null);
    }

    public boolean readyToStop(String id) {
        if (simulate) return false;
        JsonNode details = jobDetails(id);
        if (!id.equals(details.path("jid").asText()) || !"RUNNING".equals(details.path("state").asText())) {
            return false;
        }
        JsonNode vertices = details.path("vertices");
        if (!vertices.isArray() || vertices.isEmpty()) return false;
        boolean running = false;
        for (JsonNode vertex : vertices) {
            int parallelism = vertex.path("parallelism").asInt(0);
            JsonNode tasks = vertex.path("tasks");
            int started = tasks.path("RUNNING").asInt();
            if (parallelism <= 0 || started + tasks.path("FINISHED").asInt() != parallelism) return false;
            running |= started > 0;
        }
        return running;
    }

    public void stopWithSavepoint(String id, String triggerId) {
        if (simulate) { simTerminal(id); return; }
        checkJobId(id);
        checkJobId(triggerId);
        String actual = call(jobManager, "POST", "/jobs/" + id + "/stop",
                Map.of("drain", false, "formatType", "CANONICAL", "triggerId", triggerId)).path("request-id").asText();
        if (!triggerId.equals(actual)) throw unavailable("Flink 未确认保存点请求标识");
    }

    public Savepoint savepoint(String id, String triggerId) {
        if (simulate) return new Savepoint(true, null);
        checkJobId(id);
        checkJobId(triggerId);
        JsonNode result = call(jobManager, "GET", "/jobs/" + id + "/savepoints/" + triggerId, null);
        String status = result.path("status").path("id").asText();
        if ("IN_PROGRESS".equals(status)) return new Savepoint(false, null);
        if (!"COMPLETED".equals(status)) throw unavailable("Flink 未返回保存点状态");
        String location = result.path("operation").path("location").asText();
        if (location.length() > 2048 || location.contains("\n") || location.contains("\r")) {
            throw unavailable("Flink 保存点地址无效");
        }
        return new Savepoint(true, location.isBlank() ? null : location);
    }


    private static final long SIM_SECONDS = 4L;

    /** 由操作句柄导出稳定伪 Job ID（32 位十六进制）。 */
    private String jobIdOf(String operation) {
        return DigestUtil.sha256Hex(projectId + "\n" + operation).replaceAll("[^0-9a-f]", "").substring(0, 32);
    }

    private Optional<EngineJob> simState(String id) {
        checkJobId(id);
        long[] start = simJobs.get(id);
        if (start == null) return Optional.empty();
        boolean finished = start.length > 1;
        if (!finished && System.currentTimeMillis() - start[0] > SIM_SECONDS * 1000) {
            simJobs.put(id, new long[]{start[0], 1});
            finished = true;
        }
        return Optional.of(engine(id, finished ? "FINISHED" : "RUNNING"));
    }

    private void simTerminal(String id) {
        long[] start = simJobs.get(id);
        if (start != null) simJobs.put(id, new long[]{start[0], 1});
    }

    private EngineJob engine(String id, String status) {
        checkJobId(id);
        if (!status.matches("[A-Z_]{1,24}")) throw unavailable("Flink 未返回有效作业状态");
        return new EngineJob(id, status);
    }

    private void checkJobId(String id) {
        if (id == null || !JOB_ID.matcher(id).matches()) throw unavailable("Flink 未返回有效作业 ID");
    }

    private String handle(JsonNode node, String key) {
        return normalizeHandle(node.path(key).asText());
    }

    private String normalizeHandle(String value) {
        try {
            return UUID.fromString(value).toString();
        } catch (IllegalArgumentException e) {
            throw unavailable("Flink Gateway 未返回有效操作标识");
        }
    }

    private String sessionPath(String handle) {
        return "/v2/sessions/" + normalizeHandle(handle);
    }

    private JsonNode call(String base, String method, String path, Object input) {
        return call(base, method, path, input, Duration.ofSeconds(4));
    }

    private JsonNode call(String base, String method, String path, Object input, Duration timeout) {
        try {
            HttpRequest.BodyPublisher body = input == null ? HttpRequest.BodyPublishers.noBody()
                    : HttpRequest.BodyPublishers.ofByteArray(json.writeValueAsBytes(input));
            var request = HttpRequest.newBuilder(URI.create(base + path)).timeout(timeout)
                    .header("Content-Type", "application/json").method(method, body).build();
            HttpResponse<String> response = http.send(request, HttpResponse.BodyHandlers.ofString());
            if (response.statusCode() < 200 || response.statusCode() >= 300) {
                throw unavailable("Flink 请求失败（HTTP " + response.statusCode() + "）");
            }
            return response.body().isBlank() ? json.createObjectNode() : json.readTree(response.body());
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw unavailable("等待 Flink 时请求被中断");
        } catch (IOException e) {
            throw unavailable("无法连接 Flink 或读取响应");
        }
    }

    private static String endpoint(String raw) {
        String text = raw.strip().replaceFirst("/+$", "");
        if (text.isEmpty()) return text;
        URI uri = URI.create(text);
        if (!("http".equals(uri.getScheme()) || "https".equals(uri.getScheme())) || uri.getHost() == null
                || uri.getRawUserInfo() != null || uri.getRawQuery() != null || uri.getRawFragment() != null
                || !uri.getPath().isEmpty()) {
            throw new IllegalArgumentException("Flink 运行地址须为不带凭据和路径的 HTTP(S) 地址");
        }
        return text;
    }

    private static Duration remaining(long deadline) {
        long nanos = deadline - System.nanoTime();
        if (nanos <= 0) throw unavailable("Flink SQL 操作超时");
        return Duration.ofNanos(Math.min(nanos, Duration.ofSeconds(4).toNanos()));
    }

    private static boolean before(long deadline) {
        return System.nanoTime() - deadline < 0;
    }

    private static void pause() {
        try {
            Thread.sleep(150);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw unavailable("等待 Flink 时请求被中断");
        }
    }

    private static RuntimeFailure unavailable(String message) {
        return new RuntimeFailure(message);
    }

    private record SubmissionResult(Optional<String> jobId, boolean pending) {}

    public static final class SubmitNotSent extends RuntimeFailure {
        private SubmitNotSent() {
            super("提交时限已用尽，未发送作业写入语句");
        }
    }

    public record Savepoint(boolean completed, String location) {}

    public record EngineJob(String id, String status) {}

    public static class RuntimeFailure extends RuntimeException {
        private final boolean statementRejected;

        public RuntimeFailure(String message) {
            this(message, false);
        }

        public RuntimeFailure(String message, boolean statementRejected) {
            super(message);
            this.statementRejected = statementRejected;
        }

        public boolean statementRejected() {
            return statementRejected;
        }
    }
}
