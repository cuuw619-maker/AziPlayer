#!/usr/bin/env bash
set -euo pipefail

# Safe Android Keystore decoder and validator for GitHub Actions.
# Never logs secret values, passwords, or key material.

KEYSTORE_OUT="${1:?Usage: verify_keystore.sh <output-keystore-path>}"
APP_KEY_VALUE="${APP_KEY_SECRET:-}"
STORE_PASS_VALUE="${STORE_PASSWORD:-}"
KEY_PASS_VALUE="${KEY_PASSWORD:-}"

if [ -z "$APP_KEY_VALUE" ]; then
  echo "::error::GitHub Secret 'APP_KEY' (or 'App_Key') is missing or empty. Refusing to create a temporary keystore."
  exit 1
fi

if [ -z "$STORE_PASS_VALUE" ]; then
  echo "::error::GitHub Secret 'STORE_PASSWORD' is missing or empty."
  exit 1
fi

if [ -z "$KEY_PASS_VALUE" ]; then
  echo "::error::GitHub Secret 'KEY_PASSWORD' is missing or empty."
  exit 1
fi

python3 - "$KEYSTORE_OUT" <<'PY'
import base64
import binascii
import os
import re
import sys

out_path = sys.argv[1]
raw = os.environ.get("APP_KEY_SECRET", "")

# Strip UTF-8 BOM and surrounding whitespace/quotes safely without printing any secret text.
cleaned = raw.lstrip("\ufeff").strip()
if len(cleaned) >= 2 and (
    (cleaned.startswith('"') and cleaned.endswith('"'))
    or (cleaned.startswith("'") and cleaned.endswith("'"))
):
    cleaned = cleaned[1:-1].strip()

has_pem_header = "-----BEGIN" in cleaned
compact = re.sub(r"\s+", "", cleaned)

if has_pem_header:
    print(
        f"::error::APP_KEY appears to contain PEM text instead of a Base64-encoded JKS/PKCS12 keystore file (input_chars={len(compact)})."
    )
    sys.exit(1)

is_std_b64 = bool(re.fullmatch(r"[A-Za-z0-9+/=]+", compact))
is_url_b64 = bool(re.fullmatch(r"[A-Za-z0-9\-_=]+", compact))

if not compact or (not is_std_b64 and not is_url_b64):
    invalid_count = len(re.findall(r"[^A-Za-z0-9+/=\-_]", compact))
    print(
        f"::error::APP_KEY is not valid Base64 (length={len(compact)} chars, invalid_chars={invalid_count}). Encode your .jks/.p12 keystore with: base64 -w 0 my-upload-key.jks"
    )
    sys.exit(1)

# Restore missing '=' padding only if length mod 4 is 2 or 3 (mod 4 == 1 is always invalid).
if len(compact) % 4 == 1:
    print(
        f"::error::APP_KEY Base64 length ({len(compact)}) is invalid (mod 4 == 1); secret may be truncated."
    )
    sys.exit(1)
if len(compact) % 4 != 0:
    compact += "=" * (4 - (len(compact) % 4))

try:
    if is_std_b64:
        decoded = base64.b64decode(compact, validate=True)
    else:
        decoded = base64.urlsafe_b64decode(compact)
except (binascii.Error, ValueError) as exc:
    print(
        f"::error::Failed to Base64-decode APP_KEY (length={len(compact)} chars): {type(exc).__name__}"
    )
    sys.exit(1)

if len(decoded) < 32:
    print(
        f"::error::Decoded APP_KEY is too small ({len(decoded)} bytes) to be a valid JKS/PKCS12 keystore."
    )
    sys.exit(1)

magic4 = decoded[:4]
is_jks = magic4 == b"\xfe\xed\xfe\xed"
is_jceks = magic4 == b"\xce\xce\xce\xce"
is_pkcs12 = decoded[0:1] == b"\x30"

if not (is_jks or is_jceks or is_pkcs12):
    print(
        f"::error::Decoded APP_KEY ({len(decoded)} bytes, header=0x{magic4.hex()}) is not a recognized JKS, JCEKS, or PKCS12 keystore."
    )
    sys.exit(1)

detected_hint = "JKS" if is_jks else ("JCEKS" if is_jceks else "PKCS12")
with open(out_path, "wb") as f:
    f.write(decoded)
