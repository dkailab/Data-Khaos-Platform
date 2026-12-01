import io
import json
import sys
from subprocess import TimeoutExpired
import unittest
from datetime import date
from unittest.mock import Mock, patch

from verify import Lab, assert_route, business_day_bounds, cdc_schema_rejection, main, wait_for


class ReconciliationTest(unittest.TestCase):
    def setUp(self):
        self.lab = Lab("test")
        self.lab.rest_url = "http://localhost:8081"
        self.day = date(2026, 11, 17)
        self.statements = []
        self.scripts = []
        self.rows = []
        self.job_name = None

        def mysql(sql, **kwargs):
            self.statements.append(sql)
            return "\n".join(json.dumps(row) for row in self.rows) if kwargs.get("raw") else ""

        def compose(*args, stdin, timeout):
            self.scripts.append(stdin)
            self.job_name = stdin.splitlines()[0].split("'")[3]
            return ""

        for method, replacement in (("mysql", mysql), ("compose", compose)):
            patcher = patch.object(self.lab, method, side_effect=replacement)
            patcher.start()
            self.addCleanup(patcher.stop)
        patcher = patch.object(self.lab, "rest", side_effect=lambda _: {
            "jobs": [{"name": self.job_name, "state": "FINISHED"}],
        })
        patcher.start()
        self.addCleanup(patcher.stop)

    def matched_rows(self):
        return [["stream", self.day.isoformat(), "east", 1, "2500"],
                ["batch", self.day.isoformat(), "east", 1, "2500"]]

    def test_readiness_retries_transient_command_timeout(self):
        predicate = Mock(side_effect=[TimeoutExpired("docker compose exec", 45), "ready"])
        with patch("verify.time.sleep"):
            self.assertEqual(wait_for("service readiness", predicate), "ready")
        self.assertEqual(predicate.call_count, 2)

    def test_business_day_uses_shanghai_midnight(self):
        start, end = business_day_bounds(self.day)
        self.assertEqual(start, 1794844800000)
        self.assertEqual(end - start, 86_399_999)

    def test_day_recomputation_is_isolated_and_includes_final_millisecond(self):
        self.rows = self.matched_rows()
        self.assertEqual(self.lab.reconcile_batch(self.day)["differences"], [])
        start, end = business_day_bounds(self.day)
        run_id = self.job_name.split()[-1]
        self.assertIn(f"paid_epoch_ms BETWEEN {start} AND {end}", self.statements[0])
        self.assertIn(f"batch_snapshot_{run_id}", self.scripts[0])
        self.assertIn(f"batch_ads_{run_id}", self.scripts[0])
        self.assertEqual(self.statements[1].count("WHERE biz_date = '2026-11-17'"), 2)
        self.assertIn(f"DROP TABLE IF EXISTS orders_serving.batch_ads_{run_id}", self.statements[2])
        self.assertEqual(len(self.statements), 3)

    def test_repeated_recomputation_uses_distinct_tables(self):
        self.rows = self.matched_rows()
        self.lab.reconcile_batch(self.day)
        first_job = self.job_name
        self.lab.reconcile_batch(self.day)
        self.assertNotEqual(first_job, self.job_name)
        self.assertNotIn(first_job.split()[-1], self.scripts[1])

    def test_report_compares_region_keys_and_keeps_integer_cents(self):
        day = self.day.isoformat()
        large_amount = 9007199254740993
        self.rows = [["stream", day, "east", 1, str(large_amount)],
                     ["batch", day, "east", 2, str(large_amount)],
                     ["batch", day, "north", 1, "320"],
                     ["stream", day, "west", 1, "900"]]
        report = self.lab.ads_report(self.day)
        self.assertEqual((report["stream_keys"], report["batch_keys"]), (2, 2))
        east, north, west = report["differences"]
        self.assertEqual((east["region"], east["difference"]), ("east", "value_mismatch"))
        self.assertEqual(east["stream"], {"paid_order_count": 1, "gmv_cents": large_amount})
        self.assertEqual(east["batch"], {"paid_order_count": 2, "gmv_cents": large_amount})
        self.assertEqual((north["region"], north["difference"], north["stream"]), ("north", "missing_stream", None))
        self.assertEqual((west["region"], west["difference"], west["batch"]), ("west", "missing_batch", None))
        self.assertEqual(len(self.statements), 1)
        self.assertEqual(self.scripts, [])

    def test_cli_empty_report_is_distinct_from_a_reconciliation_error(self):
        output, errors = io.StringIO(), io.StringIO()
        with patch("verify.Lab", return_value=self.lab), patch.object(sys, "stdout", output), \
                patch.object(sys, "stderr", errors), patch.dict("os.environ", {"DK_CDC_CACHE": "/tmp/test"}):
            args = ["--reconcile-project", "test", "--biz-date", self.day.isoformat()]
            self.assertEqual(main(args), 0)
            self.assertEqual(json.loads(output.getvalue()), {"stream_keys": 0, "batch_keys": 0, "differences": []})
            with patch.object(self.lab, "ads_report", side_effect=RuntimeError("MySQL unavailable")):
                self.assertEqual(main(args), 2)
        self.assertIn("MySQL unavailable", errors.getvalue())

    def test_cli_recompute_requires_a_canonical_business_day(self):
        with patch.object(sys, "stderr", io.StringIO()):
            for date_args in ([], ["--biz-date", "20261117"], ["--biz-date", "2026-02-30"]):
                with self.subTest(date_args=date_args):
                    with self.assertRaises(SystemExit) as error:
                        main(["--reconcile-project", "test", "--recompute", *date_args])
                    self.assertEqual(error.exception.code, 2)

    def test_cli_recompute_compares_the_requested_day(self):
        self.rows = self.matched_rows()
        self.rows[1][-1] = "2600"
        output = io.StringIO()
        with patch("verify.Lab", return_value=self.lab), patch.object(sys, "stdout", output), \
                patch.dict("os.environ", {"DK_CDC_CACHE": "/tmp/test"}):
            self.assertEqual(main(["--reconcile-project", "test", "--biz-date", self.day.isoformat(), "--recompute"]), 1)
        result = json.loads(output.getvalue())
        self.assertEqual(result["differences"][0]["batch"]["gmv_cents"], 2600)
        self.assertEqual(len(self.scripts), 1)

    def test_matching_full_reconciliation_publishes_in_one_transaction(self):
        self.rows = self.matched_rows()
        self.lab.reconcile_batch(publish=True)
        publication = self.statements[2]
        self.assertIn("START TRANSACTION;", publication)
        self.assertIn("DELETE FROM orders_serving.ads_region_day_batch;", publication)
        self.assertIn("INSERT INTO orders_serving.ads_region_day_batch", publication)
        self.assertIn("COMMIT;", publication)

    def test_mismatch_preserves_published_rows_and_cleans_up(self):
        self.rows = self.matched_rows()
        self.rows[1][-1] = "2600"
        with self.assertRaisesRegex(RuntimeError, "value_mismatch"):
            self.lab.reconcile_batch(publish=True)
        self.assertEqual(len(self.statements), 3)
        self.assertIn("DROP TABLE IF EXISTS", self.statements[-1])

    def test_failed_flink_job_does_not_publish_partial_rows(self):
        with patch.object(self.lab, "rest", side_effect=lambda _: {
            "jobs": [{"name": self.job_name, "state": "FAILED"}],
        }):
            with self.assertRaisesRegex(RuntimeError, "FAILED"):
                self.lab.reconcile_batch(publish=True)
        self.assertEqual(len(self.statements), 2)
        self.assertIn("DROP TABLE IF EXISTS", self.statements[-1])

    def test_submit_failure_cleans_up_without_publishing(self):
        with patch.object(self.lab, "submit_sql", side_effect=RuntimeError("job failed")):
            with self.assertRaisesRegex(RuntimeError, "job failed"):
                self.lab.reconcile_batch(publish=True)
        self.assertEqual(len(self.statements), 2)
        self.assertIn("DROP TABLE IF EXISTS", self.statements[-1])


