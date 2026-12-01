#!/usr/bin/env python3
"""Run the isolated MySQL–Kafka–Flink acceptance scenario."""
import argparse
from datetime import date, datetime, time as clock_time, timedelta, timezone
import json
import os
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile
import time
import urllib.request
import uuid
from zoneinfo import ZoneInfo

LAB = Path(__file__).resolve().parent
TOPIC = "orders.ods.v1"
REFUNDS_TOPIC = "order-refunds.ods.v1"
REFUND_COLUMNS = "refund_id,order_id,amount_cents,reason,change_version"
FLINK_SUBMIT_TIMEOUT = 360


def run(command, *, stdin=None, timeout=45):
    completed = subprocess.run(command, input=stdin, text=True, capture_output=True, timeout=timeout)
    if completed.returncode:
        raise RuntimeError(f"{command[:4]} exited {completed.returncode}\n{completed.stdout}\n{completed.stderr}")
    return completed.stdout.strip()


def wait_for(description, predicate, seconds=100):
    until = time.monotonic() + seconds
    last = None
    while time.monotonic() < until:
        try:
            if value := predicate():
                return value
        except (OSError, RuntimeError, KeyError, ValueError, subprocess.TimeoutExpired) as error:
            last = error
        time.sleep(1)
    raise RuntimeError(f"Timed out: {description}. Last error: {last}")


def business_day_bounds(business_day):
    zone = ZoneInfo("Asia/Shanghai")
    epoch = datetime(1970, 1, 1, tzinfo=timezone.utc)
    start = datetime.combine(business_day, clock_time.min, tzinfo=zone)
    end = datetime.combine(business_day, clock_time.max, tzinfo=zone)
    millisecond = timedelta(milliseconds=1)
    return (start - epoch) // millisecond, (end - epoch) // millisecond


def ads_differences(rows):
    outputs = {"stream": {}, "batch": {}}
    for row in rows:
        source, biz_day, region, count, amount = json.loads(row)
        outputs[source][(biz_day, region)] = {"paid_order_count": count, "gmv_cents": int(amount)}
    stream, batch = outputs["stream"], outputs["batch"]
    differences = []
    for biz_day, region in sorted(stream.keys() | batch.keys()):
        key = (biz_day, region)
        actual, expected = stream.get(key), batch.get(key)
        if actual == expected:
            continue
        if actual is None:
            reason = "missing_stream"
        elif expected is None:
            reason = "missing_batch"
        else:
            reason = "value_mismatch"
        differences.append({
            "biz_date": biz_day,
            "region": region,
            "stream": actual,
            "batch": expected,
            "difference": reason,
        })
    return {"stream_keys": len(stream), "batch_keys": len(batch), "differences": differences}


