# Home PC for Windows and iPhone

**[Windows ARM64](https://github.com/N3moStudio/HomePC/releases/download/homepc-1.5.5-test.1/HomePC-Windows-ARM64.zip) · [iPhone IPA](https://github.com/N3moStudio/HomePC/releases/download/homepc-1.5.5-test.1/HomePC-unsigned.ipa) · [Windows x64](https://github.com/N3moStudio/HomePC/releases/download/homepc-1.5.5-test.1/HomePC-Windows-x64.zip)** · [Checksums](https://github.com/N3moStudio/HomePC/releases/download/homepc-1.5.5-test.1/SHA256SUMS.txt)

**Windows is ready for a local setup check.** On Windows 11 on Arm, extract **HomePC-Windows-ARM64.zip** and open **HomePC-Windows.exe**. Use **HomePC-Windows-x64.zip** for Intel or AMD 64-bit PCs on Windows 10 or 11. The development executable is unsigned. Check its SHA-256 against the included checksum and keep Windows security protections on. Select **Setup guide** for instructions or **Refresh** after each change. The companion checks local settings, displays a code and can be closed after pairing. The official RustDesk service handles all remote input and screen sharing.

**The [iPhone IPA](https://github.com/N3moStudio/HomePC/releases/download/homepc-1.5.5-test.1/HomePC-unsigned.ipa) is ready to sign.** The notes inside the original Windows ZIPs predate the iPhone build. Use this guide for the current steps. Home PC is based on [RustDesk 1.5.5](https://github.com/rustdesk/rustdesk/releases/tag/1.5.5). Use Home PC on the phone because the official RustDesk mobile app cannot read this pairing code.

The intended daily flow is **open Home PC → tap Connect → approve Face ID or Touch ID**. If you prefer, leave password saving off and enter the RustDesk password each time. A locked Windows session can still ask you to sign in. The PC must be powered on, awake and online. No browser has to stay open on the PC.

## Pick the right downloads

| Windows PC | Home PC companion | Tailscale installer | RustDesk Windows installer |
| --- | --- | --- | --- |
| **Windows 11 on Arm** | **ARM64** | [ARM64 MSI](https://pkgs.tailscale.com/stable/#windows) | [AArch64 (ARM64)](https://github.com/rustdesk/rustdesk/releases/tag/1.5.5) |
| Intel or AMD, 64-bit | x64 | [AMD64 MSI](https://pkgs.tailscale.com/stable/#windows) | [x86_64](https://github.com/rustdesk/rustdesk/releases/tag/1.5.5) |

The same iPhone build works with both. You can check the PC under **Settings → System → About → System type**.

## Install the iPhone app first

1. On iOS 15 or later, save **HomePC-unsigned.ipa** to Files. Keep it intact. Check the [build record](BUILD-HOMEPC.md) and the download checksum before signing.
2. If you use [FlareStore](https://flarestore.app/guide/ios/), check **Settings → Certificates** for a trusted signing identity. Its provisioning profile must cover your phone and the app ID. The original bundle ID is `app.homepc.personalclient`. Keep your certificate, profile and password on your device.
3. In FlareStore tap **+ Import**, select the IPA and open **Library → Home PC → Sign**. After signing, tap **Install**. Open Home PC and confirm the pairing screen appears before you enable remote access on the PC.

## Set up the two devices once

1. Install [Tailscale](https://tailscale.com/download) on Windows and iPhone. Sign in to the same private network and protect the account with MFA. For eligible personal use the [Personal plan](https://tailscale.com/pricing) is free. You do not need a rented server, domain or router port forwarding.
2. On iPhone, allow the VPN configuration. In Tailscale settings open [VPN On Demand](https://tailscale.com/docs/features/client/ios-vpn-on-demand). Choose **Always** for Wi-Fi and cellular. Check for conflicts if you use another VPN. On Windows, select the Tailscale tray icon, then **Preferences → [Run unattended](https://tailscale.com/docs/how-to/run-unattended)**. Set Windows to stay awake while plugged in. You can still turn the display off.
3. In Tailscale, give the PC a neutral name such as **atlas**. Enable MagicDNS and [HTTPS certificates](https://tailscale.com/docs/how-to/set-up-https-certificates) in the DNS settings. **Issuing the certificate publishes the full PC DNS name in public certificate logs.** Access remains private. Stop before issuing a certificate if that disclosure is unacceptable.
4. In Tailscale’s **Machines** list, find the [Tailscale addresses](https://tailscale.com/docs/concepts/ip-and-dns-addresses) for the iPhone and PC. Under **Access controls**, set the [grant](https://tailscale.com/docs/reference/syntax/grants) source to the iPhone’s own addresses, the destination to the PC’s addresses and the network permission to `tcp:8443`. Include both IPv4 and IPv6 for each device when available.
   - Check existing grants and ACLs for broader access to this port. Adding a narrow grant leaves those permissions in place. Preserve other services when narrowing the rules.
   - Never enable Funnel for this connection. Check for public forwarding from other ports to the same RustDesk listener too.
5. At the PC, install the [official RustDesk Windows host](https://rustdesk.com/download) as a service. In Security, set a unique permanent RustDesk password and allow password authentication for unattended access. Keep the session indicator visible. Disable any unused file transfer, clipboard, tunneling and remote settings permissions. Use a disposable test password initially.
6. Before enabling Direct IP, open **Windows Defender Firewall with Advanced Security**. Choose **Inbound Rules → New Rule → Port → TCP**. Set **Specific local ports** to `21118`, select **Block the connection**, check all three profiles and name the rule **Home PC block external RustDesk**. See [Microsoft’s firewall instructions](https://learn.microsoft.com/en-us/windows/security/operating-system-security/network-security/windows-firewall/configure).
7. In RustDesk Security, set IP whitelisting to **127.0.0.1** only. This can prevent your other RustDesk clients from connecting. Make the change while physically at the PC. After verifying the firewall and access controls, enable Direct IP access on **21118**. Tailscale Serve makes the final connection locally, so the host sees the loopback address. The phone connects to **8443**.
8. Open PowerShell on Windows and run `tailscale serve status`. If port 8443 already belongs to another service, leave it alone. Otherwise run the following [private Serve](https://tailscale.com/docs/reference/tailscale-cli/serve) commands. Follow Tailscale's approval link if prompted.

```powershell
tailscale serve --bg --tls-terminated-tcp=8443 tcp://127.0.0.1:21118
tailscale serve status
```

## Pair once

- **On Windows, click Refresh** in Home PC. When all three checks pass, tap **Scan pairing code** on the iPhone. The code includes a version marker and this PC’s name. It never includes a password. Only scan your own computer’s code.
- **Or type the name** shown by Serve, such as `atlas.tail123.ts.net`. Omit prefixes, trailing dots and port numbers. As you type, **Scan pairing code** becomes **Connect**.
- **PowerShell fallback** for PCs without the companion app. Extract the Windows setup folder, open PowerShell there and run `.\Pair-HomePC.ps1`. If scripts are restricted, use the name above. No policy change is needed. The script reads Tailscale status and the listener's process name, then writes a temporary HTML file and opens it locally. It changes no settings. Its offline QR code contains only a version marker and the full DNS name. The local file can be deleted after pairing. It cannot verify the firewall, password, whitelist or grants.
- On iPhone, compare the name with the PC, then tap **Connect**. Use only your own trusted PC. QR scanning never starts a session automatically.
- Enter the RustDesk password on the phone. Initially leave **Save on this iPhone with biometrics** off. Verify a manual connection using a blank document. Once you trust the signing identity and have tested with dummy data, you can opt in on a subsequent login. Home PC requests a device-only Keychain save after receiving the first desktop image. Windows account credentials are separate. Do not enter them in the RustDesk password field.

## Use and test

| On the iPhone | Intended result |
| --- | --- |
| Slide one finger in trackpad mode, then tap | Move the pointer, then left-click |
| Tap with two fingers | Right-click |
| Swipe up or down with two fingers | Scroll Windows |
| Pinch or spread | Zoom the desktop locally |
| Start a two-finger swipe sideways | Pan the zoomed view |
| Use the remote toolbar | Show the keyboard or change input mode |
| Switch apps | Cover the desktop and end the session |
| Forget this PC | Delete the saved login and remove the app's saved peer |

Test from home before travelling. Cancel a biometric prompt, try a wrong password, disconnect the VPN, lock Windows, restart the PC and reconnect on cellular with Wi-Fi off. Check typing, drag, zoom, rotation and the app switcher on your phone. Check that unapproved devices cannot connect and external access to 21118 is blocked. The physical monitor may show your actions. A sleeping PC or a pre-boot prompt can require local help.

## If it fails

- If the app cannot read the saved PC, unlock the iPhone and tap **Retry**. The app pauses pairing while it cannot verify the saved login.
- Check Tailscale on both devices, VPN On Demand, device authorization, DNS and the exact PC name. Try again once the VPN has reconnected. If the computer was renamed, forget the old entry.
- Check `tailscale serve status`, the 8443 rule, the local RustDesk service and 21118 listener. Certificate issuance may take time. Stop on a certificate error. Do not open a public port or disable certificate checks.
- RustDesk's [Direct IP mode](https://rustdesk.com/blog/rustdesk-vs-vnc/) may report that its own protocol has no encryption. Home PC adds a certificate-verified TLS stream through Tailscale to the Windows PC. The final hop stays on that PC. The app rejects ordinary public and LAN addresses. It authenticates the DNS name, without pinning the physical machine or independently identifying the VPN provider.
- If biometric enrollment, passcode or signing identity changes, use **Forget this PC** and pair again. On phone loss, revoke the phone in Tailscale, close active sessions and change the RustDesk password.
- To undo the setup, forget the PC, turn off the specific Serve rule with `tailscale serve --tls-terminated-tcp=8443 off`, verify with `tailscale serve status`, then disable RustDesk Direct IP. Review the other changes you made locally. Leave unrelated services in place.
