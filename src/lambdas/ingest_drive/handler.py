"""Copies the catalog files and the selected lote folders from Google Drive to landing/.

Drive access uses the service account key in Secrets Manager; the Drive folders must be
shared with that service account's email. Invoke with {"lotes": ["lote_02"]} to ingest
other lotes; the default comes from the LOTES env var.
"""
import json
import os

import boto3
from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account

DRIVE_FILES = "https://www.googleapis.com/drive/v3/files"
FOLDER = "application/vnd.google-apps.folder"
BUCKET = os.environ.get("BUCKET", "")

s3 = boto3.client("s3")


def _session():
    secret = boto3.client("secretsmanager").get_secret_value(SecretId=os.environ["GCP_SECRET_ID"])
    creds = service_account.Credentials.from_service_account_info(
        json.loads(secret["SecretString"]),
        scopes=["https://www.googleapis.com/auth/drive.readonly"],
    )
    return AuthorizedSession(creds)


def _children(session, folder_id):
    items, token = [], None
    while True:
        r = session.get(DRIVE_FILES, params={
            "q": f"'{folder_id}' in parents and trashed = false",
            "fields": "nextPageToken, files(id, name, mimeType)",
            "pageSize": 1000,
            "pageToken": token,
            "supportsAllDrives": True,
            "includeItemsFromAllDrives": True,
        })
        r.raise_for_status()
        body = r.json()
        items += body["files"]
        token = body.get("nextPageToken")
        if not token:
            return items


def _copy_files(session, folder_id, prefix):
    copied = []
    for f in _children(session, folder_id):
        # Folders and native Google Docs/Sheets have no binary content to download
        if f["mimeType"] == FOLDER or f["mimeType"].startswith("application/vnd.google-apps."):
            continue
        key = f"{prefix}{f['name']}"
        with session.get(f"{DRIVE_FILES}/{f['id']}", params={"alt": "media"}, stream=True) as r:
            r.raise_for_status()
            r.raw.decode_content = True
            s3.upload_fileobj(r.raw, BUCKET, key)  # streamed: large files never sit in memory
        copied.append(key)
    return copied


def handler(event, context):
    session = _session()
    copied = _copy_files(session, os.environ["CATALOG_FOLDER_ID"], "landing/catalogos/")

    lotes = (event or {}).get("lotes") or os.environ["LOTES"].split(",")
    folders = {f["name"]: f["id"] for f in _children(session, os.environ["LOTES_FOLDER_ID"]) if f["mimeType"] == FOLDER}
    for lote in lotes:
        if lote not in folders:
            raise ValueError(f"lote {lote!r} not found in Drive; available: {sorted(folders)}")
        copied += _copy_files(session, folders[lote], "landing/lotes/")  # files only, not the lote folder

    print(json.dumps({"copied": copied}))
    return {"copied": len(copied), "keys": copied}
