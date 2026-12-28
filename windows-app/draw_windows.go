package main

import (
	"syscall"

	"github.com/lxn/win"
)

// COLORREF stores red in its low byte.
const (
	paper = 0xf4f7f5
	white = 0xffffff
	ink   = 0x39300b
	teal  = 0x5e6706
	muted = 0x646447
	mint  = 0xc3dd97
	pale  = 0xecf6e0
	amber = 0x174993
	sand  = 0xdff0ff
)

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
	left, top := 599-n*scale/2, 247-n*scale/2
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
	c.box(0, 0, clientW, clientH, 0, paper)
	c.box(0, 0, clientW, 72, 0, ink)
	c.box(26, 20, 42, 27, 6, mint)
	c.box(29, 23, 36, 21, 4, ink)
	c.box(43, 47, 8, 5, 0, mint)
	c.box(36, 52, 22, 2, 0, mint)
	c.label(83, 15, 175, 42, 30, 700, white, 0, "Home PC")
	c.label(231, 28, 235, 24, 13, 600, mint, 0, "WINDOWS   /   IPHONE PAIRING")
	for index, row := range []struct {
		title string
		check check
	}{
		{"Tailscale", w.state.Tailscale},
		{"Windows host", w.state.RustDesk},
		{"Private Serve", w.state.Serve},
	} {
		y := int32(94 + 120*index)
		status, text, fill, fg := "SET UP", row.check.Detail, win.COLORREF(sand), win.COLORREF(amber)
		if row.check.OK {
			status, fill, fg = "FOUND", pale, teal
		}
		if w.loading {
			status, text, fill, fg = "CHECK", "Reading this PC’s settings…", paper, muted
		}
		c.box(24, y, 364, 101, 24, white)
		c.label(43, y+12, 239, 29, 19, 650, ink, 0, row.title)
		c.box(292, y+14, 76, 23, 23, fill)
		c.label(292, y+17, 76, 20, 12, 700, fg, win.DT_CENTER, status)
		c.label(43, y+43, 326, 54, 14, 400, muted, 0, text)
	}
	c.box(410, 94, 378, 341, 24, white)
	if w.state.QR != nil {
		c.label(425, 108, 348, 32, 21, 650, ink, win.DT_CENTER, "Scan in the Home PC app")
		c.code(w.state.QR.Bitmap())
		c.label(424, 359, 350, 68, 14, 600, teal, win.DT_CENTER|win.DT_EDITCONTROL, w.state.Name)
	} else {
		title := "Prepare your PC"
		body := "Open the setup guide above. Install Tailscale and RustDesk, then secure the local listener and check access rules."
		if w.loading {
			title, body = "Checking your PC", "Looking for Tailscale, RustDesk and the private forwarding rule."
		} else if w.state.CanConfigure {
			title, body = "Start private Serve", "Check the setup guide, copy the command below and run it in PowerShell. Refresh when ready. A certificate publishes your PC name in public logs."
		} else if w.state.Tailscale.OK && w.state.RustDesk.OK {
			title, body = "Check port 8443", "Review the Serve status on the left. Protect any existing settings and check that public Funnel is off before pairing."
		}
		c.label(438, 121, 322, 23, 13, 650, teal, 0, "PAIR YOUR IPHONE")
		c.label(438, 151, 322, 40, 25, 700, ink, 0, title)
		c.label(438, 201, 322, 112, 16, 400, muted, 0, body)
		c.box(436, 322, 326, 89, 18, paper)
		c.label(452, 334, 295, 68, 15, 500, ink, 0, "The QR code appears after all three checks pass. It contains only the PC name. Enter your password on iPhone.")
	}
	win.BitBlt(dc, 0, 0, clientW, clientH, mem, 0, 0, win.SRCCOPY)
	win.SelectObject(mem, prev)
	win.DeleteObject(win.HGDIOBJ(bitmap))
	win.DeleteDC(mem)
}
