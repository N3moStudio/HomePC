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

func TestEnablePrivateLink(t *testing.T) {
	start := inspect([]byte(sampleStatus), []byte("{}"), check{OK: true})
	if got := strings.Join(serveArgs(), " "); got != "serve --bg --tls-terminated-tcp=8443 tcp://127.0.0.1:21118" {
		t.Fatal("unexpected Serve arguments", got)
	}
	for _, changed := range []result{
		fixture(),
		inspect([]byte(sampleStatus), []byte("null"), check{OK: true}),
		inspect([]byte(sampleStatus), []byte("{}"), check{}),
		inspect([]byte(sampleStatus), []byte(`{"TCP":{"8443":{"HTTPS":true}}}`), check{OK: true}),
		inspect([]byte(strings.Replace(sampleStatus, "ATLAS", "OTHER", 1)), []byte("{}"), check{OK: true}),
	} {
		s := configure(start.Name, func() result { return changed }, func() bool { t.Fatal("changed settings used"); return false })
		if s.Notice == "" {
			t.Fatal("missing notice")
		}
	}
	calls := 0
	got := configure(start.Name, func() result {
		if calls == 0 {
			return start
		}
		return fixture()
	}, func() bool { calls++; return true })
	if calls != 1 || got.Notice != "" || got.QR == nil {
		t.Fatal("failed to verify the new rule")
	}
	failed := configure(start.Name, func() result { return start }, func() bool { return false })
	if failed.Notice == "" || failed.QR != nil {
		t.Fatal("failed rule reported as ready")
	}
}

func TestInstallerArchitecture(t *testing.T) {
	for _, arch := range []struct{ goarch, ts, rust string }{{"arm64", "arm64", "aarch64"}, {"amd64", "amd64", "x86_64"}} {
		ts, rd := installers(arch.goarch)
		if !strings.HasPrefix(ts, "https://pkgs.tailscale.com/stable/") || !strings.HasSuffix(ts, "-"+arch.ts+".msi") ||
			!strings.HasPrefix(rd, "https://github.com/rustdesk/rustdesk/releases/") || !strings.HasSuffix(rd, "-"+arch.rust+".msi") {
			t.Fatal(ts, rd)
		}
	}
}