class Lab:
    def __init__(self, project):
        self.command = ["docker", "compose", "-p", project, "-f", str(LAB / "compose.yml")]
        self.rest_url = None

    def compose(self, *args, stdin=None, timeout=45):
        return run([*self.command, *args], stdin=stdin, timeout=timeout)

    def mysql(self, sql, *, raw=False):
        flags = ["--raw"] if raw else []
        return self.compose("exec", "-T", "mysql", "sh", "-ec",
                            'export MYSQL_PWD="$MYSQL_ROOT_PASSWORD"; exec mysql --protocol=TCP -h127.0.0.1 '
                            '--connect-timeout=5 --default-character-set=utf8mb4 -uroot -NB "$@"',
                            "mysql", *flags,
                            stdin="SET time_zone = '+00:00';\n" + sql)

    def kafka(self, tool, *args, stdin=None):
        return self.compose("exec", "-T", "kafka", f"/opt/kafka/bin/kafka-{tool}.sh",
                            "--bootstrap-server", "kafka:9092", *args, stdin=stdin, timeout=120)

    def rest(self, path):
        with urllib.request.urlopen(self.rest_url + path, timeout=5) as response:
            return json.load(response)

    def setup(self, *, multi_table=False):
        self.compose("up", "-d", "--no-build", timeout=400)
        # The entrypoint's temporary server does not expose TCP during initialization.
        wait_for("MySQL schema and fixture",
                 lambda: self.mysql("SELECT COUNT(*) FROM orders_source.orders;") == "3", seconds=300)
        topics = (TOPIC, REFUNDS_TOPIC) if multi_table else (TOPIC,)
        for topic in topics:
            wait_for(f"Kafka topic {topic}", lambda: self.kafka("topics", "--create", "--if-not-exists",
                                                               "--topic", topic, "--partitions", "1",
                                                               "--replication-factor", "1",
                                                               "--config", "cleanup.policy=delete") is not None, seconds=250)
        self.rest_url = "http://" + self.compose("port", "jobmanager", "8081")
        slots_needed = 3 if multi_table else 2
        wait_for("Flink task slots", lambda: self.rest("/overview")["slots-total"] >= slots_needed)

    def submit(self, *, multi_table=False):
        definition = "orders-multitable-cdc.yaml" if multi_table else "orders-cdc.yaml"
        cdc_name = "Orders and refunds MySQL CDC" if multi_table else "Orders MySQL CDC"
        self.compose("exec", "-T", "jobmanager", "env", "FLINK_HOME=/opt/flink", "bash",
                     "/cdc/bin/flink-cdc.sh", f"/lab/{definition}", timeout=FLINK_SUBMIT_TIMEOUT)
        cdc = self.job(cdc_name)
        self.submit_sql("warehouse.sql")
        warehouse = self.job("Orders realtime warehouse")
        jobs = [cdc, warehouse]
        if multi_table:
            self.submit_sql("refunds.sql")
            jobs.append(self.job("Orders refund details"))
        return jobs

    def submit_sql(self, filename, *, run_id=None):
        script = (LAB / filename).read_text(encoding="utf-8")
        if run_id:
            script = script.replace("@@RUN_ID@@", run_id)
        shared = (LAB / "paid-order-views.sql").read_text(encoding="utf-8")
        script = script.replace("-- INCLUDE paid-order-views.sql", shared.rstrip())
        output = self.compose("exec", "-T", "jobmanager", "sh", "-ec",
                              """input=$(mktemp); trap 'rm -f "$input"' EXIT; cat > "$input"; /opt/flink/bin/sql-client.sh -f "$input" """,
                              stdin=script, timeout=FLINK_SUBMIT_TIMEOUT)
        if "[ERROR]" in output:
            tail = "\n".join(output.splitlines()[-25:])
            raise RuntimeError(f"{filename}: Flink SQL Client reported an error\n{tail}")
        return output

    def reconcile_batch(self, business_day=None, *, publish=False):
        if publish and business_day is not None:
            raise ValueError("Publishing requires a full reconciliation")
        run_id = uuid.uuid4().hex
        snapshot = f"orders_serving.batch_snapshot_{run_id}"
        batch = f"orders_serving.batch_ads_{run_id}"
        where = ""
        if business_day is not None:
            start, end = business_day_bounds(business_day)
            where = f"WHERE paid_epoch_ms BETWEEN {start} AND {end}"

        if self.rest_url is None:
            self.rest_url = "http://" + self.compose("port", "jobmanager", "8081")

        try:
            self.mysql(f"""
                CREATE TABLE {snapshot} LIKE orders_source.orders;
                CREATE TABLE {batch} LIKE orders_serving.ads_region_day_batch;
                INSERT INTO {snapshot} SELECT * FROM orders_source.orders {where};
            """)
            self.submit_sql("batch-reconcile.sql", run_id=run_id)
            job_name = f"Orders bounded reconciliation {run_id}"
            terminal_states = {"FINISHED", "FAILED", "CANCELED"}
            job = wait_for(f"{job_name} terminal state", lambda: next((
                job for job in self.rest("/jobs/overview")["jobs"]
                if job["name"] == job_name and job["state"] in terminal_states
            ), None))
            if job["state"] != "FINISHED":
                raise RuntimeError(f"{job_name}: {job['state']}")
            report = self.ads_report(business_day, run_id=run_id)
            if publish:
                if not report["batch_keys"] or report["differences"]:
                    raise RuntimeError(f"Flink batch/stream mismatch: {json.dumps(report, ensure_ascii=False)}")
                self.mysql(f"""
                    START TRANSACTION;
                    DELETE FROM orders_serving.ads_region_day_batch;
                    INSERT INTO orders_serving.ads_region_day_batch
                      (biz_date, region, paid_order_count, gmv_cents, observed_at)
                    SELECT biz_date, region, paid_order_count, gmv_cents, observed_at FROM {batch};
                    COMMIT;
                """)
            return report
        finally:
            original_error = sys.exc_info()[1]
            try:
                self.mysql(f"DROP TABLE IF EXISTS {batch}, {snapshot};")
            except (OSError, RuntimeError, subprocess.SubprocessError) as cleanup_error:
                if original_error is None:
                    raise
                print(f"Batch staging cleanup failed: {cleanup_error}", file=sys.stderr)

    def ads_report(self, business_day=None, *, run_id=None):
        where = f"WHERE biz_date = '{business_day.isoformat()}'" if business_day else ""
        batch = f"batch_ads_{run_id}" if run_id else "ads_region_day_batch"
        columns = "biz_date,region,paid_order_count,CAST(gmv_cents AS CHAR)"
        rows = self.mysql(f"""
            SELECT JSON_ARRAY('stream',{columns}) FROM orders_serving.ads_region_day {where}
            UNION ALL
            SELECT JSON_ARRAY('batch',{columns}) FROM orders_serving.{batch} {where};
        """, raw=True).splitlines()
        return ads_differences(rows)

    def verify_day_recomputation(self):
        business_day = date(2026, 11, 17)
        published_sql = """
            SELECT biz_date,region,paid_order_count,gmv_cents,observed_at
            FROM orders_serving.ads_region_day_batch
            WHERE biz_date IN ('2026-11-17', '2026-11-18') ORDER BY 1,2;
        """
        published = self.result(published_sql)
        if {row.split("\t", 1)[0] for row in published} != {"2026-11-17", "2026-11-18"}:
            raise RuntimeError(f"Expected two published business days: {published}")
        self.mysql("UPDATE orders_source.orders SET amount_cents=13000,change_version=3 WHERE order_id=101;")
        try:
            self.assert_current("historical payment correction")
            previous = self.ads_report(business_day)
            expected = [{"biz_date": business_day.isoformat(), "region": "north", "difference": "value_mismatch",
                         "stream": {"paid_order_count": 1, "gmv_cents": 13000},
                         "batch": {"paid_order_count": 1, "gmv_cents": 12000}}]
            if previous["differences"] != expected:
                raise RuntimeError(f"Expected one stale published amount: {previous}")
            fresh = self.reconcile_batch(business_day)
            if not fresh["batch_keys"] or fresh["differences"]:
                raise RuntimeError(f"Fresh per-day reconciliation failed: {fresh}")
            if self.result(published_sql) != published:
                raise RuntimeError("Per-day recomputation changed a published batch partition")
        finally:
            self.mysql("UPDATE orders_source.orders SET amount_cents=12000,change_version=4 WHERE order_id=101;")
        self.assert_current("fixture restored after per-day recomputation")
        print("PASS per-day ADS: north 12000 -> 13000 cents, no differences after recompute, both published days unchanged", flush=True)

    def verify_windows(self):
        output = self.submit_sql("window-demo.sql")
        rows = {}
        for line in output.splitlines():
            if not line.strip().startswith("|"):
                continue
            fields = [field.strip() for field in line.strip().strip("|").split("|")]
            if len(fields) == 6 and fields[0] == "+I" and fields[1] in {"TUMBLE", "HOP", "CUMULATE"}:
                _, kind, start, end, region, cents = fields
                rows[(kind, start[11:16], end[11:16], region)] = int(cents)
        expected = {
            ("TUMBLE", "09:00", "09:01", "east"): 200,
            ("TUMBLE", "09:01", "09:02", "east"): 50,
            ("TUMBLE", "09:00", "09:01", "west"): 90,
            ("HOP", "08:59", "09:01", "east"): 200,
            ("HOP", "09:00", "09:02", "east"): 250,
            ("HOP", "09:01", "09:03", "east"): 50,
            ("HOP", "08:59", "09:01", "west"): 90,
            ("HOP", "09:00", "09:02", "west"): 90,
            ("CUMULATE", "09:00", "09:01", "east"): 200,
            ("CUMULATE", "09:00", "09:02", "east"): 250,
            ("CUMULATE", "09:00", "09:01", "west"): 90,
            ("CUMULATE", "09:00", "09:02", "west"): 90,
        }
        if rows != expected:
            raise RuntimeError(f"Flink window mismatch: expected {expected}, got {rows}\n{output}")
        print("PASS event-time TUMBLE, HOP and CUMULATE: 12 expected windows", flush=True)

    def job(self, name):
        return wait_for(name, lambda: next((job["jid"] for job in self.rest("/jobs/overview")["jobs"]
                                            if job["name"] == name and job["state"] == "RUNNING"), None))

    def result(self, operation):
        return self.mysql(operation).splitlines()

    def assert_current(self, label):
        clock = "TIMESTAMPADD(SECOND, paid_epoch_ms DIV 1000, '1970-01-01 08:00:00')"
        date = f"DATE({clock})"
        minute = f"DATE_FORMAT({clock}, '%Y-%m-%d %H:%i:00')"
        source = "FROM orders_source.orders WHERE status = 'PAID'"
        checks = [
            (f"SELECT order_id,{date},{minute},region,amount_cents,change_version {source} ORDER BY order_id;",
             "SELECT order_id,biz_date,DATE_FORMAT(minute_start,'%Y-%m-%d %H:%i:00'),region,amount_cents,change_version "
             "FROM orders_serving.dwd_paid_orders ORDER BY order_id;"),
            (f"SELECT {date},{minute},region,COUNT(*),SUM(amount_cents) {source} GROUP BY 1,2,3 ORDER BY 1,2,3;",
             "SELECT biz_date,DATE_FORMAT(minute_start,'%Y-%m-%d %H:%i:00'),region,paid_order_count,gmv_cents "
             "FROM orders_serving.dws_region_minute ORDER BY 1,2,3;"),
            (f"SELECT {date},region,COUNT(*),SUM(amount_cents) {source} GROUP BY 1,2 ORDER BY 1,2;",
             "SELECT biz_date,region,paid_order_count,gmv_cents FROM orders_serving.ads_region_day ORDER BY 1,2;"),
        ]
        for stage, (expected_sql, live_sql) in zip(("DWD", "DWS", "ADS"), checks):
            expected = self.result(expected_sql)

            def matches():
                actual = self.result(live_sql)
                if actual != expected:
                    raise ValueError(f"{stage}: expected {expected}, got {actual}")
                return True

            wait_for(f"{label} {stage} reconciles", matches)
        print(f"PASS {label}: DWD, DWS and ADS reconcile with source", flush=True)

    def assert_freshness(self, label):
        """观测时间与推进信号必须由作业落库，且推进信号要和表内容一致。"""
        missing = self.result(
            "SELECT COUNT(*) FROM orders_serving.ads_region_day WHERE observed_at IS NULL;")
        if missing != ["0"]:
            raise RuntimeError(f"{label}: ads_region_day has NULL observed_at ({missing})")
        # 观测时间应落在上海时区当前时刻附近（±1 天），既能发现未写入，也不绑死时区解释。
        drift = self.result("""
            SELECT COUNT(*) FROM orders_serving.ads_region_day
            WHERE ABS(TIMESTAMPDIFF(SECOND, observed_at,
                    CONVERT_TZ(NOW(), '+00:00', '+08:00'))) > 86400;
        """)
        if drift != ["0"]:
            raise RuntimeError(f"{label}: observed_at is not near current time ({drift})")
        mismatch = self.result("""
            SELECT p.biz_date, p.region_count, COUNT(a.region)
            FROM orders_serving.ads_region_day_progress p
            LEFT JOIN orders_serving.ads_region_day a ON a.biz_date = p.biz_date
            GROUP BY p.biz_date, p.region_count
            HAVING p.region_count <> COUNT(a.region);
        """)
        if mismatch:
            raise RuntimeError(f"{label}: progress disagrees with ADS rows: {mismatch}")
        stalled = self.result(
            "SELECT COUNT(*) FROM orders_serving.ads_region_day_events WHERE event_count <= 0;")
        if stalled != ["0"]:
            raise RuntimeError(f"{label}: event progress never advanced ({stalled})")
        empty = self.result("SELECT COUNT(*) FROM orders_serving.ads_region_day_events;")
        if empty == ["0"]:
            raise RuntimeError(f"{label}: no event progress rows, job advance signal missing")
        print(f"PASS {label}: observed_at and progress signals verified", flush=True)

    def records(self, count, *, topic=TOPIC):
        output = self.kafka("console-consumer", "--topic", topic, "--partition", "0", "--offset", "earliest",
                            "--max-messages", str(count), "--timeout-ms", "12000", "--property", "print.key=true",
                            "--consumer-property", "isolation.level=read_committed")
        records = [(json.loads(key), json.loads(value)) for key, value in
                   (line.split("\t", 1) for line in output.splitlines() if "\t" in line)]
        if len(records) != count:
            raise RuntimeError(f"{topic}: expected {count} ODS records, got {len(records)}")
        return records

    def checkpoint(self, job, kind):
        return self.rest(f"/jobs/{job}/checkpoints")["latest"][kind]

    def recover(self, jobs):
        restored, _ = self.restart_taskmanager(jobs, """
            UPDATE orders_source.orders SET status='PAID',amount_cents=8000,change_version=3 WHERE order_id=102;
            UPDATE orders_source.orders
              SET region='east',amount_cents=25000,change_version=2,
                  paid_epoch_ms=UNIX_TIMESTAMP('2026-11-16 16:03:10')*1000
              WHERE order_id=104;
            INSERT INTO orders_source.orders VALUES
              (105,'north',7200,'PAID',UNIX_TIMESTAMP('2026-11-17 16:00:30')*1000,1);
        """)
        self.assert_current("changes committed while TaskManager was stopped")
        self.assert_freshness("after checkpoint restore")
        print("PASS checkpoint restore for both jobs:", restored, flush=True)

    def restart_taskmanager(self, jobs, pending_sql):
        baseline = [wait_for("completed checkpoint", lambda: self.checkpoint(job, "completed"))["id"] for job in jobs]
        for job, checkpoint_id in zip(jobs, baseline):
            # Leave time for any checkpoint already in progress when the outputs reconciled.
            wait_for("checkpoint past incremental changes",
                     lambda: self.checkpoint(job, "completed")["id"] >= checkpoint_id + 2)
        self.compose("stop", "-t", "2", "taskmanager")
        try:
            self.mysql(pending_sql)
            wait_for("Flink noticed worker loss", lambda: self.rest("/overview")["taskmanagers"] == 0, seconds=40)
        finally:
            restart_requested_at = time.monotonic()
            self.compose("start", "taskmanager")

        def restored_checkpoint(job, checkpoint_id):
            restored = self.checkpoint(job, "restored")
            return restored if restored and restored["id"] >= checkpoint_id + 2 else None

        restored = [wait_for("restored checkpoint", lambda: restored_checkpoint(job, checkpoint_id))["id"]
                    for job, checkpoint_id in zip(jobs, baseline)]
        return restored, restart_requested_at

    def assert_refunds(self, label):
        expected = self.result(f"SELECT {REFUND_COLUMNS} FROM orders_source.order_refunds ORDER BY refund_id;")

        def matches():
            actual = self.result(f"SELECT {REFUND_COLUMNS} FROM orders_serving.dwd_order_refunds ORDER BY refund_id;")
            if actual != expected:
                raise ValueError(f"Refund DWD: expected {expected}, got {actual}")
            return True

        wait_for(f"{label} refund DWD reconciles", matches)
        print(f"PASS {label}: refund DWD matches {len(expected)} source keys", flush=True)

    def published_rows(self):
        return self.mysql(f"""
            SELECT 'orders',order_id,region,amount_cents,change_version
            FROM orders_serving.dwd_paid_orders ORDER BY order_id;
            SELECT 'refunds',{REFUND_COLUMNS} FROM orders_serving.dwd_order_refunds ORDER BY refund_id;
            SELECT 'dws',biz_date,minute_start,region,paid_order_count,gmv_cents
            FROM orders_serving.dws_region_minute ORDER BY 2,3,4;
            SELECT 'ads',biz_date,region,paid_order_count,gmv_cents
            FROM orders_serving.ads_region_day ORDER BY 2,3;
        """)

    def verify_multitable(self, jobs):
        self.assert_current("multi-table snapshot")
        self.assert_refunds("multi-table snapshot")
        self.mysql("""
            UPDATE orders_source.orders SET amount_cents=11000,change_version=2 WHERE order_id=101;
            UPDATE orders_source.order_refunds SET amount_cents=1200,change_version=2 WHERE refund_id=101;
            DELETE FROM orders_source.order_refunds WHERE refund_id=201;
            INSERT INTO orders_source.order_refunds VALUES (202,103,500,'partial',1);
        """)
        self.assert_current("independent order and refund routes")
        self.assert_refunds("independent order and refund routes")

        self.mysql("""
            ALTER TABLE orders_source.order_refunds ADD COLUMN review_note VARCHAR(64) NULL AFTER order_id;
            UPDATE orders_source.order_refunds SET review_note='checked',amount_cents=1300,change_version=3
            WHERE refund_id=101;
        """)
        self.assert_refunds("nullable unprojected column")
        print("PASS compatible add-column: existing refund projection kept consuming", flush=True)

        restored, _ = self.restart_taskmanager(jobs, """
            UPDATE orders_source.orders SET amount_cents=12500,change_version=3 WHERE order_id=101;
            UPDATE orders_source.order_refunds SET amount_cents=1500,change_version=4 WHERE refund_id=101;
            INSERT INTO orders_source.order_refunds (refund_id,order_id,amount_cents,reason,change_version)
            VALUES (203,102,100,'partial',1);
        """)
        self.assert_current("multi-table checkpoint restore")
        self.assert_refunds("multi-table checkpoint restore")
        orders = self.records(5)
        refunds = self.records(8, topic=REFUNDS_TOPIC)
        assert_route(orders, "orders", "order_id", [
            ("r", 101), ("r", 102), ("r", 103), ("u", 101), ("u", 101)])
        assert_route(refunds, "order_refunds", "refund_id", [
            ("r", 101), ("r", 201), ("u", 101), ("d", 201), ("c", 202), ("u", 101), ("u", 101), ("c", 203)])
        if any("review_note" in image for _, event in refunds
               for image in (event.get("before"), event.get("after")) if image is not None):
            raise RuntimeError("The added source column changed the published refund schema")
        print("PASS topic routing, keys and projected schema after restoring checkpoints:", restored, flush=True)

        published = self.published_rows()
        offsets = [self.kafka("get-offsets", "--topic", topic) for topic in (TOPIC, REFUNDS_TOPIC)]
        cdc = jobs[0]
        exceptions_path = f"/jobs/{cdc}/exceptions"
        if cdc_schema_rejection(self.rest(exceptions_path)):
            raise RuntimeError("Flink reported refund schema rejection before the fixture dropped reason")
        self.mysql("""
            ALTER TABLE orders_source.order_refunds DROP COLUMN reason;
            UPDATE orders_source.order_refunds SET amount_cents=9999,change_version=5 WHERE refund_id=101;
        """)
        if self.mysql("""
            SELECT COUNT(*) FROM information_schema.columns
            WHERE table_schema='orders_source' AND table_name='order_refunds' AND column_name='reason';
        """) != "0":
            raise RuntimeError("MySQL still exposes the reason column after the fixture dropped it")
        evidence = wait_for("Flink blocked updates with a missing projected column",
                            lambda: cdc_schema_rejection(self.rest(exceptions_path)))
        if offsets != [self.kafka("get-offsets", "--topic", topic) for topic in (TOPIC, REFUNDS_TOPIC)]:
            raise RuntimeError("A blocked schema change advanced a downstream topic")
        if self.published_rows() != published:
            raise RuntimeError("A blocked schema change modified published rows")
        print(json.dumps({"code": "CDC_SCHEMA_CHANGE_BLOCKED", "job_id": cdc,
                          "source_table": "orders_source.order_refunds", "column": "reason",
                          "operation": "drop.column", "flink_evidence": evidence}), flush=True)
        print("PASS breaking change blocked: Kafka offsets and both published projections unchanged", flush=True)

    def verify_load(self, jobs):
        batches = 16
        rows_per_table = 500
        interval_seconds = 5
        first_id = 10_000
        job_names = ("cdc", "orders", "refunds")
        self.assert_current("load fixture snapshot")
        self.assert_refunds("load fixture snapshot")
        initial = [wait_for("initial load checkpoint", lambda: self.checkpoint(job, "completed")) for job in jobs]

        samples = []
        started = time.monotonic()
        for batch in range(batches):
            due = started + batch * interval_seconds
            time.sleep(max(0, due - time.monotonic()))
            batch_start = time.monotonic()
            next_id = first_id + (batch + 1) * rows_per_table
            self.mysql(load_batch(next_id - rows_per_table, next_id))
            committed = time.monotonic()
            landing = self.mysql(f"""
                SELECT
                  (SELECT COUNT(*) FROM orders_serving.dwd_paid_orders
                   WHERE order_id >= {first_id} AND order_id < {next_id}),
                  (SELECT COUNT(*) FROM orders_serving.dwd_order_refunds
                   WHERE refund_id >= {first_id} AND refund_id < {next_id});
            """)
            orders, refunds = map(int, landing.split("\t"))
            overview = self.rest("/overview")
            if overview["jobs-running"] != len(jobs):
                raise RuntimeError(f"Expected {len(jobs)} running jobs during load, got {overview['jobs-running']}")
            samples.append({
                "batch": batch + 1,
                "commit_offset_seconds": round(committed - started, 3),
                "start_delay_seconds": round(batch_start - due, 3),
                "slots_total": overview["slots-total"],
                "slots_available": overview["slots-available"],
                "pending_orders": next_id - first_id - orders,
                "pending_refunds": next_id - first_id - refunds,
            })
        print(f"Load submitted: {batches} batches of {rows_per_table} rows per table", flush=True)
        self.assert_current("after sustained load")
        self.assert_refunds("after sustained load")
        drain_seconds = round(time.monotonic() - committed, 3)
        checkpoint_stats = {}
        for name, job, before in zip(job_names, jobs, initial):
            def advanced_checkpoint():
                latest = self.checkpoint(job, "completed")
                return latest if latest and latest["id"] > before["id"] else None

            after = wait_for("checkpoint advanced during load", advanced_checkpoint)
            checkpoint_stats[name] = {
                "before_id": before["id"], "after_id": after["id"],
                "before_state_bytes": before["state_size"], "after_state_bytes": after["state_size"],
            }

        restored, restart_requested_at = self.restart_taskmanager(jobs, load_batch(next_id, next_id + rows_per_table))
        self.assert_current("after load and checkpoint restore")
        self.assert_refunds("after load and checkpoint restore")
        wait_for("all jobs running after worker restart", lambda: self.rest("/overview")["jobs-running"] == len(jobs))
        print(json.dumps({
            "scenario": "sustained_load",
            "batches": batches,
            "rows_per_table_per_batch": rows_per_table,
            "interval_seconds": interval_seconds,
            "running_jobs": len(jobs),
            "samples": samples,
            "drain_seconds": drain_seconds,
            "checkpoints": checkpoint_stats,
            "recovery": {
                "rows_per_table_written_while_stopped": rows_per_table,
                "restored_checkpoint_ids": dict(zip(job_names, restored)),
                "restart_to_reconciliation_seconds": round(time.monotonic() - restart_requested_at, 3),
            },
        }), flush=True)


