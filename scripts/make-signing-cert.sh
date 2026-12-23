#!/bin/bash
# Creates a self-signed code signing certificate: <dir>/signing.p12.
# The password is read from P12_PASSWORD. Releases must all use the same certificate,
# because macOS ties the app's Accessibility and Microphone permissions to it.
set -euo pipefail

DIR="${1:?usage: P12_PASSWORD=... make-signing-cert.sh <dir>}"
: "${P12_PASSWORD:?}"
umask 077
mkdir -p "$DIR"
[ ! -e "$DIR/signing.p12" ] || { echo "$DIR/signing.p12 already exists" >&2; exit 1; }

cat > "$DIR/cert.cnf" <<'CNF'
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = Speak2Giga Release Signing
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$DIR/cert.cnf" \
  -keyout "$DIR/key.pem" -out "$DIR/cert.pem" 2>/dev/null
# macOS `security import` only reads the older PKCS#12 encryption.
openssl pkcs12 -export -inkey "$DIR/key.pem" -in "$DIR/cert.pem" -name "Speak2Giga Release Signing" \
  -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1 \
  -passout env:P12_PASSWORD -out "$DIR/signing.p12"
rm "$DIR/key.pem" "$DIR/cert.cnf"
