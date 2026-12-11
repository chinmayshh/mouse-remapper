#!/bin/zsh
# Creates a persistent self-signed code-signing identity ("Mouse Remapper Local")
# in the login keychain. Signing with the same identity on every build keeps the
# app's designated requirement stable, so Accessibility / Input Monitoring grants
# survive rebuilds (ad-hoc signing produces a new identity hash on every build,
# which resets TCC permissions each time).
#
# This is for local development only — it is not a Developer ID and won't pass
# Gatekeeper on other Macs. For distribution, sign with an Apple certificate.
set -euo pipefail

IDENTITY_NAME="Mouse Remapper Local"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

if security find-identity -p codesigning 2>/dev/null | grep -q "$IDENTITY_NAME"; then
  echo "Identity '$IDENTITY_NAME' already exists — nothing to do."
  exit 0
fi

echo "==> Generating self-signed code-signing certificate"
cat > "$TMP_DIR/openssl.cnf" <<'EOF'
[ req ]
distinguished_name = dn
x509_extensions = v3_code_signing
prompt = no

[ dn ]
CN = Mouse Remapper Local
O = Mouse Remapper

[ v3_code_signing ]
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
basicConstraints = critical, CA:false
EOF

openssl req -x509 -newkey rsa:2048 -nodes \
  -keyout "$TMP_DIR/key.pem" -out "$TMP_DIR/cert.pem" \
  -days 3650 -config "$TMP_DIR/openssl.cnf" 2>/dev/null

P12_PASSWORD="mouse-remapper-local"
# -legacy: OpenSSL 3's default PKCS#12 algorithms are rejected by macOS's importer.
openssl pkcs12 -export -legacy -password "pass:$P12_PASSWORD" \
  -out "$TMP_DIR/identity.p12" -name "$IDENTITY_NAME" \
  -inkey "$TMP_DIR/key.pem" -in "$TMP_DIR/cert.pem" 2>/dev/null \
  || openssl pkcs12 -export -password "pass:$P12_PASSWORD" \
  -out "$TMP_DIR/identity.p12" -name "$IDENTITY_NAME" \
  -inkey "$TMP_DIR/key.pem" -in "$TMP_DIR/cert.pem" 2>/dev/null

echo "==> Importing into login keychain"
security import "$TMP_DIR/identity.p12" \
  -k "$HOME/Library/Keychains/login.keychain-db" \
  -P "$P12_PASSWORD" -A -T /usr/bin/codesign

echo "==> Identities now available:"
security find-identity -v -p codesigning || true
echo "Done. ./Scripts/build-app.sh will now sign with '$IDENTITY_NAME' automatically."
