// Package mobile provides gomobile bindings for the proxy client.
// Exposed to Android via: import mobile.Mobile
package mobile

import (
	"encoding/json"
	"fmt"
	"io"
	"log"
	"os"
	"runtime/debug"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"

	proxyapi "proxy/api"

	"github.com/xjasonlyu/tun2socks/v2/core"
	"github.com/xjasonlyu/tun2socks/v2/core/device"
	"github.com/xjasonlyu/tun2socks/v2/core/device/fdbased"
	"github.com/xjasonlyu/tun2socks/v2/proxy"
	"github.com/xjasonlyu/tun2socks/v2/tunnel"
	"gvisor.dev/gvisor/pkg/tcpip/stack"
)

// ── Persistent log file + in-memory ring buffer ───────────────────────────────

const maxLogLines = 500

var (
	logMu    sync.Mutex
	logLines []string

	logFileMu  sync.Mutex
	logFileRef *os.File
	logFilePth string
	logEnabled atomic.Bool
)

func isLogEnabled() bool {
	return logEnabled.Load()
}

// SetLogEnabled controls logging behavior at runtime.
// default should be false for performance.
func SetLogEnabled(enabled bool) {
	logEnabled.Store(enabled)
	if !enabled {
		logFileMu.Lock()
		if logFileRef != nil {
			_ = logFileRef.Close()
			logFileRef = nil
		}
		logFileMu.Unlock()
	}
}

// IsLogEnabled reports current log switch state.
func IsLogEnabled() bool {
	return isLogEnabled()
}

func logf(format string, args ...any) {
	if !isLogEnabled() {
		return
	}
	log.Printf(format, args...)
}

func logln(args ...any) {
	if !isLogEnabled() {
		return
	}
	log.Println(args...)
}

// SetLogFile opens path for appending. O_APPEND ensures previous content
// (including crash logs from prior process) is preserved.
func SetLogFile(path string) string {
	if !isLogEnabled() {
		return ""
	}

	logFileMu.Lock()
	defer logFileMu.Unlock()

	if logFileRef != nil {
		logFileRef.Close()
		logFileRef = nil
	}

	f, err := os.OpenFile(path, os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0644)
	if err != nil {
		return fmt.Sprintf("open log file %s: %v", path, err)
	}
	logFileRef = f
	logFilePth = path
	f.WriteString("\n=== process started ===\n")
	f.Sync()
	return ""
}

// Log writes a message from the Android/Kotlin side into the shared log.
// Call from Kotlin: Mobile.log("tag: message")
func Log(msg string) {
	logf("%s", msg)
}

// ClearLogs removes the log file and resets the in-memory buffer.
func ClearLogs() {
	logFileMu.Lock()
	path := logFilePth
	if logFileRef != nil {
		_ = logFileRef.Close()
		logFileRef = nil
	}
	if path != "" {
		_ = os.Remove(path)
	}
	logFileMu.Unlock()

	logMu.Lock()
	logLines = logLines[:0]
	logMu.Unlock()
}

// ringWriter captures log output to: in-memory ring + file + stderr (logcat).
type ringWriter struct{}

func (ringWriter) Write(p []byte) (int, error) {
	if !isLogEnabled() {
		return len(p), nil
	}

	// In-memory ring buffer (lost on crash, used for live view fallback)
	s := strings.TrimRight(string(p), "\n")
	if s != "" {
		logMu.Lock()
		logLines = append(logLines, s)
		if len(logLines) > maxLogLines {
			logLines = logLines[len(logLines)-maxLogLines:]
		}
		logMu.Unlock()
	}
	// Persistent file write without per-line fsync:
	// fsync on every log line causes heavy I/O stalls under load and can
	// materially reduce VPN throughput.
	logFileMu.Lock()
	if logFileRef != nil {
		logFileRef.Write(p)
	}
	logFileMu.Unlock()
	// Android logcat
	return os.Stderr.Write(p)
}

func init() {
	logEnabled.Store(false)
	log.SetOutput(ringWriter{})
	log.SetFlags(log.LstdFlags | log.Lmicroseconds)
}

// GetLogs reads the last ≤512 KB of the log file (crash-safe).
func GetLogs() string {
	logFileMu.Lock()
	path := logFilePth
	logFileMu.Unlock()

	if path != "" {
		f, err := os.Open(path)
		if err == nil {
			defer f.Close()
			info, err := f.Stat()
			if err == nil {
				const maxRead = 512 * 1024
				if info.Size() > maxRead {
					f.Seek(info.Size()-maxRead, io.SeekStart)
				}
				data, err := io.ReadAll(f)
				if err == nil {
					return string(data)
				}
			}
		}
	}

	logMu.Lock()
	defer logMu.Unlock()
	return strings.Join(logLines, "\n")
}

// ── Proxy lifecycle ───────────────────────────────────────────────────────────

type nodeJSON struct {
	Address     string `json:"address"`
	Password    string `json:"password"`
	Cipher      string `json:"cipher"`
	Protocol    string `json:"protocol"`
	Connections int    `json:"connections"`
	MaxStreams  int    `json:"max_streams"`
}

const internalSOCKS5 = "127.0.0.1:18080"

var (
	mu               sync.Mutex
	proxyClient      *proxyapi.Client
	tun2socksRunning bool
	t2sDevice        device.Device
	t2sStack         *stack.Stack
)

func currentProxyClient() *proxyapi.Client {
	mu.Lock()
	c := proxyClient
	mu.Unlock()
	return c
}

