package main

import (
	"context"
	"encoding/binary"
	"net/netip"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"syscall"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
)

func enableServe() bool {
	programFiles, err := windows.KnownFolderPath(windows.FOLDERID_ProgramFiles, 0)
	if err != nil {
		return false
	}
	ctx, cancel := context.WithTimeout(context.Background(), 18*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, filepath.Join(programFiles, "Tailscale", "tailscale.exe"), serveArgs()...)
	cmd.SysProcAttr = &syscall.SysProcAttr{HideWindow: true}
	return cmd.Run() == nil
}

func diagnose() result {
	var status, serve []byte
	var checks sync.WaitGroup
	programFiles, err := windows.KnownFolderPath(windows.FOLDERID_ProgramFiles, 0)
	if err == nil {
		exe := filepath.Join(programFiles, "Tailscale", "tailscale.exe")
		checks.Go(func() { status = readStatus(exe, "status", "--json", "--peers=false") })
		checks.Go(func() { serve = readStatus(exe, "serve", "status", "--json") })
	}
	listener := rustDeskListener()
	checks.Wait()
	return inspect(status, serve, listener)
}

func readStatus(exe string, args ...string) []byte {
	ctx, cancel := context.WithTimeout(context.Background(), 7*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, exe, args...)
	cmd.SysProcAttr = &syscall.SysProcAttr{HideWindow: true}
	data, err := cmd.Output()
	if err != nil {
		return nil
	}
	return data
}

var getTable = windows.NewLazySystemDLL("iphlpapi.dll").NewProc("GetExtendedTcpTable")

func rustDeskListener() check {
	found := false
	for _, family := range []uintptr{windows.AF_INET, windows.AF_INET6} {
		rows, err := listeningSockets(family)
		if err != nil {
			return check{false, "Windows could not check the RustDesk listener. Try Refresh."}
		}
		for _, pid := range rustDeskOwners(rows, family) {
			if !isRustDesk(pid) {
				return check{false, "Another or unverified process owns 21118. Check it before pairing."}
			}
			found = true
		}
	}
	if !found {
		return check{false, "Install the service and set a password. Protect port 21118 before enabling Direct IP."}
	}
	return check{true, "Listening on 21118. Verify your firewall and IP whitelist."}
}

// Request the local listener table with owner PIDs. No network probe is made.
func listeningSockets(family uintptr) ([]byte, error) {
	const TCPTableOwnerPIDListener = 3
	size := uint32(16384)
	for {
		buf := make([]byte, size)
		rc, _, _ := getTable.Call(uintptr(unsafe.Pointer(&buf[0])), uintptr(unsafe.Pointer(&size)), 0, family, TCPTableOwnerPIDListener, 0)
		switch syscall.Errno(rc) {
		case 0:
			return buf[:size], nil
		case windows.ERROR_INSUFFICIENT_BUFFER:
			continue
		default:
			return nil, syscall.Errno(rc)
		}
	}
}

func rustDeskOwners(table []byte, family uintptr) []uint32 {
	// MIB_TCPROW_OWNER_PID and MIB_TCP6ROW_OWNER_PID use network byte order
	// for ports and addresses, native order for the row count and PID.
	stride, addr, port := 24, 4, 8
	if family == windows.AF_INET6 {
		stride, addr, port = 56, 0, 20
	}
	var owners []uint32
	count := binary.LittleEndian.Uint32(table)
	rows := table[4:]
	for i := uint32(0); i < count && len(rows) >= stride; i++ {
		row := rows[:stride]
		rows = rows[stride:]
		if binary.BigEndian.Uint16(row[port:]) != 21118 {
			continue
		}
		width := 4
		if family == windows.AF_INET6 {
			width = 16
		}
		ip, _ := netip.AddrFromSlice(row[addr : addr+width])
		if ip.IsUnspecified() || ip.Unmap() == netip.AddrFrom4([4]byte{127, 0, 0, 1}) {
			owners = append(owners, binary.LittleEndian.Uint32(row[stride-4:]))
		}
	}
	return owners
}

func isRustDesk(pid uint32) bool {
	handle, err := windows.OpenProcess(windows.PROCESS_QUERY_LIMITED_INFORMATION, false, pid)
	if err != nil {
		return false
	}
	defer windows.CloseHandle(handle)
	path := make([]uint16, 32768)
	size := uint32(len(path))
	if windows.QueryFullProcessImageName(handle, 0, &path[0], &size) != nil {
		return false
	}
	return strings.EqualFold(filepath.Base(windows.UTF16ToString(path[:size])), "rustdesk.exe")
}
