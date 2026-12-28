// Compile the iOS-only transport with its production source and the same
// stream bounds as hbb_common::tcp::FramedStream::from.
use tokio;
#[path = "../../../src/client/homepc.rs"]
mod homepc;

pub async fn check_transport(peer: &str) -> std::io::Result<()> {
    fn stream<T: tokio::io::AsyncRead + tokio::io::AsyncWrite + Unpin + Send + Sync + 'static>(
        _: T,
    ) {
    }
    stream(homepc::connect(peer).await?.0);
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn invalid_address_fails_before_connecting() {
        let error = check_transport("127.0.0.1:21118").await.unwrap_err();
        assert_eq!(error.kind(), std::io::ErrorKind::InvalidInput);
    }

    // check.sh supplies a disposable loopback fixture. No TLS exemptions
    // or test addresses are compiled into the shipping dialer.
    #[cfg(target_os = "linux")]
    #[tokio::test]
    async fn tls_authenticates_the_windows_name_before_rustdesk_frames_flow() {
        use hbb_common::{tcp::FramedStream, Stream};
        use tokio::net::{TcpListener, TcpStream};
        use tokio_native_tls::{native_tls, TlsAcceptor};

        let sample = match std::env::var_os("HOMEPC_PAIRING_FILE") {
            Some(path) => std::fs::read_to_string(path).unwrap(),
            None => "homepc-v1:atlas.tail123.ts.net".into(),
        };
        let name = sample.trim_end().strip_prefix("homepc-v1:").unwrap();
        assert_eq!(name, "atlas.tail123.ts.net");
        let cert = std::fs::read(std::env::var("HOMEPC_TEST_P12").unwrap()).unwrap();
        let id = native_tls::Identity::from_pkcs12(&cert, "").unwrap();
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = TlsAcceptor::from(native_tls::TlsAcceptor::new(id).unwrap());
        let responder = tokio::spawn(async move {
            let (first, _) = listener.accept().await.unwrap();
            assert!(server.accept(first).await.is_err());
            let (second, _) = listener.accept().await.unwrap();
            let tls = server.accept(second).await.unwrap();
            let mut desktop = Stream::Tcp(FramedStream::from(tls, addr));
            for length in [64, 16_384, 1_048_576] {
                let request = desktop.next().await.unwrap().unwrap();
                assert_eq!(request.as_ref(), b"next");
                desktop.send_raw(vec![42; length]).await.unwrap();
            }
        });
        let first = TcpStream::connect(addr).await.unwrap();
        let error = homepc::verify_pc("another.tail123.ts.net", first)
            .await
            .err()
            .unwrap();
        assert_eq!(error.kind(), std::io::ErrorKind::PermissionDenied);
        let second = TcpStream::connect(addr).await.unwrap();
        let local = second.local_addr().unwrap();
        let tls = homepc::verify_pc(name, second).await.unwrap();
        let mut phone = Stream::Tcp(FramedStream::from(tls, local));
        for length in [64, 16_384, 1_048_576] {
            phone.send_raw(b"next".to_vec()).await.unwrap();
            let reply = phone.next().await.unwrap().unwrap();
            assert_eq!(reply.len(), length);
            assert!(reply.iter().all(|b| *b == 42));
        }
        responder.await.unwrap();
    }
}
