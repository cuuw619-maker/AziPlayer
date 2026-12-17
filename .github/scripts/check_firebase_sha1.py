#!/usr/bin/env python3
"""Compare the release keystore SHA-1 certificate against app/google-services.json."""

import json
import sys


def main() -> int:
    if len(sys.argv) < 3:
        print("Usage: check_firebase_sha1.py <release_sha1> <release_sha256> [google_services_path]")
        return 0

    release_sha1 = sys.argv[1].strip()
    release_sha256 = sys.argv[2].strip()
    gs_path = sys.argv[3] if len(sys.argv) > 3 else "app/google-services.json"
    release_sha1_norm = release_sha1.replace(":", "").lower()

    with open(gs_path, "r", encoding="utf-8") as f:
        gs = json.load(f)

    project_id = gs.get("project_info", {}).get("project_id", "")
    hashes = []
    for client in gs.get("client", []):
        pkg = client.get("client_info", {}).get("android_client_info", {}).get("package_name", "")
        if pkg == "com.azi.player":
            for oauth in client.get("oauth_client", []):
                h = oauth.get("android_info", {}).get("certificate_hash")
                if h:
                    hashes.append(h.lower())

    if project_id and project_id != "gen-lang-client-0248612944":
        print(
            f"::warning::app/google-services.json uses project_id='{project_id}', whereas app/src/main/res/values/firebase_applet_config.xml targets Firestore database in 'gen-lang-client-0248612944'. Profiles may fail to load unless using the same Firebase project."
        )

    if release_sha1_norm and release_sha1_norm not in hashes:
        print(
            f"::warning::Release signing SHA-1 ({release_sha1}) is NOT listed in app/google-services.json (registered hashes: {hashes}). Google Sign-In in app-release.apk will fail until you add SHA-1 '{release_sha1}' and SHA-256 '{release_sha256}' in Firebase Console -> Project '{project_id or 'gen-lang-client-0248612944'}' -> com.azi.player, and update app/google-services.json."
        )
    else:
        print("Verified Release SHA-1 matches app/google-services.json cleanly.")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
