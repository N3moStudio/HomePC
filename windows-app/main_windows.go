package main

import (
	"runtime"
	"syscall"
	"unsafe"

	"github.com/lxn/win"
	"golang.org/x/sys/windows"
)

const (
	clientW     = 812
	clientH     = 536
	done        = win.WM_APP + 1
	refreshID   = 10
	guideID     = 11
	tailscaleID = 12
	rustDeskID  = 13
	copyID      = 14
	nextID      = 15
)

const guide = `1. Install Tailscale on both devices. Sign in to the same network. Enable Run unattended on Windows and VPN On Demand on iPhone.

2. Choose a neutral PC name. Enable MagicDNS and HTTPS certificates. Issuing a certificate publishes your full PC name in public logs. Restrict TCP 8443 to your iPhone in Tailscale. Remove broader grants covering this port.

3. At this PC, install RustDesk as a service and set a unique permanent RustDesk password. Set its IP whitelist to 127.0.0.1 only. This may prevent other RustDesk clients from connecting. Block external TCP 21118 in Windows Firewall, then turn on Direct IP access at 21118.

4. Choose Enable private link and review the command. Never use public Funnel. Scan the code in Home PC on iPhone, check the name and tap Connect.

This app checks local settings only. Verify the firewall, Tailscale access policy and RustDesk password yourself. Keep Windows awake. Close this app after pairing.`

type window struct {
	hwnd                          win.HWND
	font                          win.HFONT
	colors                        palette
	watch, prompting, configuring bool
	loading                       bool
	state                         result
	updates                       chan result
}

func wide(s string) *uint16 { return syscall.StringToUTF16Ptr(s) }

func (w *window) create() bool {
	instance := win.GetModuleHandle(nil)
	name := wide("HomePCPairingWindow")
	class := win.WNDCLASSEX{
		LpfnWndProc:   syscall.NewCallback(w.event),
		HInstance:     instance,
		HCursor:       win.LoadCursor(0, win.MAKEINTRESOURCE(win.IDC_ARROW)),
		HIcon:         win.LoadIcon(0, win.MAKEINTRESOURCE(win.IDI_APPLICATION)),
		LpszClassName: name,
	}
	class.CbSize = uint32(unsafe.Sizeof(class))
	if win.RegisterClassEx(&class) == 0 {
		return false
	}
	const style = win.WS_CAPTION | win.WS_SYSMENU | win.WS_MINIMIZEBOX | win.WS_CLIPCHILDREN
	rect := win.RECT{Right: clientW, Bottom: clientH}
	if !win.AdjustWindowRect(&rect, style, false) {
		return false
	}
	width, height := rect.Right-rect.Left, rect.Bottom-rect.Top
	x := max(0, (win.GetSystemMetrics(win.SM_CXSCREEN)-width)/2)
	y := max(0, (win.GetSystemMetrics(win.SM_CYSCREEN)-height)/2-16)
	w.hwnd = win.CreateWindowEx(0, name, wide("Home PC  •  Pair your iPhone"), style, x, y, width, height, 0, 0, instance, nil)
	if w.hwnd == 0 {
		return false
	}
	w.font = font(16, 500)
	w.colors = systemPalette()
	w.updates = make(chan result, 1)
	for _, b := range []struct {
		id          win.HMENU
		text        string
		x, y, width int32
	}{
		{refreshID, "&Refresh", 676, 20, 108},
		{guideID, "Setup &guide", 540, 20, 124},
		{tailscaleID, "Get &Tailscale", 28, 464, 164},
		{rustDeskID, "Get Rust&Desk", 204, 464, 172},
		{copyID, "Enable private &link", 419, 442, 339},
		{nextID, "Open Tailscale", 419, 442, 339},
	} {
		h := win.CreateWindowEx(0, wide("BUTTON"), wide(b.text), win.WS_CHILD|win.WS_TABSTOP|win.WS_VISIBLE|win.BS_OWNERDRAW, b.x, b.y, b.width, 42, w.hwnd, b.id, instance, nil)
		if h == 0 {
			return false
		}
		win.SendMessage(h, win.WM_SETFONT, uintptr(w.font), 1)
	}
	return true
}

func (w *window) refresh() {
	if w.loading {
		return
	}
	w.loading = true
	w.update()
	go func() {
		w.updates <- diagnose()
		win.PostMessage(w.hwnd, done, 0, 0)
	}()
}

