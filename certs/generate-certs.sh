#!/bin/bash
# ==========================================================
# Generate all certificates for the mTLS demo
# CA -> Server Certificate (Nginx) + Client Certificate (Go)
#
# NOTE 1: each openssl command is on a SINGLE line (no \
# line continuation) to avoid CRLF/LF line-ending issues
# on Windows (Git Bash / MINGW64).
#
# NOTE 2: MSYS_NO_PATHCONV=1 prevents Git Bash from
# converting arguments like "/C=TN/ST=..." into Windows
# paths, which would otherwise break the -subj argument
# of the openssl commands.
# ==========================================================
set -e
export MSYS_NO_PATHCONV=1

DAYS_CA=3650      # 10 years for the CA
DAYS_CERT=825     # ~2 years for server/client certificates

echo "== 1. Generating the CA (Certificate Authority) =="

# CA private key (keep it secret, never distribute it)
openssl genrsa -out ca.key 4096

# Self-signed root CA certificate (this is the trust anchor)
openssl req -x509 -new -nodes -key ca.key -sha256 -days $DAYS_CA -out ca.crt -subj "/C=TN/ST=Tunis/L=Lac 2/O=MonOrg/OU=CA/CN=MonOrg Root CA"

echo "== 2. Generating the SERVER certificate (for Nginx) =="

# Server private key
openssl genrsa -out server.key 2048

# Server CSR (Certificate Signing Request)
openssl req -new -key server.key -out server.csr -subj "/C=TN/ST=Tunis/L=Lac 2/O=MonOrg/OU=Server/CN=localhost"

# Extensions file: required for the client to accept
# the server certificate (SAN = Subject Alternative Name)
cat > server-ext.cnf <<EOF
subjectAltName = DNS:localhost,IP:127.0.0.1
extendedKeyUsage = serverAuth
EOF

# Sign the server CSR with the CA -> generates server.crt
openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out server.crt -days $DAYS_CERT -sha256 -extfile server-ext.cnf

echo "== 3. Generating the CLIENT certificate (for the Go app) =="

# Client private key
openssl genrsa -out client.key 2048

# Client CSR (Certificate Signing Request)
openssl req -new -key client.key -out client.csr -subj "/C=TN/ST=Tunis/L=Lac 2/O=MonOrg/OU=Client/CN=go-client-01"

cat > client-ext.cnf <<EOF
extendedKeyUsage = clientAuth
EOF

# Sign the client CSR with the CA -> generates client.crt
openssl x509 -req -in client.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out client.crt -days $DAYS_CERT -sha256 -extfile client-ext.cnf

echo "== Cleaning up intermediate files (CSR, ext) =="
rm -f server.csr client.csr server-ext.cnf client-ext.cnf ca.srl

echo ""
echo "  Done. Files generated in $(pwd):"
echo "  ca.crt         -> Root CA certificate (trust anchor, give to Nginx AND the client)"
echo "  ca.key         -> CA private key (SECRET, never distribute)"
echo "  server.crt/key -> for Nginx"
echo "  client.crt/key -> for the Go app"
ls -la *.crt *.key