// Use the verified TLS connection for the entire RustDesk session, including retries.
// A preflight probe followed by a separate plaintext connection would not authenticate it.
use super::tokio;
use std::{
    future::Future,
    io::{Error, ErrorKind, Result},
    net::{IpAddr, SocketAddr},
    time::Duration,
};
use tokio::net::{lookup_host, TcpStream};
use tokio_native_tls::{native_tls, TlsConnector, TlsStream};

fn host(peer: &str) -> Option<&str> {
    let name = peer.strip_suffix(":8443")?;
    let prefix = name.strip_suffix(".ts.net")?;
    let valid = |label: &str| {
        (1..=63).contains(&label.len())
            && !label.starts_with('-')
            && !label.ends_with('-')
            && label
                .bytes()
                .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-')
    };
    let (machine, tailnet) = prefix.split_once('.')?;
    (valid(machine) && valid(tailnet)).then_some(name)
}

fn tailnet_ip(ip: IpAddr) -> bool {
    match ip {
        IpAddr::V4(v) => matches!(v.octets(), [100, 64..=127, _, _]),
        IpAddr::V6(v) => matches!(v.segments(), [0xfd7a, 0x115c, 0xa1e0, ..]),
    }
}

// Keep the resolver's preferred family, but give the other family a chance
// when the first TCP route stalls. Only the winning socket reaches TLS.
async fn first_reachable<T>(
    preferred: impl Future<Output = Result<T>>,
    alternate: impl Future<Output = Result<T>>,
) -> Result<T> {
    tokio::pin!(preferred);
    match tokio::time::timeout(Duration::from_millis(250), &mut preferred).await {
        Ok(Ok(connection)) => Ok(connection),
        Ok(Err(_)) => alternate.await,
        Err(_) => tokio::select! {
            Ok(connection) = preferred => Ok(connection),
            Ok(connection) = alternate => Ok(connection),
            else => Err(ErrorKind::NotConnected.into()),
        },
    }
}

pub(super) async fn connect(peer: &str) -> Result<(TlsStream<TcpStream>, SocketAddr)> {
    let name = host(peer)
        .ok_or_else(|| Error::new(ErrorKind::InvalidInput, "Check the full Tailscale PC name."))?;
    let dial = async {
        let offline = || {
            Error::new(
                ErrorKind::NotConnected,
                "Check Tailscale, the PC name and VPN On Demand.",
            )
        };
        let mut addresses = lookup_host((name, 8443))
            .await
            .map_err(|_| offline())?
            .filter(|address| tailnet_ip(address.ip()))
            .peekable();
        let ipv4_first = addresses.peek().ok_or_else(offline)?.is_ipv4();
        let (primary, backup): (Vec<_>, Vec<_>) =
            addresses.partition(|addr| addr.is_ipv4() == ipv4_first);
        let dial = TcpStream::connect(primary.as_slice());
        let tcp = if backup.is_empty() {
            dial.await
        } else {
            first_reachable(dial, TcpStream::connect(backup.as_slice())).await
        }
        .map_err(|_| {
            Error::new(
                ErrorKind::NotConnected,
                "Check that the PC is awake and Tailscale Serve is running on port 8443.",
            )
        })?;
        let local = tcp.local_addr()?;
        if !tailnet_ip(local.ip()) || !tailnet_ip(tcp.peer_addr()?.ip()) {
            return Err(offline());
        }
        tcp.set_nodelay(true)?;
        let stream = verify_pc(name, tcp).await?;
        Ok((stream, local))
    };
    tokio::time::timeout(Duration::from_secs(18), dial)
        .await
        .map_err(|_| {
            Error::new(
                ErrorKind::TimedOut,
                "PC timed out. Check the PC and Tailscale on both devices.",
            )
        })?
}

pub(super) async fn verify_pc(name: &str, tcp: TcpStream) -> Result<TlsStream<TcpStream>> {
    let tls = TlsConnector::from(native_tls::TlsConnector::new().map_err(Error::other)?);
    tls.connect(name, tcp).await.map_err(|_| {
        Error::new(
            ErrorKind::PermissionDenied,
            "Could not verify this PC. Check its Tailscale name and HTTPS certificate.",
        )
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_full_machine_names_on_the_serve_port() {
        assert_eq!(
            host("desk-2.tail123.ts.net:8443"),
            Some("desk-2.tail123.ts.net")
        );
        for bad in [
            "desk.ts.net:8443",
            "desk.tail.ts.net:21118",
            "desk.tail.ts.net.evil:8443",
            "name@desk.tail.ts.net:8443",
            "-x.t.ts.net:8443",
            "desk.t.ts.net:8443/r",
            "100.64.0.1:21118",
        ] {
            assert!(host(bad).is_none());
        }
    }

    #[tokio::test]
    async fn stalled_address_family_cannot_consume_the_entire_dial_timeout() {
        let slow = std::future::pending::<Result<usize>>();
        let connection = tokio::time::timeout(
            Duration::from_secs(2),
            first_reachable(slow, async { Ok(2) }),
        )
        .await
        .unwrap()
        .unwrap();
        assert_eq!(connection, 2);
        let fast = first_reachable(async { Ok(1) }, async { panic!("unnecessary second dial") });
        assert_eq!(fast.await.unwrap(), 1);
        let fail = || async { Err::<u8, _>(ErrorKind::ConnectionRefused.into()) };
        assert_eq!(first_reachable(fail(), async { Ok(2) }).await.unwrap(), 2);
        assert!(first_reachable(fail(), fail()).await.is_err());
    }

    #[test]
    fn neither_public_nor_lan_addresses_are_candidates() {
        for good in ["100.64.0.1", "100.127.255.254", "fd7a:115c:a1e0::1"] {
            assert!(tailnet_ip(good.parse().unwrap()));
        }
        for bad in [
            "100.63.255.255",
            "100.128.0.0",
            "192.168.0.1",
            "127.0.0.1",
            "::1",
            "fd7a:115c:a1e1::1",
        ] {
            assert!(!tailnet_ip(bad.parse().unwrap()));
        }
    }
}
