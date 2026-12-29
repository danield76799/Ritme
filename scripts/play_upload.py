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


def _sync_metadata(service, package, edit_id, metadata_dir="android/fastlane/metadata/android"):
    """Upload winkelteksten, feature graphic en phoneScreenshots per taal."""
    base = Path(metadata_dir)
    if not base.is_dir():
        print(f"Metadata-map ontbreekt: {base}")
        return

    for locale_dir in sorted(p for p in base.iterdir() if p.is_dir()):
        locale = locale_dir.name
        title_p = locale_dir / "title.txt"
        short_p = locale_dir / "short_description.txt"
        full_p = locale_dir / "full_description.txt"
        if title_p.is_file() and short_p.is_file() and full_p.is_file():
            service.edits().listings().update(
                packageName=package,
                editId=edit_id,
                language=locale,
                body={
                    "language": locale,
                    "title": title_p.read_text(encoding="utf-8").strip(),
                    "shortDescription": short_p.read_text(encoding="utf-8").strip(),
                    "fullDescription": full_p.read_text(encoding="utf-8").strip(),
                },
            ).execute()
            print(f"Listing bijgewerkt: {locale}")

        images_dir = locale_dir / "images"
        fg = images_dir / "featureGraphic.png"
        if fg.is_file():
            service.edits().images().deleteall(
                packageName=package,
                editId=edit_id,
                language=locale,
                imageType="featureGraphic",
            ).execute()
            service.edits().images().upload(
                packageName=package,
                editId=edit_id,
                language=locale,
                imageType="featureGraphic",
                media_body=MediaFileUpload(str(fg), mimetype="image/png"),
            ).execute()
            print(f"Feature graphic geüpload: {locale}")

        shots_dir = images_dir / "phoneScreenshots"
        if shots_dir.is_dir():
            shots = sorted(shots_dir.glob("*.png"))
            if shots:
                service.edits().images().deleteall(
                    packageName=package,
                    editId=edit_id,
                    language=locale,
                    imageType="phoneScreenshots",
                ).execute()
                for shot in shots:
                    service.edits().images().upload(
                        packageName=package,
                        editId=edit_id,
                        language=locale,
                        imageType="phoneScreenshots",
                        media_body=MediaFileUpload(str(shot), mimetype="image/png"),
                    ).execute()
                print(f"{len(shots)} phoneScreenshots geüpload: {locale}")


def _commit_edit(service, package, edit_id):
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


def _upload_once(
    service,
    aab,
    package,
    track,
    status,
    name,
    release_notes=None,
    upload_metadata=False,
    metadata_dir="android/fastlane/metadata/android",
):
    edit_id = (
        service.edits().insert(body={}, packageName=package).execute()["id"]
    )
    version_code = None
    if aab:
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

    if upload_metadata:
        _sync_metadata(service, package, edit_id, metadata_dir=metadata_dir)

    _commit_edit(service, package, edit_id)

    if version_code is not None:
        print(f"PUBLISHED versionCode={version_code} track={track} status={status}")
    else:
        print("PUBLISHED metadata/screenshots")
    return version_code


def upload(
    aab,
    package,
    track,
    status,
    name,
    pogingen=3,
    metadata_dir="android/fastlane/metadata/android",
    upload_metadata=False,
):
    service = build_service()
    if service is None:
        return 2

    release_notes = load_release_notes(metadata_dir) if aab else []
    if release_notes:
        langs = ", ".join(n["language"] for n in release_notes)
        print(f"Release notes geladen voor: {langs}")

    laatste = None
    for poging in range(1, pogingen + 1):
        try:
            _upload_once(
                service,
                aab,
                package,
                track,
                status,
                name,
                release_notes=release_notes,
                upload_metadata=upload_metadata,
                metadata_dir=metadata_dir,
            )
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
    ap.add_argument("--aab", default="", help="pad naar app-release.aab")
    ap.add_argument("--package", default="com.ritme.ritme.v2")
    ap.add_argument("--track", default="internal", choices=["internal", "alpha", "beta", "production"])
    ap.add_argument("--status", default="completed", choices=["draft", "completed", "halted", "inProgress"])
    ap.add_argument("--name", default="")
    ap.add_argument("--metadata-dir", default="android/fastlane/metadata/android")
    ap.add_argument("--upload-metadata", action="store_true", help="upload ook winkelteksten, feature graphic en screenshots")
    ap.add_argument("--metadata-only", action="store_true", help="upload alleen winkelteksten, feature graphic en screenshots (geen AAB)")
    args = ap.parse_args()
    if not args.metadata_only and not args.aab:
        ap.error("--aab is verplicht tenzij --metadata-only is opgegeven")
    return upload(
        "" if args.metadata_only else args.aab,
        args.package,
        args.track,
        args.status,
        args.name,
        metadata_dir=args.metadata_dir,
        upload_metadata=args.upload_metadata or args.metadata_only,
    )


if __name__ == "__main__":
    sys.exit(main())
