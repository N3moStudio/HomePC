package main

import (
	"encoding/json"
	"net"
	"regexp"
	"strings"

	"github.com/skip2/go-qrcode"
)

const serveCommand = "tailscale serve --bg --tls-terminated-tcp=8443 tcp://127.0.0.1:21118"

var pcName = regexp.MustCompile(`^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.){2}ts\.net$`)

type tsStatus struct {
	BackendState string
	Self         struct {
		DNSName string
		Online  bool
	}
}

type serveRule struct {
	TCPForward, TerminateTLS string
	ProxyProtocol            int
	HTTPS, HTTP              bool
}

type serveConfig struct {
	TCP         map[string]serveRule
	AllowFunnel map[string]bool
	Foreground  map[string]serveConfig
}

func (s serveConfig) public() bool {
	for endpoint, enabled := range s.AllowFunnel {
		if !enabled {
			continue
		}
		_, port, err := net.SplitHostPort(endpoint)
		if err != nil || port == "8443" {
			return true
		}
		// A private rule on 8443 can coexist with a public route to the
		// same local desktop. Ignore unrelated websites on the machine.
		switch strings.ToLower(s.TCP[port].TCPForward) {
		case "127.0.0.1:21118", "localhost:21118", "[::1]:21118":
			return true
		}
	}
	for _, child := range s.Foreground {
		if child.public() {
			return true
		}
	}
	return false
}

func (s serveConfig) inForeground() bool {
	for _, child := range s.Foreground {
		if _, ok := child.TCP["8443"]; ok || child.inForeground() {
			return true
		}
	}
	return false
}

type check struct {
	OK     bool
	Detail string
}

type result struct {
	Tailscale, RustDesk, Serve check
	Name, Notice               string
	CanConfigure               bool
	QR                         *qrcode.QRCode
}

func normalize(s string) string {
	return strings.TrimSuffix(strings.ToLower(s), ".")
}

// The code carries a name only. Windows never receives a secret from this app.
func inspect(statusJSON, serveJSON []byte, rust check) result {
	state := result{RustDesk: rust}
	var status tsStatus
	switch {
	case json.Unmarshal(statusJSON, &status) != nil:
		state.Tailscale.Detail = "Sign in on Windows and iPhone using the same Tailscale network."
	case status.BackendState != "Running" || !status.Self.Online:
		state.Tailscale.Detail = "Connect this PC and iPhone to the same Tailscale network."
	case !pcName.MatchString(normalize(status.Self.DNSName)):
		state.Tailscale.Detail = "Check MagicDNS and the PC name. It should end in .ts.net."
	default:
		state.Name = normalize(status.Self.DNSName)
		state.Tailscale = check{true, "Connected. Enable Run unattended to keep access after a restart."}
	}

	var cfg serveConfig
	err := json.Unmarshal(serveJSON, &cfg)
	rule, present := cfg.TCP["8443"]
	switch {
	case !state.Tailscale.OK && err != nil:
		state.Serve.Detail = "Sign in to Tailscale to check the private link."
	case err != nil || strings.TrimSpace(string(serveJSON)) == "null":
		state.Serve.Detail = "Check Tailscale is connected and run tailscale serve status in PowerShell."
	case cfg.public():
		state.Serve.Detail = "Check public Funnel routes to 8443 or RustDesk. Use private Serve only."
	case cfg.inForeground():
		state.Serve.Detail = "A temporary service uses port 8443. Check its owner before changing it."
	case !state.Tailscale.OK:
		state.Serve.Detail = "Finish connecting Tailscale first."
	case !present:
		state.CanConfigure = rust.OK
		state.Serve.Detail = "Complete the first two steps, then enable the private link here."
	case rule.TCPForward != "127.0.0.1:21118" || normalize(rule.TerminateTLS) != state.Name || rule.ProxyProtocol != 0 || rule.HTTPS || rule.HTTP:
		state.Serve.Detail = "Port 8443 has a different rule. Check the destination before changing it."
	default:
		state.Serve = check{true, "Tailscale Serve forwards port 8443 to RustDesk on this PC."}
		if rust.OK {
			state.QR, err = qrcode.New("homepc-v1:"+state.Name, qrcode.Medium)
			if err != nil {
				state.Serve = check{false, "Could not create a code. Check your PC name."}
			}
		}
	}
	return state
}