class CdcRoutingTest(unittest.TestCase):
    def test_load_cannot_write_to_an_existing_reconciliation_project(self):
        with patch("verify.run") as command, patch.object(sys, "stderr", io.StringIO()):
            with self.assertRaises(SystemExit) as error:
                main(["--load", "--reconcile-project", "existing"])
        self.assertEqual(error.exception.code, 2)
        command.assert_not_called()

    def test_snapshot_create_and_refund_binlog_use_the_same_key_contract(self):
        source = {"db": "orders_source", "table": "order_refunds"}
        image = {"refund_id": 101, "order_id": 103}
        key = {"TableId": "orders_source.order_refunds", "refund_id": 101}
        records = [(key.copy(), {"op": "c", "source": source, "after": image}),
                   (key.copy(), {"op": "d", "source": source, "after": None, "before": image})]
        expected = [("r", 101), ("d", 101)]
        assert_route(records, "order_refunds", "refund_id", expected)
        with self.assertRaisesRegex(RuntimeError, "Invalid CDC route or key"):
            assert_route(records, "orders", "order_id", expected)
        records[1][0]["TableId"] = "orders_source.orders"
        with self.assertRaisesRegex(RuntimeError, "Invalid CDC route or key"):
            assert_route(records, "order_refunds", "refund_id", expected)
        records[1][0]["TableId"] = key["TableId"]
        records[1][0]["refund_id"] = 103
        with self.assertRaisesRegex(RuntimeError, "Invalid CDC route or key"):
            assert_route(records, "order_refunds", "refund_id", expected)

    def test_alert_matches_the_exact_dropped_column(self):
        error = "Unexpected schema change DropColumnEvent{tableId=orders_source.order_refunds, droppedColumnNames=[reason]}"
        self.assertEqual(cdc_schema_rejection({"root-exception": error}), "drop_column_event")
        self.assertIsNone(cdc_schema_rejection({"root-exception": error.replace("[reason]", "[review_note]")}))
        self.assertIsNone(cdc_schema_rejection({"root-exception": "TaskManager disconnected"}))

    def test_alert_matches_the_observed_refund_projection_failure(self):
        error = """org.apache.flink.cdc.runtime.operators.transform.exceptions.TransformException: Failed to post-transform with
            DataChangeEvent{tableId=orders_source.order_refunds, before=..., after=..., op=UPDATE, meta=()}
            from schema
                columns={`refund_id` BIGINT NOT NULL,`reason` VARCHAR(32) NOT NULL}
            Caused by: java.lang.IndexOutOfBoundsException
                at org.apache.flink.cdc.runtime.operators.transform.PostTransformOperator.transformRecord(PostTransformOperator.java:394)
        """
        details = {"root-exception": None, "exceptionHistory": {"entries": [{"stacktrace": error}]}}
        self.assertEqual(cdc_schema_rejection(details), "post_transform_failure")
        self.assertIsNone(cdc_schema_rejection({"root-exception": error.replace("tableId=orders_source.order_refunds",
                                                                            "tableId=orders_source.orders")}))


if __name__ == "__main__":
    unittest.main()
