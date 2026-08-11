# mTLS Demo: Go Client ↔ Nginx

Architecture:

```text
Go Client  --- mTLS (mutual TLS handshake) --->  Nginx (:8443)
   |  presents client.crt/key                    |  presents server.crt/key
   |  verifies server.crt via ca.crt             |  verifies client.crt via ca.crt (ssl_verify_client)
```

## Project Structure

```text
mtls-demo/
├── certs/
│   ├── generate-certs.sh   # generates all certificates
│   ├── ca.crt / ca.key     # Certificate Authority (trust anchor)
│   ├── server.crt / .key   # certificate presented by Nginx
│   └── client.crt / .key   # certificate presented by the Go client
├── nginx/
│   └── nginx.conf          # Nginx configuration with ssl_verify_client on
├── server-static/
│   └── index.html          # page returned when mTLS authentication succeeds
├── client/
│   ├── main.go             # Go client that performs the mTLS request
│   └── go.mod
└── docker-compose.yml       # starts Nginx with the certificates mounted
```

---

## Step 1 — Generate the Certificates

```bash
cd mtls-demo/certs
chmod +x generate-certs.sh
./generate-certs.sh
```

What the script does, step by step:

1. **Creates the CA**: a private key (`ca.key`) and a self-signed root
   certificate (`ca.crt`). This is your **trust authority**, which signs all
   the other certificates. `ca.crt` is the certificate you distribute as
   the **trust anchor** to both Nginx and the Go client. `ca.key` must **never**
   leave your machine in a real project.

2. **Creates the server certificate**:

   * generates a private key / CSR pair for Nginx
   * the CA signs the CSR → `server.crt`
   * adds a `subjectAltName` (`localhost`, `127.0.0.1`): this is **required**
     for proper hostname/IP verification; the CN alone is not sufficient for
     modern TLS clients such as Go

3. **Creates the client certificate** in the same way, with
   `extendedKeyUsage = clientAuth` → `client.crt` + `client.key`, which are
   used by the Go application to authenticate itself.

Result: 6 certificate/key files in `certs/` (`ca.*`, `server.*`, `client.*`).

---

## Step 2 — Start Nginx with mTLS Enabled

Two key lines in `nginx/nginx.conf` perform the mTLS client verification:

```nginx
ssl_client_certificate /etc/nginx/certs/ca.crt;  # trust anchor
ssl_verify_client on;                             # requires and verifies the client certificate
```

Start Nginx with Docker:

```bash
cd mtls-demo
docker compose up -d
```

Nginx is now listening at:

```text
https://localhost:8443
```

Quick test (this should intentionally fail without a client certificate):

```bash
curl -k https://localhost:8443/
# -> TLS error: "curl: (56) ... alert certificate required" or similar
```

Test with a client certificate (this should succeed):

```bash
curl --cacert certs/ca.crt \
     --cert certs/client.crt \
     --key certs/client.key \
     https://localhost:8443/
```

If you see the HTML page:

```text
✅ mTLS Authentication Successful
```

then Nginx mTLS is working correctly.

---

## Step 3 — Run the Go Client

```bash
cd mtls-demo/client
go run main.go
```

What the `main.go` code does:

1. Loads `client.crt` + `client.key` using `tls.LoadX509KeyPair` → these are
   the credentials the client will **present** to Nginx during the TLS handshake.

2. Loads `ca.crt` into an `x509.CertPool` → this is the client's **trust pool**,
   used to verify that the certificate presented by Nginx was signed by your
   trusted CA.

3. Builds a `tls.Config` containing both elements and creates an `http.Client`
   that uses this TLS configuration.

4. Sends a `GET` request to:

```text
https://localhost:8443/
```

If everything is configured correctly, you should get:

```text
HTTP Status: 200 OK
--- Server Response ---
<!DOCTYPE html>
...
✅ mTLS Authentication Successful!
```

---

## Step 4 — Intentionally Break mTLS

Here are some useful experiments to better understand how mTLS works:

* **Remove `Certificates` from the `tls.Config`** on the Go side → Nginx
  should reject the connection with a `certificate required` error.

* **Change `ServerName`** to something other than `localhost` → the Go client
  should reject Nginx because the hostname does not match the server
  certificate, for example:
  `x509: certificate is valid for localhost, not autrechose`.

* **Generate a second client using a different CA** → Nginx should reject
  the connection because the client certificate was not signed by the CA
  configured in `ssl_client_certificate`.

* **Let a certificate expire** (`-days 1` and wait) → the TLS handshake
  should be rejected when the certificate is no longer valid.

These experiments are one of the best ways to understand the role of each
component: CA, CSR, certificate, private key, and trust pool.

---

## Going Further

* Add a real Go backend behind Nginx. Nginx can forward requests over HTTP
  and potentially pass the authenticated client's identity through headers
  such as `$ssl_client_s_dn`.

* Use mTLS with the Nginx `stream` module for TCP traffic, so that TLS/mTLS
  can be handled differently from standard HTTP proxying.

* Add certificate revocation using CRLs or OCSP to simulate a scenario where
  a client certificate is revoked before it expires.
