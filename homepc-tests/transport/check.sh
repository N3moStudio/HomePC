#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
# Fetch dependencies before setting a private, test-only trust store.
cargo test --locked --no-run
umask 077
fixture=$(mktemp -d)
trap 'rm -f "$fixture"/{server.key,server.crt,server.p12} && rmdir "$fixture"' EXIT
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -sha256 \
  -subj /CN=atlas.tail123.ts.net -addext 'subjectAltName=DNS:atlas.tail123.ts.net' \
  -keyout "$fixture/server.key" -out "$fixture/server.crt" 2>/dev/null
openssl pkcs12 -export -inkey "$fixture/server.key" -in "$fixture/server.crt" \
  -out "$fixture/server.p12" -passout pass:
SSL_CERT_FILE="$fixture/server.crt" HOMEPC_TEST_P12="$fixture/server.p12" \
  timeout 60 cargo test --locked --offline
cargo check --locked --target aarch64-apple-ios