func StartProxy(nodeJson string) string {
	mu.Lock()
	defer mu.Unlock()

	if proxyClient != nil {
		logln("go: startProxy: already running, skipping")
		return ""
	}

	var node nodeJSON
	if err := json.Unmarshal([]byte(nodeJson), &node); err != nil {
		return fmt.Sprintf("parse node: %v", err)
	}

	if node.Protocol == "" {
		node.Protocol = "mux"
	}

	logf("go: startProxy: connecting to %s (protocol=%s cipher=%s conns=%d streams=%d)",
		node.Address, node.Protocol, node.Cipher, node.Connections, node.MaxStreams)

	c, err := proxyapi.StartWithProtocol(
		node.Address,
		node.Password,
		node.Cipher,
		node.Protocol,
		node.Connections,
		node.MaxStreams,
		internalSOCKS5,
	)
	if err != nil {
		// Only fatal errors (e.g. bad password/cipher) fail here.
		// Connection failures are handled by background retry.
		logf("go: startProxy: FAILED: %v", err)
		return err.Error()
	}

	proxyClient = c
	if c.Available() {
		logf("go: startProxy: OK → SOCKS5 on %s (server reachable)", internalSOCKS5)
	} else {
		logf("go: startProxy: OK → SOCKS5 on %s (server unreachable, retrying in background)", internalSOCKS5)
	}
	return ""
}

func StopProxy() {
	mu.Lock()
	c := proxyClient
	proxyClient = nil
	mu.Unlock()
	if c == nil {
		return
	}
	logln("go: stopProxy: closing pool + SOCKS5")
	c.Close()
	logln("go: stopProxy: done")
}

// IsProxyAvailable returns true if the proxy has at least one live
// connection to the server. Called by Kotlin to distinguish "connected"
// from "unavailable" (VPN up but server unreachable).
func IsProxyAvailable() bool {
	mu.Lock()
	defer mu.Unlock()
	if proxyClient == nil {
		return false
	}
	return proxyClient.Available()
}

func StartTun2Socks(tunFd int, socksAddr string) string {
	mu.Lock()
	defer mu.Unlock()

	if tun2socksRunning {
		logln("go: startTun2Socks: already running, skipping")
		return ""
	}

	logf("go: startTun2Socks: fd=%d socks=%s", tunFd, socksAddr)

	defer func() {
		if r := recover(); r != nil {
			logf("go: startTun2Socks: PANIC: %v\n%s", r, debug.Stack())
		}
	}()

	// 1. Create SOCKS5 proxy dialer for TCP and custom UDP dialer.
	logln("go: startTun2Socks: creating SOCKS5 proxy dialer...")
	socks5Proxy, err := proxy.NewSocks5(socksAddr, "", "")
	if err != nil {
		logf("go: startTun2Socks: SOCKS5 proxy creation failed: %v", err)
		return fmt.Sprintf("socks5 proxy: %v", err)
	}
	tunnel.T().SetDialer(&proxyDialer{tcp: socks5Proxy})
	logln("go: startTun2Socks: SOCKS5 proxy dialer OK (all UDP proxied)")

	// 2. Open TUN fd as a gVisor link endpoint
	logf("go: startTun2Socks: opening fd %d as fdbased device (MTU=1500)...", tunFd)
	dev, err := fdbased.Open(strconv.Itoa(tunFd), 1500, 0)
	if err != nil {
		logf("go: startTun2Socks: fdbased.Open failed: %v", err)
		return fmt.Sprintf("open fd device: %v", err)
	}
	logln("go: startTun2Socks: fdbased device OK")

	// 3. Create gVisor network stack
	logln("go: startTun2Socks: creating gVisor network stack...")
	s, err := core.CreateStack(&core.Config{
		LinkEndpoint:     dev,
		TransportHandler: tunnel.T(),
	})
	if err != nil {
		dev.Close()
		logf("go: startTun2Socks: CreateStack failed: %v", err)
		return fmt.Sprintf("create stack: %v", err)
	}
	logln("go: startTun2Socks: gVisor stack OK")

	t2sDevice = dev
	t2sStack = s
	tun2socksRunning = true
	logf("go: startTun2Socks: tun2socks is UP (fd=%d → socks5://%s)", tunFd, socksAddr)
	return ""
}

func StopTun2Socks() {
	mu.Lock()
	defer mu.Unlock()
	defer func() {
		if r := recover(); r != nil {
			logf("go: stopTun2Socks: PANIC: %v\n%s", r, debug.Stack())
		}
	}()

	if !tun2socksRunning {
		return
	}
	logln("go: stopTun2Socks: stopping...")

	// Mark as stopped first so late callers don't touch closing objects.
	tun2socksRunning = false

	// Close stack first, then device. This order is generally safer because
	// stack goroutines can still reference the link endpoint during teardown.
	if t2sStack != nil {
		logln("go: stopTun2Socks: closing stack...")
		t2sStack.Close()
		t2sStack = nil
	}
	if t2sDevice != nil {
		logln("go: stopTun2Socks: closing device...")
		t2sDevice.Close()
		t2sDevice = nil
	}

	logln("go: stopTun2Socks: done")
}

// ForceDetachTun resets tun2socks state without calling stop logic.
// Samsung fallback path uses this to allow a fresh StartTun2Socks after
// VPN interface is closed on the Kotlin side.
func ForceDetachTun() {
	mu.Lock()
	defer mu.Unlock()
	tun2socksRunning = false
	t2sDevice = nil
	t2sStack = nil
}