func (w *window) update() {
	win.EnableWindow(win.GetDlgItem(w.hwnd, refreshID), !w.loading)
	ready := w.state.CanConfigure || w.state.QR != nil
	action := "&Enable private link"
	if w.state.QR != nil {
		action = "&Copy PC name"
	}
	if w.configuring {
		action = "Checking private link..."
	}
	next := "Review &setup"
	switch {
	case !w.state.Tailscale.OK:
		next = "Open Tailscale &settings"
	case !w.state.RustDesk.OK:
		next = "Copy &firewall rule"
	}
	for id, label := range map[int]string{copyID: action, nextID: next} {
		h := win.GetDlgItem(w.hwnd, int32(id))
		visible := (id == copyID) == ready
		win.SendMessage(h, win.WM_SETTEXT, 0, uintptr(unsafe.Pointer(wide(label))))
		win.EnableWindow(h, visible && !w.loading)
		if visible {
			win.ShowWindow(h, win.SW_SHOWNA)
		} else {
			win.ShowWindow(h, win.SW_HIDE)
		}
	}
	win.InvalidateRect(w.hwnd, nil, false)
}

func (w *window) next() {
	if w.loading {
		return
	}
	switch {
	case !w.state.Tailscale.OK:
		w.open("https://login.tailscale.com/admin/dns")
	case !w.state.RustDesk.OK:
		message := "Block inbound TCP 21118 on all firewall profiles before turning on Direct IP. This affects any service on that port. Skip this step if you already have a block rule.\n\n" + firewallRule + "\n\nCopy the rule for you to review and run in an administrator PowerShell window?"
		if win.MessageBox(w.hwnd, wide(message), wide("Protect the RustDesk port"), win.MB_YESNO|win.MB_DEFBUTTON2) == win.IDYES {
			w.copy(firewallRule, nextID)
		}
	default:
		w.open("https://github.com/N3moStudio/HomePC/blob/main/HOMEPC.md")
	}
}

func (w *window) open(url string) {
	if err := windows.ShellExecute(windows.Handle(w.hwnd), wide("open"), wide(url), nil, nil, win.SW_SHOWNORMAL); err != nil {
		win.MessageBox(w.hwnd, wide("Open this address in your browser.\n\n"+url), wide("Home PC"), win.MB_OK)
	}
}

func (w *window) pair() {
	if w.loading {
		return
	}
	if w.state.QR != nil {
		w.copy(w.state.Name, copyID)
		return
	}
	if !w.state.CanConfigure {
		return
	}
	name := w.state.Name
	message := "Allow Tailscale Serve to forward private connections to RustDesk on this PC, including after restart? Your PC name will appear in public certificate logs.\n\n" + name + "\n\nConfirm that only your iPhone can reach TCP 8443 in Tailscale, external TCP 21118 is blocked and RustDesk allows only 127.0.0.1.\n\n" + serveCommand
	if win.MessageBox(w.hwnd, wide(message), wide("Enable private link"), win.MB_YESNO|win.MB_DEFBUTTON2) != win.IDYES {
		return
	}
	w.loading = true
	w.configuring = true
	w.update()
	go func() {
		w.updates <- configure(name, diagnose, enableServe)
		win.PostMessage(w.hwnd, done, 0, 0)
	}()
}

func (w *window) copy(content string, id int32) {
	if !clipboard(w.hwnd, content) {
		win.MessageBox(w.hwnd, wide("Clipboard unavailable. Try again."), wide("Home PC"), win.MB_OK|win.MB_ICONWARNING)
		return
	}
	button := win.GetDlgItem(w.hwnd, id)
	win.SendMessage(button, win.WM_SETTEXT, 0, uintptr(unsafe.Pointer(wide("Copied"))))
}

func clipboard(hwnd win.HWND, text string) bool {
	if !win.OpenClipboard(hwnd) {
		return false
	}
	defer win.CloseClipboard()
	u := syscall.StringToUTF16(text)
	mem := win.GlobalAlloc(win.GMEM_MOVEABLE, uintptr(len(u)*2))
	if mem == 0 {
		return false
	}
	dst := win.GlobalLock(mem)
	if dst == nil {
		win.GlobalFree(mem)
		return false
	}
	copy(unsafe.Slice((*uint16)(dst), len(u)), u)
	win.GlobalUnlock(mem)
	if !win.EmptyClipboard() || win.SetClipboardData(win.CF_UNICODETEXT, win.HANDLE(mem)) == 0 {
		win.GlobalFree(mem)
		return false
	}
	return true
}

