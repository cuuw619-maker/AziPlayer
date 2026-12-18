#!/usr/bin/env python3
"""Validate app/json/json.json structure and compare release keystore SHA-1 against it."""

import json
import os
import sys


def main() -> int:
    if len(sys.argv) < 3:
        print("Usage: check_firebase_sha1.py <release_sha1> <release_sha256> [firebase_json_path]")
        return 1

    release_sha1 = sys.argv[1].strip()
    release_sha256 = sys.argv[2].strip()
    gs_path = sys.argv[3] if len(sys.argv) > 3 else "app/json/json.json"
    release_sha1_norm = release_sha1.replace(":", "").lower()

    if not os.path.isfile(gs_path) or os.path.getsize(gs_path) == 0:
        print(f"::error::Firebase configuration file '{gs_path}' is missing or empty.")
        return 1

    try:
        with open(gs_path, "r", encoding="utf-8") as f:
            gs = json.load(f)
    except Exception as exc:
        print(f"::error::Firebase configuration file '{gs_path}' contains invalid JSON: {exc}")
        return 1

    if not isinstance(gs, dict):
        print(f"::error::Firebase configuration file '{gs_path}' must contain a JSON object.")
        return 1

    project_id = str(gs.get("project_info", {}).get("project_id", "")).strip()
    if not project_id:
        print(f"::error::Firebase configuration '{gs_path}' is missing 'project_info.project_id'.")
        return 1

    clients = gs.get("client")
    if not isinstance(clients, list) or not clients:
        print(f"::error::Firebase configuration '{gs_path}' must contain a non-empty 'client' array.")
        return 1

    matched_client = None
    hashes = []
    for client in clients:
        if not isinstance(client, dict):
            continue
        pkg = (
            client.get("client_info", {})
            .get("android_client_info", {})
            .get("package_name", "")
        )
        if pkg == "com.azi.player":
            matched_client = client
            for oauth in client.get("oauth_client", []):
                if isinstance(oauth, dict):
                    h = oauth.get("android_info", {}).get("certificate_hash")
                    if h:
                        hashes.append(str(h).lower())

    if matched_client is None:
        print(f"::error::Firebase configuration '{gs_path}' does not contain an Android client for 'com.azi.player'.")
        return 1

    api_keys = matched_client.get("api_key")
    has_api_key = isinstance(api_keys, list) and any(
        isinstance(k, dict) and str(k.get("current_key", "")).strip()
        for k in api_keys
    )
    if not has_api_key:
        print(f"::error::Firebase configuration '{gs_path}' for 'com.azi.player' is missing 'api_key[0].current_key'.")
        return 1

    if project_id != "gen-lang-client-0248612944":
        print(
            f"::warning::{gs_path} uses project_id='{project_id}', whereas app/src/main/res/values/firebase_applet_config.xml targets Firestore database in 'gen-lang-client-0248612944'. Profiles may fail to load unless using the same Firebase project."
        )

    if release_sha1_norm and release_sha1_norm not in hashes:
        print(
            f"::warning::Release signing SHA-1 ({release_sha1}) is NOT listed in {gs_path} (registered hashes: {hashes}). Google Sign-In in app-release.apk will fail until you add SHA-1 '{release_sha1}' and SHA-256 '{release_sha256}' in Firebase Console -> Project '{project_id}' -> com.azi.player, and update {gs_path}."
        )
    else:
        print(f"Verified Firebase JSON at {gs_path} (project_id={project_id}) and release SHA-1 match.")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
