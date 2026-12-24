//! What every server-backed test binary shares: ports nobody else is handed,
//! and a bound on how many tests drive a server at once.

use std::net::TcpStream;
use std::sync::atomic::{AtomicU32, Ordering};
use std::sync::{Condvar, Mutex};

/// How many tests may drive a soulfind of their own at the same time.
///
/// Each of these tests runs a soulfind and one or more real clients. Letting
/// the harness start a dozen of those at once starves the servers, and a login
/// that goes unanswered fails a test for a reason that has nothing to do with
/// the code under test.
const MAX_SERVER_TESTS: usize = 8;

static RUNNING: Mutex<usize> = Mutex::new(0);
static FINISHED: Condvar = Condvar::new();

/// Permission to drive a server, held for the length of a test.
pub struct ServerPermit(());

impl ServerPermit {
    /// Wait for a turn. Tests against the one server named by
    /// `SLSK_TEST_SERVER` take turns, because they share its state.
    pub fn acquire() -> Self {
        let limit = if std::env::var_os("SLSK_TEST_SERVER").is_some() {
            1
        } else {
            MAX_SERVER_TESTS
        };
        let running = RUNNING.lock().unwrap();
        let mut running = FINISHED
            .wait_while(running, |running| *running >= limit)
            .unwrap();
        *running += 1;
        Self(())
    }
}

impl Drop for ServerPermit {
    fn drop(&mut self) {
        *RUNNING.lock().unwrap() -= 1;
        FINISHED.notify_one();
    }
}

/// A port that is free now and is handed out once per test binary.
///
/// It comes from below the default ephemeral ranges of Linux (32768 and up) and
/// macOS (49152 and up), so outgoing connections and `:0` binds do not take it
/// between this call and the bind that uses it.
pub fn free_port() -> Option<u16> {
    const FIRST: u32 = 12_000;
    const COUNT: u32 = 20_000;
    static NEXT: AtomicU32 = AtomicU32::new(0);
    // Coprime to COUNT and near its golden ratio, so binaries whose process
    // ids are close start far apart.
    let start = std::process::id() % COUNT * 12_361;
    for _ in 0..COUNT {
        let step = NEXT.fetch_add(1, Ordering::Relaxed) % COUNT;
        let port = u16::try_from(FIRST + (start + step) % COUNT).ok()?;
        // Probe by connecting: a listener opened here would live on in any
        // child another test forks at this moment.
        if TcpStream::connect(("127.0.0.1", port)).is_err() {
            return Some(port);
        }
    }
    None
}
