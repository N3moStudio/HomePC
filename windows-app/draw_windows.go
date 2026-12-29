package main

import (
	"golang.org/x/sys/windows/registry"
	"runtime"
	"strings"
	"syscall"
	"unsafe"

	"github.com/lxn/win"
)

type palette struct {
	page, panel, ink, muted, tint, onTint, wash, line win.COLORREF
}

func systemPalette() palette {
	k, err := registry.OpenKey(registry.CURRENT_USER, `Software\Microsoft\Windows\CurrentVersion\Themes\Personalize`, registry.QUERY_VALUE)
	if err == nil {
		defer k.Close()
		if light, _, err := k.GetIntegerValue("AppsUseLightTheme"); err == nil && light == 0 {
			return palette{0x1a180d, 0x282618, 0xf4f7ef, 0xbdc2ad, 0xbee485, 0x232b09, 0x333a1a, 0x424632}
		}
	}
	// Windows COLORREF stores red in the low byte.
	return palette{0xf7f8f6, 0xffffff, 0x252710, 0x646852, 0x536400, 0xffffff, 0xebf2e0, 0xe2e6dc}
}

func (w *window) button(h win.HWND, id int32) {
	if h == 0 {
		return
	}
	dc := win.GetDC(h)
	if dc == 0 {
		return
	}
	defer win.ReleaseDC(h, dc)
	var r win.RECT
	win.GetClientRect(h, &r)
	buf := make([]uint16, 100)
	win.SendMessage(h, win.WM_GETTEXT, uintptr(len(buf)), uintptr(unsafe.Pointer(&buf[0])))
	name := strings.ReplaceAll(syscall.UTF16ToString(buf), "&", "")
	s := w.colors
	paper, fill, fg := s.page, s.panel, s.ink
	if id == copyID || id == nextID {
		paper, fill, fg = s.panel, s.tint, s.onTint
	}
	if win.SendMessage(h, win.BM_GETSTATE, 0, 0)&win.BST_PUSHED != 0 {
		fill, fg = s.wash, s.tint
	}
	if !win.IsWindowEnabled(h) {
		fill, fg = s.line, s.muted
	}
	pen := win.SelectObject(dc, win.GetStockObject(win.NULL_PEN))
	defer win.SelectObject(dc, pen)
	win.SetBkMode(dc, win.TRANSPARENT)
	c := canvas{dc}
	c.box(0, 0, r.Right, r.Bottom, 0, paper)
	c.box(0, 0, r.Right-1, r.Bottom-1, 21, fill)
	c.label(2, 10, r.Right-4, 26, 16, 600, fg, win.DT_CENTER, name)
	if win.GetFocus() == h {
		focus := win.RECT{Left: 6, Top: 5, Right: r.Right - 6, Bottom: r.Bottom - 5}
		win.DrawFocusRect(dc, &focus)
	}
}

func font(size, weight int32) win.HFONT {
	f := win.LOGFONT{LfHeight: -size, LfWeight: weight, LfQuality: win.CLEARTYPE_QUALITY, LfCharSet: win.DEFAULT_CHARSET}
	copy(f.LfFaceName[:], syscall.StringToUTF16("Segoe UI"))
	return win.CreateFontIndirect(&f)
}

type canvas struct{ dc win.HDC }

