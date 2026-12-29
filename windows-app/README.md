# Home PC for Windows

For Windows 11 on Arm, extract **HomePC-Windows-ARM64.zip** and run **HomePC-Windows.exe**. For 64-bit Intel or AMD systems running Windows 10 or 11, use **HomePC-Windows-x64.zip**. This is an unsigned development build. Check the package checksum and source before running it. Keep normal Windows protection enabled.

1. Open **Setup guide** in the app. The two download buttons open the official [Tailscale](https://tailscale.com/download/windows) and [RustDesk](https://rustdesk.com/download) MSI downloads for the app architecture when clicked. Review each publisher before installing. Install each and follow [the setup guide](../HOMEPC.md) at the PC.
2. Review security settings. Restrict TCP 8443 to the iPhone in Tailscale. Block external TCP 21118 in Windows Firewall and whitelist only 127.0.0.1 in RustDesk before enabling Direct IP. This can affect other RustDesk clients. Choose a neutral device name before [issuing a certificate](https://tailscale.com/docs/how-to/set-up-https-certificates), which publishes that name in certificate logs.
3. The window refreshes when you return. **Copy firewall rule** offers an optional inbound block command for administrator PowerShell before Direct IP is enabled. **Enable private link** can apply a missing [Serve rule](https://tailscale.com/docs/reference/tailscale-cli/serve) after confirmation. Home PC rechecks the PC name, listener and port before asking Tailscale to apply that one rule. Leave conflicting services alone. If Tailscale needs a browser approval, follow the manual steps in the guide.
4. Wait for the code or select **Refresh**. Tap **Scan pairing code** in Home PC on iPhone, scan the code and compare the displayed PC name with the name on this computer. Enter the RustDesk password on your phone. Close the pairing window whenever you like. Tailscale and the official RustDesk service handle remote sessions.

The companion reads Tailscale's standard Windows installation under Program Files and the local Windows listener table. It checks for the process name rustdesk.exe on 21118, a compatible private Serve rule and an online PC with a valid Tailscale name. It refuses public Funnel on 8443 and checks for other Funnel ports directly forwarding to the same local RustDesk listener. Review all routes yourself, including indirect proxies. It cannot confirm the identity of the executable, the firewall, the whitelist, the password, the certificate or network grants. Verify those before pairing. It stores no login. It can request the persistent private forwarding rule only after local approval. Firewall and password changes stay under your control. The QR code contains only a version marker and the DNS name.

## Build and test

Use the Go toolchain version specified in go.mod. In this directory on Windows run

```powershell
go mod verify
go vet ./...
go test -v ./...
go build -trimpath -buildvcs=false -ldflags "-s -w -H=windowsgui" -o HomePC-Windows.exe .
```

On Linux and macOS, `go test ./...` runs the portable configuration and QR tests. Set `HOMEPC_QR_OUT` to an absolute filename to export the simulated Windows pairing code for the Flutter interoperability check. Cross-compile with `CGO_ENABLED=0 GOOS=windows GOARCH=arm64` before the build command for Arm. Use `GOARCH=amd64` for x64. The Windows tests also exercise the native GUI and TCP listener metadata, with sample pairing credentials omitted entirely. Live phone connectivity is a separate device test.

Include THIRD-PARTY.txt with distributions. No RustDesk desktop source code is modified by this companion.
