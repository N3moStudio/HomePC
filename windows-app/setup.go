package main

import "strings"

// Installer links are opened in the user's browser. Nothing is auto-installed.
func installers(arch string) (string, string) {
	const tailscale = "https://pkgs.tailscale.com/stable/tailscale-setup-1.106.6-"
	const rustdesk = "https://github.com/rustdesk/rustdesk/releases/download/1.5.5/rustdesk-1.5.5-"
	switch arch {
	case "arm64":
		return tailscale + "arm64.msi", rustdesk + "aarch64.msi"
	case "amd64":
		return tailscale + "amd64.msi", rustdesk + "x86_64.msi"
	default:
		return "https://tailscale.com/download/windows", "https://rustdesk.com/download"
	}
}

// Copy only. This is optional and never runs in the pairing app.
const firewallRule = "New-NetFirewallRule -DisplayName 'Home PC block external RustDesk' -Direction Inbound -Protocol TCP -LocalPort 21118 -Action Block -Profile Any"

// Re-read local state after the confirmation. Only allow the fixed, private
// Serve rule on the original PC. Do not attempt to repair or remove other rules.
func configure(name string, read func() result, enable func() bool) result {
	state := read()
	if !state.CanConfigure || !state.Tailscale.OK || !state.RustDesk.OK || state.Name != name || !pcName.MatchString(name) {
		state.CanConfigure = false
		state.Notice = "The PC or its settings changed. No command was run. Check each step again."
		return state
	}
	ok := enable()
	state = read()
	if !ok || state.QR == nil || state.Name != name {
		state.Notice = "Could not confirm the private link. Check HTTPS and Serve permissions in Tailscale. Review the command below in PowerShell for any approval link. Check existing rules before retrying."
	}
	return state
}

func serveArgs() []string {
	return strings.Fields(strings.TrimPrefix(serveCommand, "tailscale "))
}