func (c canvas) label(x, y, w, h, size, weight int32, color win.COLORREF, align uint32, text string) {
	f := font(size, weight)
	prev := win.SelectObject(c.dc, win.HGDIOBJ(f))
	win.SetTextColor(c.dc, color)
	r := win.RECT{Left: x, Top: y, Right: x + w, Bottom: y + h}
	win.DrawTextEx(c.dc, wide(text), -1, &r, align|win.DT_WORDBREAK|win.DT_NOPREFIX, nil)
	win.SelectObject(c.dc, prev)
	win.DeleteObject(win.HGDIOBJ(f))
}
func (c canvas) box(x, y, w, h, corner int32, color win.COLORREF) {
	brush := win.CreateBrushIndirect(&win.LOGBRUSH{LbColor: color})
	prev := win.SelectObject(c.dc, win.HGDIOBJ(brush))
	win.RoundRect(c.dc, x, y, x+w+1, y+h+1, corner, corner)
	win.SelectObject(c.dc, prev)
	win.DeleteObject(win.HGDIOBJ(brush))
}
func (c canvas) code(pixels [][]bool) {
	n := int32(len(pixels))
	scale := int32(220) / n
	left, top := 588-n*scale/2, 250-n*scale/2
	brush := win.SelectObject(c.dc, win.GetStockObject(win.BLACK_BRUSH))
	for i, row := range pixels {
		for j, dark := range row {
			if dark {
				x, y := left+int32(j)*scale, top+int32(i)*scale
				win.Rectangle_(c.dc, x, y, x+scale+1, y+scale+1)
			}
		}
	}
	win.SelectObject(c.dc, brush)
}
func (w *window) paint(dc win.HDC) {
	mem := win.CreateCompatibleDC(dc)
	bitmap := win.CreateCompatibleBitmap(dc, clientW, clientH)
	prev := win.SelectObject(mem, win.HGDIOBJ(bitmap))
	win.SetBkMode(mem, win.TRANSPARENT)
	win.SelectObject(mem, win.GetStockObject(win.NULL_PEN))
	c := canvas{mem}
	s := w.colors
	c.box(0, 0, clientW, clientH, 0, s.page)
	c.box(30, 29, 35, 23, 6, s.tint)
	c.box(33, 32, 29, 17, 3, s.page)
	c.box(45, 52, 5, 4, 0, s.tint)
	c.box(38, 56, 19, 2, 0, s.tint)
	c.label(78, 20, 147, 43, 29, 650, s.ink, 0, "Home PC")
	arch := "x64"
	if runtime.GOARCH == "arm64" {
		arch = "ARM64"
	}
	c.label(222, 32, 250, 23, 15, 450, s.muted, 0, "Windows "+arch)
	c.label(28, 98, 350, 38, 25, 650, s.ink, 0, "Pair your iPhone")
	for i, row := range []struct {
		title string
		item  check
	}{
		{"Tailscale", w.state.Tailscale},
		{"RustDesk", w.state.RustDesk},
		{"Private link", w.state.Serve},
	} {
		y := int32(154 + 101*i)
		number, fill, fg := []string{"1", "2", "3"}[i], s.line, s.muted
		if row.item.OK {
			fill, fg = s.wash, s.tint
		}
		if !row.item.OK && (i == 0 || (w.state.Tailscale.OK && (i == 1 || w.state.RustDesk.OK))) {
			fill, fg = s.tint, s.onTint
		}
		c.box(28, y, 33, 33, 33, fill)
		if row.item.OK {
			pen := win.ExtCreatePen(win.PS_GEOMETRIC|win.PS_SOLID, 3, &win.LOGBRUSH{LbColor: fg}, 0, nil)
			prev := win.SelectObject(mem, win.HGDIOBJ(pen))
			win.MoveToEx(mem, 37, int(y)+17, nil)
			win.LineTo(mem, 42, y+22)
			win.LineTo(mem, 52, y+11)
			win.SelectObject(mem, prev)
			win.DeleteObject(win.HGDIOBJ(pen))
		} else {
			c.label(28, y+5, 33, 25, 17, 600, fg, win.DT_CENTER, number)
		}
		c.label(76, y+1, 300, 28, 19, 600, s.ink, 0, row.title)
		detail := row.item.Detail
		if detail == "" {
			detail = "Checking this PC…"
		}
		c.label(76, y+30, 294, 64, 15, 400, s.muted, 0, detail)
	}
	c.box(392, 90, 392, 420, 30, s.panel)
	if w.state.QR != nil {
		c.label(402, 106, 372, 38, 23, 650, s.ink, win.DT_CENTER, "Scan in Home PC")
		c.box(477, 139, 222, 222, 20, 0xffffff)
		c.code(w.state.QR.Bitmap())
		c.label(406, 366, 364, 68, 15, 600, s.tint, win.DT_CENTER|win.DT_EDITCONTROL, w.state.Name)
	} else {
		title := "Connect Tailscale"
		body := "Get Tailscale below. Sign in on both devices. On iPhone, turn on VPN On Demand for Wi-Fi and cellular."
		note := "Use a neutral PC name. In Tailscale DNS settings, enable MagicDNS and HTTPS. Certificates make the device name public."
		switch {
		case w.configuring:
			title, body, note = "Checking your link", "Verifying the PC and the private Tailscale rule. Keep this window open.", "The QR code will contain only the PC name."
		case w.loading && w.state.Tailscale.Detail == "":
			title, body, note = "Checking your PC", "Looking for Tailscale, RustDesk and a private link.", "Keep this window open while you set up Windows."
		case !w.state.Tailscale.OK:
		case !w.state.RustDesk.OK:
			title = "Prepare RustDesk"
			body = "Install RustDesk as a service and set a unique password. Block inbound TCP 21118 using the firewall rule below."
			note = "In RustDesk Security, allow only 127.0.0.1 in the IP whitelist. Then turn on Direct IP access on port 21118."
		case w.state.CanConfigure:
			title = "Enable your link"
			body = "In Tailscale, limit access to TCP 8443 on this PC to your iPhone. Check your firewall, password and IP whitelist."
			note = "Review the private Serve command before enabling it. Your PC name will appear in public certificate logs."
		default:
			title = "Review your link"
			body = "Read the private link check on the left. Check who uses port 8443 before changing any existing rules."
			note = "Use private Tailscale Serve. Keep public Funnel off for this connection."
		}
		c.label(422, 122, 334, 30, 16, 600, s.tint, 0, "Windows setup")
		c.label(422, 158, 334, 52, 26, 650, s.ink, 0, title)
		c.label(422, 215, 332, 98, 17, 400, s.ink, 0, body)
		c.box(419, 318, 339, 103, 18, s.page)
		c.label(433, 330, 311, 84, 15, 400, s.muted, 0, note)
	}
	win.BitBlt(dc, 0, 0, clientW, clientH, mem, 0, 0, win.SRCCOPY)
	win.SelectObject(mem, prev)
	win.DeleteObject(win.HGDIOBJ(bitmap))
	win.DeleteDC(mem)
}
