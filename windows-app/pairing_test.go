package main

import (
	"os"
	"strings"
	"testing"
)

const (
	sampleStatus = `{"BackendState":"Running","Self":{"Online":true,"DNSName":"ATLAS.tail123.ts.net."}}`
	sampleServe  = `{"TCP":{"8443":{"TCPForward":"127.0.0.1:21118","TerminateTLS":"atlas.tail123.ts.net"}}}`
)

func fixture() result {
	return inspect([]byte(sampleStatus), []byte(sampleServe), check{true, "RustDesk is listening on port 21118."})
}

func TestPairingQRCode(t *testing.T) {
	s := fixture()
	if s.QR == nil || s.QR.Content != "homepc-v1:atlas.tail123.ts.net" || s.CanConfigure {
		t.Fatalf("unexpected pairing result: %+v", s)
	}
	if out := os.Getenv("HOMEPC_QR_OUT"); out != "" {
		if err := s.QR.WriteFile(-8, out); err != nil {
			t.Fatal(err)
		}
	}
}

func TestInvalidSetupNeverShowsCode(t *testing.T) {
	for _, tc := range []struct {
		title, status, serve string
		rust                 bool
	}{
		{"offline", strings.Replace(sampleStatus, "true", "false", 1), sampleServe, true},
		{"unexpected name", strings.Replace(sampleStatus, "ts.net", "ts.net.example.com", 1), sampleServe, true},
		{"unknown Tailscale", "", sampleServe, true},
		{"unknown Serve", sampleStatus, "", true},
		{"no RustDesk", sampleStatus, sampleServe, false},
		{"wrong host", sampleStatus, strings.Replace(sampleServe, "atlas.", "other.", 1), true},
		{"different destination", sampleStatus, strings.Replace(sampleServe, "127.0.0.1", "10.0.0.1", 1), true},
		{"proxy enabled", sampleStatus, strings.Replace(sampleServe, `"TCPForward"`, `"ProxyProtocol":2,"TCPForward"`, 1), true},
		{"Funnel enabled", sampleStatus, `{"AllowFunnel":{"atlas.tail123.ts.net:8443":true},` + sampleServe[1:], true},
		{"public RustDesk on another port", sampleStatus, `{"AllowFunnel":{"atlas.tail123.ts.net:443":true},"TCP":{"443":{"TCPForward":"127.0.0.1:21118"},` + strings.TrimPrefix(sampleServe, `{"TCP":{`), true},
		{"temporary public rule", sampleStatus, `{"Foreground":{"ephemeral":{"AllowFunnel":{"atlas.tail123.ts.net:8443":true}}},` + sampleServe[1:], true},
		{"conflicting rule", sampleStatus, `{"Foreground":{"ephemeral":{"TCP":{"8443":{}}}},` + sampleServe[1:], true},
	} {
		t.Run(tc.title, func(t *testing.T) {
			s := inspect([]byte(tc.status), []byte(tc.serve), check{OK: tc.rust})
			if s.QR != nil || s.CanConfigure {
				t.Fatalf("unsafe setup allowed: %+v", s)
			}
		})
	}
}

func TestServeSetupAvailableOnlyWhenReady(t *testing.T) {
	for _, ready := range []bool{true, false} {
		s := inspect([]byte(sampleStatus), []byte("{}"), check{OK: ready})
		if s.CanConfigure != ready || s.QR != nil {
			t.Fatalf("unexpected setup: %+v", s)
		}
	}
	unrelated := `{"AllowFunnel":{"atlas.tail123.ts.net:443":true},"TCP":{"443":{"HTTPS":true}}}`
	if !inspect([]byte(sampleStatus), []byte(unrelated), check{OK: true}).CanConfigure {
		t.Fatal("unrelated HTTPS service blocked private setup")
	}
}