def load_batch(first_id, end_id):
    regions = ("north", "east", "west")
    orders = ",\n".join(
        f"({key},'{regions[key % 3]}',{100 + key % 50},'PAID',"
        f"UNIX_TIMESTAMP('2026-11-16 16:10:00')*1000+{(key // 3 % 20) * 60_000},1)"
        for key in range(first_id, end_id)
    )
    refunds = ",\n".join(f"({key},{key},10,'partial',1)" for key in range(first_id, end_id))
    return f"""
        START TRANSACTION;
        INSERT INTO orders_source.orders VALUES {orders};
        INSERT INTO orders_source.order_refunds VALUES {refunds};
        COMMIT;
    """


def assert_route(records, table, key_field, expected):
    actual = []
    table_id = f"orders_source.{table}"
    for key, event in records:
        image = event["after"] or event["before"]
        source = event["source"]
        if (source["db"] != "orders_source" or source["table"] != table
                or key != {"TableId": table_id, key_field: image[key_field]}):
            raise RuntimeError(f"Invalid CDC route or key for {table}: {key}, {source}")
        actual.append((event["op"], key[key_field]))
    # Parallel snapshot splits may finish in either order. Binlog events retain their order.
    snapshot = sum(operation == "r" for operation, _ in expected)
    # The CDC pipeline Kafka sink can serialize snapshot inserts as Debezium create events.
    initial = [("r" if operation == "c" else operation, key) for operation, key in actual[:snapshot]]
    if sorted(initial) != sorted(expected[:snapshot]) or actual[snapshot:] != expected[snapshot:]:
        raise RuntimeError(f"{table}: expected ODS operations {expected}, got {actual}")