func (w *window) event(hwnd win.HWND, msg uint32, wp, lp uintptr) uintptr {
	switch msg {
	case done:
		select {
		case w.state = <-w.updates:
			w.loading = false
			w.configuring = false
			w.update()
			if w.state.Notice != "" {
				w.prompting = true
				if w.state.CanConfigure && w.state.Name != "" {
					message := w.state.Notice + "\n\n" + serveCommand + "\n\nCopy this command for manual review?"
					if win.MessageBox(hwnd, wide(message), wide("Check private link"), win.MB_YESNO|win.MB_DEFBUTTON2) == win.IDYES {
						w.copy(serveCommand, copyID)
					}
				} else {
					win.MessageBox(hwnd, wide(w.state.Notice), wide("Check private link"), win.MB_OK)
				}
				w.prompting = false
			}
		default:
		}
	case win.WM_TIMER, win.WM_ACTIVATEAPP:
		if w.watch && !w.prompting && wp != 0 && !win.IsIconic(hwnd) &&
			(msg == win.WM_ACTIVATEAPP || (win.GetForegroundWindow() == hwnd && w.state.QR == nil)) {
			w.refresh()
		}
		return win.DefWindowProc(hwnd, msg, wp, lp)
	case win.WM_SETTINGCHANGE, win.WM_SYSCOLORCHANGE:
		w.colors = systemPalette()
		win.InvalidateRect(hwnd, nil, true)
		if w.hwnd != 0 {
			for id := int32(refreshID); id <= nextID; id++ {
				if h := win.GetDlgItem(hwnd, id); h != 0 {
					win.InvalidateRect(h, nil, true)
				}
			}
		}
	case win.WM_DRAWITEM:
		if wp >= refreshID && wp <= nextID {
			w.button(win.GetDlgItem(hwnd, int32(wp)), int32(wp))
			return 1
		}
	case win.WM_COMMAND:
		if w.prompting {
			return 0
		}
		w.prompting = true
		defer func() { w.prompting = false }()
		ts, rd := installers(runtime.GOARCH)
		switch uint16(wp) {
		case refreshID:
			w.refresh()
		case guideID:
			instructions := guide
			if runtime.GOARCH == "arm64" {
				instructions = "On this Windows ARM64 PC, choose Tailscale ARM64 and RustDesk AArch64 (ARM64).\n\n" + guide
			}
			win.MessageBox(hwnd, wide(instructions), wide("Home PC  •  Setup guide"), win.MB_OK)
		case tailscaleID:
			w.open(ts)
		case rustDeskID:
			w.open(rd)
		case copyID:
			w.pair()
		case nextID:
			w.next()
		case win.IDCANCEL:
			win.DestroyWindow(hwnd)
		}
	case win.WM_ERASEBKGND:
		return 1
	case win.WM_PAINT:
		var ps win.PAINTSTRUCT
		dc := win.BeginPaint(hwnd, &ps)
		w.paint(dc)
		win.EndPaint(hwnd, &ps)
	case win.WM_DESTROY:
		win.KillTimer(hwnd, 1)
		win.DeleteObject(win.HGDIOBJ(w.font))
		win.PostQuitMessage(0)
	default:
		return win.DefWindowProc(hwnd, msg, wp, lp)
	}
	return 0
}

func main() {
	runtime.LockOSThread()
	w := new(window)
	if !w.create() {
		win.MessageBox(0, wide("Windows could not open the pairing window. Use the full Tailscale name in the iPhone app."), wide("Home PC"), win.MB_ICONERROR)
		return
	}
	w.watch = true
	win.SetTimer(w.hwnd, 1, 12000, 0)
	w.refresh()
	win.ShowWindow(w.hwnd, win.SW_SHOWNORMAL)
	win.UpdateWindow(w.hwnd)
	win.SetFocus(win.GetDlgItem(w.hwnd, guideID))
	var msg win.MSG
	for win.GetMessage(&msg, 0, 0, 0) > 0 {
		if !win.IsDialogMessage(w.hwnd, &msg) {
			win.TranslateMessage(&msg)
			win.DispatchMessage(&msg)
		}
	}
}
