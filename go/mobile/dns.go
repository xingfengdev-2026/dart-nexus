package mobile

import (
	"context"
	"fmt"
	"net"

	M "github.com/xjasonlyu/tun2socks/v2/metadata"
	"github.com/xjasonlyu/tun2socks/v2/proxy"
)

// proxyDialer uses SOCKS5 for TCP and the proxy core's UDP relay for UDP.
type proxyDialer struct {
	tcp proxy.Dialer
}

func (d *proxyDialer) DialContext(ctx context.Context, metadata *M.Metadata) (net.Conn, error) {
	return d.tcp.DialContext(ctx, metadata)
}

func (d *proxyDialer) DialUDP(metadata *M.Metadata) (net.PacketConn, error) {
	client := currentProxyClient()
	if client == nil {
		return nil, fmt.Errorf("proxy client not running")
	}
	target := metadata.DestinationAddress()
	pc, err := client.DialUDP(target)
	if err != nil {
		return nil, fmt.Errorf("proxy udp %s: %w", target, err)
	}
	return pc, nil
}
