"""ingest_drive's Drive cursor and extract_neon's run-once guard, against a moto DynamoDB table."""
import importlib.util
import os
import pathlib
import sys
import types

import pytest

moto = pytest.importorskip("moto")
import boto3  # noqa: E402

os.environ.setdefault("AWS_DEFAULT_REGION", "us-east-1")
for name in ("google", "google.auth", "google.auth.transport", "google.auth.transport.requests", "google.oauth2"):
    sys.modules.setdefault(name, types.ModuleType(name))
sys.modules["google.auth.transport.requests"].AuthorizedSession = object
sys.modules["google.oauth2"].service_account = None

ROOT = pathlib.Path(__file__).parents[2]


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, ROOT / path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


drive = _load("ingest_drive", "src/lambdas/ingest_drive/handler.py")
neon = _load("extract_neon", "src/jobs/extract_neon/extract_neon.py")


@pytest.fixture
def table():
    with moto.mock_aws():
        ddb = boto3.resource("dynamodb")
        t = ddb.create_table(
            TableName="state", BillingMode="PAY_PER_REQUEST",
            KeySchema=[{"AttributeName": "PK", "KeyType": "HASH"}, {"AttributeName": "SK", "KeyType": "RANGE"}],
            AttributeDefinitions=[{"AttributeName": "PK", "AttributeType": "S"},
                                  {"AttributeName": "SK", "AttributeType": "S"}])
        yield t


class FakeDrive:
    """Answers the Drive endpoints sync() calls; `pages` are the changes.list pages in order."""

    def __init__(self, children, pages=()):
        self.children, self.pages = children, list(pages)

    def get(self, url, params):
        path = url.rsplit("/v3/", 1)[1]
        if path == "changes/startPageToken":
            body = {"startPageToken": "start-1"}
        elif path == "changes":
            body = self.pages.pop(0)
        else:  # files: children of the folder in the q
            folder = params["q"].split("'")[1]
            body = {"files": self.children.get(folder, [])}
        return types.SimpleNamespace(raise_for_status=lambda: None, json=lambda: body)


def _file(id, name, parent, mime="text/csv"):
    return {"id": id, "name": name, "mimeType": mime, "parents": [parent]}


@pytest.fixture
def copies(monkeypatch):
    done = []
    monkeypatch.setattr(drive, "_copy", lambda session, f, prefix: done.append(prefix + f["name"]) or prefix + f["name"])
    return done


FOLDERS = {"cat": "landing/catalogos/", "l1": "landing/lotes/"}


def test_first_run_copies_everything_and_starts_cursor_before_copying(copies):
    session = FakeDrive({"cat": [_file("a", "a.xlsx", "cat"), _file("doc", "doc", "cat", "application/vnd.google-apps.document")],
                         "l1": [_file("b", "b.csv", "l1")]})
    copied, cursor = drive.sync(session, None, FOLDERS, [])
    assert sorted(copied) == ["landing/catalogos/a.xlsx", "landing/lotes/b.csv"]  # native Docs skipped
    assert cursor == "start-1"


def test_incremental_run_copies_only_changes_in_our_folders(copies):
    session = FakeDrive({"l2": [_file("c", "c.csv", "l2")]}, pages=[
        {"nextPageToken": "p2", "changes": [
            {"file": _file("a", "a.xlsx", "cat")},
            {"file": _file("x", "elsewhere.csv", "other-folder")},
            {"removed": True, "fileId": "gone"},
            {"file": {**_file("t", "trashed.csv", "l1"), "trashed": True}},
        ]},
        {"newStartPageToken": "start-2", "changes": [{"file": _file("b", "b.csv", "l1")}]},
    ])
    copied, cursor = drive.sync(session, "start-1", {**FOLDERS, "l2": "landing/lotes/"}, ["l2"])
    assert sorted(copied) == ["landing/catalogos/a.xlsx", "landing/lotes/b.csv", "landing/lotes/c.csv"]
    assert cursor == "start-2"


def test_cursor_is_saved_and_a_stale_run_does_not_overwrite_it(table):
    assert drive.save_state(table, {}, "start-1", ["lote_01"], "exec-1", "2026-11-29T13:00:00Z")
    state = table.get_item(Key=drive.STATE_KEY)["Item"]
    assert (state["cursor_value"], state["last_successful_run"], state["synced_lotes"]) == ("start-1", "RUN#exec-1", ["lote_01"])

    assert drive.save_state(table, state, "start-2", ["lote_02"], "exec-2", "2026-11-29T14:00:00Z")
    # exec-3 read the state before exec-2 saved: its write must not win
    assert not drive.save_state(table, state, "start-3", ["lote_01"], "exec-3", "2026-11-29T14:00:01Z")
    state = table.get_item(Key=drive.STATE_KEY)["Item"]
    assert (state["cursor_value"], state["synced_lotes"]) == ("start-2", ["lote_01", "lote_02"])


def test_extract_runs_once_per_pipeline_run_and_counts_retries(table):
    key = {"PK": "RUN#exec-1", "SK": neon.TASK_SK}

    def fail():
        raise RuntimeError("1 of 14 tables failed: orders")

    with pytest.raises(RuntimeError):
        neon.run_once(table, "exec-1", "jr_1", 2, fail)
    item = table.get_item(Key=key)["Item"]
    assert (item["status"], item["attempt_count"], item["retry_count"]) == ("FAILED", 1, 0)
    assert (item["error_type"], item["error_message"]) == ("RuntimeError", "1 of 14 tables failed: orders")

    calls = []
    assert neon.run_once(table, "exec-1", "jr_1_attempt_1", 2, lambda: calls.append(1))  # Glue retry
    item = table.get_item(Key=key)["Item"]
    assert (item["status"], item["attempt_count"], item["retry_count"], item["max_retries"]) == ("SUCCEEDED", 2, 1, 2)
    assert "error_message" not in item and item["glue_job_run_id"] == "jr_1_attempt_1"

    assert not neon.run_once(table, "exec-1", "jr_2", 2, lambda: calls.append(2))  # same run again: skipped
    assert calls == [1]
    assert neon.run_once(table, "exec-2", "jr_3", 2, lambda: calls.append(3))  # new run: extracts
