package main

import (
	"encoding/binary"
	"runtime"
	"testing"

	"github.com/lxn/win"
	"golang.org/x/sys/windows"
)

func TestPairingWindow(t *testing.T) {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	w := new(window)
	if !w.create() {
		t.Fatal("could not open the pairing window")
	}
	defer win.DestroyWindow(w.hwnd)
	win.ShowWindow(w.hwnd, win.SW_SHOWNORMAL)
	w.loading = true
	w.update()
	win.UpdateWindow(w.hwnd)
	if win.IsWindowEnabled(win.GetDlgItem(w.hwnd, copyID)) {
		t.Fatal("copy available before checks")
	}
	w.updates <- inspect([]byte(sampleStatus), []byte("{}"), check{OK: true})
	win.SendMessage(w.hwnd, done, 0, 0)
	win.UpdateWindow(w.hwnd)
	if !win.IsWindowEnabled(win.GetDlgItem(w.hwnd, copyID)) || win.IsWindowVisible(win.GetDlgItem(w.hwnd, nextID)) {
		t.Fatal("private link setup action unavailable")
	}
	w.updates <- fixture()
	win.SendMessage(w.hwnd, done, 0, 0)
	win.UpdateWindow(w.hwnd)
	if !win.IsWindowVisible(w.hwnd) || !win.IsWindowEnabled(win.GetDlgItem(w.hwnd, copyID)) {
		t.Fatal("pairing choices missing")
	}
	for _, family := range []uintptr{windows.AF_INET, windows.AF_INET6} {
		table, err := listeningSockets(family)
		if err != nil || len(table) < 4 {
			t.Fatalf("could not read local listener table: %v", err)
		}
	}
}

func TestWindowsRustDeskOwner(t *testing.T) {
	for _, tc := range []struct {
		family       uintptr
		stride, port int
	}{{windows.AF_INET, 24, 8}, {windows.AF_INET6, 56, 20}} {
		table := make([]byte, 4+tc.stride)
		binary.LittleEndian.PutUint32(table, 1)
		binary.LittleEndian.PutUint32(table[tc.stride:], 743)
		binary.BigEndian.PutUint16(table[4+tc.port:], 21118)
		if got := rustDeskOwners(table, tc.family); len(got) != 1 || got[0] != 743 {
			t.Fatalf("expected listener owner 743, got %v", got)
		}
		binary.BigEndian.PutUint16(table[4+tc.port:], 21119)
		if len(rustDeskOwners(table, tc.family)) != 0 {
			t.Fatal("unexpected listener on a different port")
		}
	}
}
