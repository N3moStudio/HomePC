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
	clientH     = 516
	done        = win.WM_APP + 1
	refreshID   = 10
	guideID     = 11
	tailscaleID = 12
	rustDeskID  = 13
	copyID      = 14
)

const guide = `1. Install Tailscale on both devices. Sign in to the same network. Enable Run unattended on Windows and VPN On Demand on iPhone.

2. Choose a neutral PC name. Enable MagicDNS and HTTPS certificates. Issuing a certificate publishes your full PC name in public logs. Restrict TCP 8443 to your iPhone in Tailscale. Remove broader grants covering this port.

3. At this PC, install RustDesk as a service and set a unique permanent RustDesk password. Set its IP whitelist to 127.0.0.1 only. This may prevent other RustDesk clients from connecting. Block external TCP 21118 in Windows Firewall, then turn on Direct IP access at 21118.

4. Refresh. If the Serve command is available, copy it, review it and run it in PowerShell. Never use public Funnel. Refresh again, scan and verify the PC name on your iPhone.

This app checks local settings only. Verify the firewall, Tailscale access policy and RustDesk password yourself. Keep Windows awake. Close this app after pairing.`

type window struct {
	hwnd    win.HWND
	font    win.HFONT
	loading bool
	state   result
	updates chan result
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
	w.font = font(15, 500)
	w.updates = make(chan result, 1)
	for _, b := range []struct {
		id          win.HMENU
		text        string
		x, y, width int32
	}{
		{refreshID, "&Refresh", 672, 18, 116},
		{guideID, "Setup &guide", 540, 18, 120},
		{tailscaleID, "Get &Tailscale", 24, 456, 175},
		{rustDeskID, "Get Rust&Desk", 211, 456, 177},
		{copyID, "&Copy Serve command", 410, 456, 378},
	} {
		h := win.CreateWindowEx(0, wide("BUTTON"), wide(b.text), win.WS_CHILD|win.WS_TABSTOP|win.WS_VISIBLE|win.BS_PUSHBUTTON, b.x, b.y, b.width, 36, w.hwnd, b.id, instance, nil)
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
	w.state = result{}
	w.update()
	go func() {
		w.updates <- diagnose()
		win.PostMessage(w.hwnd, done, 0, 0)
	}()
}

func (w *window) update() {
	win.EnableWindow(win.GetDlgItem(w.hwnd, refreshID), !w.loading)
	button := win.GetDlgItem(w.hwnd, copyID)
	label := "&Copy Serve command"
	if w.state.QR != nil {
		label = "&Copy PC name"
	}
	win.SendMessage(button, win.WM_SETTEXT, 0, uintptr(unsafe.Pointer(wide(label))))
	win.EnableWindow(button, !w.loading && (w.state.CanConfigure || w.state.QR != nil))
	win.InvalidateRect(w.hwnd, nil, false)
}

func (w *window) open(url string) {
	if err := windows.ShellExecute(windows.Handle(w.hwnd), wide("open"), wide(url), nil, nil, win.SW_SHOWNORMAL); err != nil {
		win.MessageBox(w.hwnd, wide("Open this address in your browser.\n\n"+url), wide("Home PC"), win.MB_OK)
	}
}

func (w *window) copy() {
	var content string
	if w.state.QR != nil {
		content = w.state.Name
	} else if w.state.CanConfigure {
		message := "Before you continue, confirm that TCP 8443 is limited to your iPhone, external TCP 21118 is blocked and RustDesk allows only 127.0.0.1. Your PC name appears in public certificate logs.\n\n" + serveCommand + "\n\nCopy this command for you to run in PowerShell?"
		if win.MessageBox(w.hwnd, wide(message), wide("Copy private Serve command"), win.MB_YESNO|win.MB_DEFBUTTON2) != win.IDYES {
			return
		}
		content = serveCommand
	} else {
		return
	}
	if !clipboard(w.hwnd, content) {
		win.MessageBox(w.hwnd, wide("Clipboard unavailable. Try again."), wide("Home PC"), win.MB_OK|win.MB_ICONWARNING)
		return
	}
	button := win.GetDlgItem(w.hwnd, copyID)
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
			w.update()
		default:
		}
	case win.WM_COMMAND:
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
			w.open("https://tailscale.com/download/windows")
		case rustDeskID:
			w.open("https://rustdesk.com/download")
		case copyID:
			w.copy()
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