def cdc_schema_rejection(details):
    errors = [details.get("root-exception", "")]
    errors.extend(entry.get("stacktrace", "") for entry in
                  details.get("exceptionHistory", {}).get("entries", []))
    drop_event = "DropColumnEvent{tableId=orders_source.order_refunds, droppedColumnNames=[reason]}"
    # Flink CDC 3.6.0 can fail on the first update read with the old projection after the drop.
    projection_failure = (
        "TransformException: Failed to post-transform with",
        "DataChangeEvent{tableId=orders_source.order_refunds,",
        "`reason` VARCHAR(32)",
        "Caused by: java.lang.IndexOutOfBoundsException",
        "PostTransformOperator.transformRecord",
    )
    for error in filter(None, errors):
        if drop_event in error:
            return "drop_column_event"
        if all(fragment in error for fragment in projection_failure):
            return "post_transform_failure"
    return None


def parse_business_day(value):
    try:
        day = date.fromisoformat(value)
    except ValueError:
        day = None
    if day is None or day.isoformat() != value:
        raise argparse.ArgumentTypeError("Use YYYY-MM-DD for --biz-date")
    return day


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--keep", action="store_true", help="Leave the example project running for inspection")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--smoke", action="store_true",
                      help="Verify snapshot and incremental CDC against DWD, DWS and ADS only")
    mode.add_argument("--multi-table", action="store_true",
                      help="Verify two CDC routes, schema evolution and checkpoint recovery")
    mode.add_argument("--load", action="store_true",
                      help="Measure double-table ingestion, checkpoint size and recovery under sustained load")
    parser.add_argument("--reconcile-project", help="Compare ADS tables in an existing Compose example project")
    parser.add_argument("--biz-date", type=parse_business_day, help="Business date to compare (YYYY-MM-DD)")
    parser.add_argument("--recompute", action="store_true", help="Run fresh bounded Flink reconciliation for --biz-date")
    args = parser.parse_args(argv)
    if args.recompute and not (args.reconcile_project and args.biz_date):
        parser.error("--recompute requires --reconcile-project and --biz-date")
    if args.reconcile_project:
        if args.keep or args.smoke or args.multi_table or args.load:
            parser.error("--keep, --smoke, --multi-table and --load apply only when starting the example project")
        # Compose resolves the mount paths even for exec into a running container.
        if not os.environ.get("DK_CDC_CACHE"):
            os.environ["DK_CDC_CACHE"] = str(Path(tempfile.gettempdir()) / "data-khaos-cdc-3.6.0")
        lab = Lab(args.reconcile_project)
        try:
            report = lab.reconcile_batch(args.biz_date) if args.recompute else lab.ads_report(args.biz_date)
        except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
            print(f"ADS reconciliation failed: {error}", file=sys.stderr)
            return 2
        print(json.dumps(report, ensure_ascii=False, indent=2))
        return 1 if report["differences"] else 0
    if args.biz_date:
        parser.error("--biz-date requires --reconcile-project")
    os.environ["DK_CDC_CACHE"] = run(["bash", str(LAB / "prepare.sh")], timeout=1000)
    project = "dk-orders-cdc-" + uuid.uuid4().hex[:8]
    lab = Lab(project)
    print(f"Compose project {project}; cache {os.environ['DK_CDC_CACHE']}", flush=True)
    try:
        multi_table = args.multi_table or args.load
        lab.setup(multi_table=multi_table)
        if multi_table:
            jobs = lab.submit(multi_table=True)
            print(f"Flink REST {lab.rest_url}   jobs {' '.join(jobs)}", flush=True)
            if args.load:
                lab.verify_load(jobs)
            else:
                lab.verify_multitable(jobs)
            return
        if not args.smoke:
            # Run the independent window fixture before the long-running jobs share the TaskManager.
            lab.verify_windows()
        jobs = lab.submit()
        print(f"Flink REST {lab.rest_url}   jobs {' '.join(jobs)}", flush=True)
        lab.assert_current("initial snapshot")
        lab.assert_freshness("initial snapshot")
        initial = lab.records(3)
        if sorted(event["after"]["order_id"] for _, event in initial) != [101, 102, 103]:
            raise RuntimeError(f"Missing initial ODS rows: {initial}")
        lab.mysql("""
            INSERT INTO orders_source.orders VALUES
              (104,'west',20000,'PAID',UNIX_TIMESTAMP('2026-11-16 16:01:01')*1000,1);
            UPDATE orders_source.orders SET region='north',amount_cents=12000,change_version=2 WHERE order_id=101;
            UPDATE orders_source.orders SET status='CANCELLED',change_version=2 WHERE order_id=102;
            DELETE FROM orders_source.orders WHERE order_id=103;
        """)
        lab.assert_current("insert, region move, payment cancellation, delete and late minute")
        lab.assert_freshness("incremental changes")
        incremental = lab.records(7)[3:]
        ops = [(event["op"], (event["after"] or event["before"])["order_id"]) for _, event in incremental]
        if ops != [("c", 104), ("u", 101), ("u", 102), ("d", 103)]:
            raise RuntimeError(f"Unexpected binlog operations: {ops}")
        print("PASS ODS operations:", ops, flush=True)

        if args.smoke:
            print("PASS smoke: snapshot and incremental CDC reconciled through ADS", flush=True)
            return

        lab.recover(jobs)
        recovered = lab.records(10)
        recovered_ops = [(event["op"], (event["after"] or event["before"])["order_id"])
                         for _, event in recovered[7:]]
        if recovered_ops != [("u", 102), ("u", 104), ("c", 105)]:
            raise RuntimeError(f"Unexpected ODS records after restore: {recovered_ops}")
        if any(key["order_id"] != (event["after"] or event["before"])["order_id"] for key, event in recovered):
            raise RuntimeError("ODS records were not keyed by order_id")

        replay = [next(record for record in initial if record[0]["order_id"] == 103),
                  incremental[0], incremental[1]]
        payload = "".join(json.dumps(key) + "\t" + json.dumps(event) + "\n" for key, event in replay)
        lab.kafka("console-producer", "--topic", TOPIC, "--property", "parse.key=true", stdin=payload)
        # A newer sentinel must pass through the same Kafka partition before reading the result.
        lab.mysql("""
            INSERT INTO orders_source.orders VALUES
              (106,'east',1000,'PAID',UNIX_TIMESTAMP('2026-11-16 16:02:02')*1000,1);
        """)
        lab.assert_current("replayed old version and delete tie")
        lab.reconcile_batch(publish=True)
        print("PASS bounded Flink batch and streaming ADS match row by row", flush=True)
        lab.verify_day_recomputation()
        print("PASS realtime ADS:\n" + lab.mysql("SELECT * FROM orders_serving.ads_region_day ORDER BY 1,2;"), flush=True)
    except Exception as error:
        if isinstance(error, subprocess.TimeoutExpired):
            for output in (error.stdout, error.stderr):
                if output:
                    print(output.decode(errors="replace"), flush=True)
        try:
            print(lab.compose("logs", "--tail", "50", "mysql", "kafka", "jobmanager", "taskmanager"), flush=True)
        except (RuntimeError, OSError, subprocess.TimeoutExpired):
            pass
        raise
    finally:
        if args.keep:
            cleanup = shlex.join(["env", f"DK_CDC_CACHE={os.environ['DK_CDC_CACHE']}", *lab.command, "down", "-v"])
            print(f"Kept project {project}. Remove the demo with {cleanup}", flush=True)
        else:
            lab.compose("down", "-v", timeout=90)


if __name__ == "__main__":
    raise SystemExit(main())
