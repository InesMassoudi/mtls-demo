package main

import (
	"crypto/tls"
	"crypto/x509"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
)

func main() {
	// 1. Load client certificate + private key
	//    -> This is what the client will PRESENT to Nginx for mTLS authentication
	clientCert, err := tls.LoadX509KeyPair(
		"../certs/client.crt",
		"../certs/client.key",
	)
	if err != nil {
		log.Fatalf("Failed to load client certificate: %v", err)
	}
	log.Println("Client certificate loaded successfully")

	// 2. Load the CA certificate
	//    -> This is the client's TRUSTSTORE: it is used to verify
	//       that the certificate presented by Nginx is signed by
	//       a trusted Certificate Authority.
	caCert, err := os.ReadFile("../certs/ca.crt")
	if err != nil {
		log.Fatalf("Failed to read CA certificate file: %v", err)
	}
	log.Println("CA certificate file read successfully")

	// Create a new certificate pool and add the CA certificate
	caCertPool := x509.NewCertPool()
	if !caCertPool.AppendCertsFromPEM(caCert) {
		log.Fatal("Failed to add CA certificate to the certificate pool")
	}
	log.Println("CA certificate added to trust store")

	// 3. Build the client TLS configuration
	tlsConfig := &tls.Config{
		// Client certificate to present to the server during TLS handshake
		Certificates: []tls.Certificate{clientCert},
		
		// Root CAs to verify the server certificate against
		RootCAs: caCertPool,
		
		// ServerName must match the SAN or CN in the server certificate
		ServerName: "localhost",
		
		// Enable debug logging for TLS handshake (disabled by default)
		// In production, set this to false or remove it
		InsecureSkipVerify: false,
	}
	log.Println("TLS configuration built successfully")

	// Create HTTP transport with custom TLS configuration
	transport := &http.Transport{
		TLSClientConfig: tlsConfig,
	}

	// Create HTTP client with the custom transport
	httpClient := &http.Client{
		Transport: transport,
	}
	log.Println("HTTP client initialized with mTLS configuration")

	// 4. Make HTTPS request to Nginx
	url := "https://localhost:8443/"
	log.Printf("Attempting to connect to %s", url)
	
	// Send GET request with mTLS
	resp, err := httpClient.Get(url)
	if err != nil {
		log.Fatalf("mTLS request failed: %v", err)
	}
	defer resp.Body.Close()
	log.Printf("Request successful - Status: %s", resp.Status)

	// Read response body
	body, err := io.ReadAll(resp.Body)
	if err != nil {
		log.Printf("Warning: Failed to read response body: %v", err)
	}
	
	// Log connection details
	log.Printf("Protocol version: %s", resp.Proto)
	log.Printf("Content length: %d bytes", resp.ContentLength)
	log.Printf("Response headers: %v", resp.Header)

	// Display results
	fmt.Println("\n=== RESPONSE DETAILS ===")
	fmt.Printf("HTTP Status: %s\n", resp.Status)
	fmt.Println("--- Server Response ---")
	fmt.Println(string(body))
	fmt.Println("=== END OF RESPONSE ===")
	
	log.Println("Request completed successfully")
}