os.chmod(out_path, 0o600)
print(f"Decoded APP_KEY cleanly (bytes={len(decoded)}, binary_header={detected_hint}).")
PY

VERIFIER_DIR="$(mktemp -d)"
trap 'rm -rf "$VERIFIER_DIR"' EXIT

cat > "${VERIFIER_DIR}/VerifyKeystore.java" <<'JAVA'
import java.io.File;
import java.io.IOException;
import java.security.Key;
import java.security.KeyStore;
import java.security.KeyStoreException;
import java.security.NoSuchAlgorithmException;
import java.security.UnrecoverableKeyException;
import java.security.cert.Certificate;
import java.security.cert.CertificateException;

public final class VerifyKeystore {
    public static void main(String[] args) {
        if (args.length < 1) {
            System.err.println("::error::Internal verifier error: missing keystore path.");
            System.exit(2);
        }

        File keystoreFile = new File(args[0]);
        String storePassEnv = System.getenv("STORE_PASSWORD");
        String keyPassEnv = System.getenv("KEY_PASSWORD");
        char[] storePass = storePassEnv != null ? storePassEnv.toCharArray() : new char[0];
        char[] keyPass = keyPassEnv != null ? keyPassEnv.toCharArray() : new char[0];
        final String requiredAlias = "upload";

        KeyStore ks;
        try {
            ks = KeyStore.getInstance(keystoreFile, storePass);
        } catch (IOException e) {
            Throwable cause = e.getCause();
            if (cause instanceof UnrecoverableKeyException || (e.getMessage() != null && e.getMessage().toLowerCase().contains("password"))) {
                System.err.println("::error::Failed to open keystore: STORE_PASSWORD is incorrect.");
            } else {
                System.err.println("::error::Failed to open keystore: invalid keystore format or corrupted data (" + e.getClass().getSimpleName() + ").");
            }
            System.exit(1);
            return;
        } catch (KeyStoreException | NoSuchAlgorithmException | CertificateException e) {
            System.err.println("::error::Keystore format/load failure: " + e.getClass().getSimpleName());
            System.exit(1);
            return;
        }

        String storeType = ks.getType();
        int entryCount = 0;
        try {
            entryCount = ks.size();
            if (!ks.containsAlias(requiredAlias)) {
                System.err.println("::error::Alias '" + requiredAlias + "' not found in " + storeType + " keystore (entry_count=" + entryCount + "). Update keystore alias to 'upload'.");
                System.exit(1);
            }
            if (!ks.isKeyEntry(requiredAlias)) {
                System.err.println("::error::Alias '" + requiredAlias + "' in " + storeType + " keystore is not a private key entry.");
                System.exit(1);
            }
        } catch (KeyStoreException e) {
            System.err.println("::error::Failed inspecting aliases in " + storeType + " keystore: " + e.getClass().getSimpleName());
            System.exit(1);
        }

        try {
            Key key = ks.getKey(requiredAlias, keyPass);
            if (key == null) {
                System.err.println("::error::Private key for alias '" + requiredAlias + "' is null in " + storeType + " keystore.");
                System.exit(1);
            }
        } catch (UnrecoverableKeyException e) {
            System.err.println("::error::KEY_PASSWORD is incorrect for alias '" + requiredAlias + "' in " + storeType + " keystore.");
            System.exit(1);
        } catch (KeyStoreException | NoSuchAlgorithmException e) {
            System.err.println("::error::Failed unlocking private key for alias '" + requiredAlias + "': " + e.getClass().getSimpleName());
            System.exit(1);
        }

        try {
            Certificate cert = ks.getCertificate(requiredAlias);
            if (cert == null) {
                System.err.println("::error::Certificate for alias '" + requiredAlias + "' is missing in " + storeType + " keystore.");
                System.exit(1);
            }
        } catch (KeyStoreException e) {
            System.err.println("::error::Failed reading certificate for alias '" + requiredAlias + "': " + e.getClass().getSimpleName());
            System.exit(1);
        }

        System.out.println("Verified " + storeType + " keystore cleanly (entries=" + entryCount + ", alias='" + requiredAlias + "' private key unlocked).");
    }
}
JAVA

java "${VERIFIER_DIR}/VerifyKeystore.java" "$KEYSTORE_OUT"
