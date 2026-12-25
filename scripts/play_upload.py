#!/usr/bin/env python3
"""Upload een Android App Bundle naar de Play Store (androidpublisher v3).

De service-account JSON wordt uit de omgevingsvariabele
PLAY_SERVICE_ACCOUNT_JSON gelezen (in CI: een GitHub Actions-secret).
Zonder die variabele doet het script niets en eindigt het met code 2, zodat
een workflow kan kiezen om de stap over te slaan.

Standaard gaat de upload naar de 'internal' track: dat is de veilige,
automatische route (geen review nodig). Productie-uploads blijven bewust
handmatig, of via --track production (dan kan Google om 'Send for review'
vragen; dat wordt hieronder opgevangen).
"""

import argparse
import json
import os
import socket
import sys
import time

from google.oauth2 import service_account
from googleapiclient.discovery import build
from googleapiclient.http import MediaFileUpload

SCOPES = ["https://www.googleapis.com/auth/androidpublisher"]

# Grote AAB's (70+ MB) over een trage CI-verbinding mogen niet na 60s
# afkappen; de standaard socket-timeout veroorzaakte TimeoutError's.
socket.setdefaulttimeout(300)


def build_service():
    raw = os.environ.get("PLAY_SERVICE_ACCOUNT_JSON", "").strip()
    if not raw:
        print("PLAY_SERVICE_ACCOUNT_JSON ontbreekt", file=sys.stderr)
        return None
    info = json.loads(raw)
    creds = service_account.Credentials.from_service_account_info(
        info, scopes=SCOPES
    )
    return build("androidpublisher", "v3", credentials=creds, cache_discovery=False)


from pathlib import Path


def load_release_notes(metadata_dir="android/fastlane/metadata/android", max_chars=500):
    """Lees release-notes per taal uit fastlane metadata (max 500 tekens per Play Store-limiet)."""
    base = Path(metadata_dir)
    if not base.is_dir():
        return []
    notes = []
    for locale_dir in sorted(base.iterdir()):
        changelog = locale_dir / "changelogs" / "default.txt"
        if not changelog.is_file():
            continue
        text = changelog.read_text(encoding="utf-8").strip()
        if not text:
            continue
        if len(text) > max_chars:
            text = text[: max_chars - 1].rstrip() + "…"
        notes.append({"language": locale_dir.name, "text": text})
    return notes


def _upload_once(service, aab, package, track, status, name, release_notes=None):
    edit_id = (
        service.edits().insert(body={}, packageName=package).execute()["id"]
    )
    media = MediaFileUpload(
        aab,
        mimetype="application/octet-stream",
        resumable=True,
        chunksize=8 * 1024 * 1024,
    )
    bundle = (
        service.edits()
        .bundles()
        .upload(packageName=package, editId=edit_id, media_body=media)
        .execute()
    )
    version_code = bundle["versionCode"]

    release_body = {
        "versionCodes": [str(version_code)],
        "status": status,
        "name": name or f"Ritme {version_code}",
    }
    if release_notes:
        release_body["releaseNotes"] = release_notes

    service.edits().tracks().update(
        packageName=package,
        editId=edit_id,
        track=track,
        body={
            "track": track,
            "releases": [release_body],
        },
    ).execute()

    try:
        service.edits().commit(packageName=package, editId=edit_id).execute()
    except Exception as e:  # noqa: BLE001 - Google gebruikt een generieke HttpError
        if "changesNotSentForReview" not in str(e) and "changesNotSentForReview" not in repr(e):
            raise
        # Google eist soms dat de developer zelf op 'Send for review' drukt.
        service.edits().commit(
            packageName=package,
            editId=edit_id,
            changesNotSentForReview=True,
        ).execute()

    print(f"PUBLISHED versionCode={version_code} track={track} status={status}")
    return version_code


def upload(aab, package, track, status, name, pogingen=3, metadata_dir="android/fastlane/metadata/android"):
    service = build_service()
    if service is None:
        return 2

    release_notes = load_release_notes(metadata_dir)
    if release_notes:
        langs = ", ".join(n["language"] for n in release_notes)
        print(f"Release notes geladen voor: {langs}")

    laatste = None
    for poging in range(1, pogingen + 1):
        try:
            _upload_once(service, aab, package, track, status, name, release_notes=release_notes)
            return 0
        except (TimeoutError, OSError) as e:
            # Netwerkstoringen (timeout, reset) zijn vaak tijdelijk; een
            # nieuwe edit starten is veilig, want de vorige is nooit gecommit.
            laatste = e
            print(f"Uploadpoging {poging}/{pogingen} mislukt: {e}", file=sys.stderr)
            if poging < pogingen:
                time.sleep(5 * poging)
    print(f"Upload definitief mislukt: {laatste}", file=sys.stderr)
    return 1


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--aab", required=True, help="pad naar app-release.aab")
    ap.add_argument("--package", default="com.ritme.ritme.v2")
    ap.add_argument("--track", default="internal", choices=["internal", "alpha", "beta", "production"])
    ap.add_argument("--status", default="completed", choices=["draft", "completed", "halted", "inProgress"])
    ap.add_argument("--name", default="")
    ap.add_argument("--metadata-dir", default="android/fastlane/metadata/android")
    args = ap.parse_args()
    return upload(
        args.aab,
        args.package,
        args.track,
        args.status,
        args.name,
        metadata_dir=args.metadata_dir,
    )


if __name__ == "__main__":
    sys.exit(main())
