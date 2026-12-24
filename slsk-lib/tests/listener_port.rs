//! A client frees its listener port as soon as it is done with it.
//!
//! These tests bind a port again right after it was let go, so nothing in this
//! binary may spawn a process: until it execs, a child holds a copy of every
//! listener that was open at the fork.

pub mod support;

use slsk::{Client, ClientSettings, ClientVersion, PeerAddress};
use support::free_port;

#[test]
fn a_dropped_client_has_released_its_listener_port_when_drop_returns() {
    let port = free_port().expect("a port to hold");

    for round in 0..25 {
        let mut client = Client::with_settings(ClientSettings {
            username: "e2e_port_release_now".to_string(),
            password: "pw".to_string(),
            server_address: PeerAddress::new("127.0.0.1".to_string(), 1),
            enable_listen: true,
            listen_port: port,
            shared_directories: Vec::new(),
            accept_children: false,
            version: ClientVersion::default(),
        });
        client.connect().expect("bind the listener");
        assert_eq!(client.listen_port(), Some(port), "round {round}");
        drop(client);

        assert!(
            std::net::TcpListener::bind(("0.0.0.0", port)).is_ok(),
            "round {round}: the port is still held once drop has returned"
        );
    }
}

#[test]
fn a_cancelled_client_never_binds_its_port() {
    let port = free_port().expect("a port to hold");
    let mut client = Client::with_settings(ClientSettings {
        username: "e2e_cancelled_bind".to_string(),
        password: "pw".to_string(),
        server_address: PeerAddress::new("127.0.0.1".to_string(), 1),
        enable_listen: true,
        listen_port: port,
        shared_directories: Vec::new(),
        accept_children: false,
        version: ClientVersion::default(),
    });

    client.cancel_handle().cancel();

    assert!(client.connect().is_err());
    assert_eq!(client.listen_port(), None);
    assert!(std::net::TcpListener::bind(("0.0.0.0", port)).is_ok());
}
