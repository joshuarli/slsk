//! Persistence for the TUI binary: config file, secrets, and state.
//!
//! Everything here is deliberately outside `slsk-lib` (which stays
//! zero-dependency); the lib keeps receiving plain values via
//! `ClientSettings`.

pub mod config;
pub mod paths;
pub mod secret;
pub mod snapshot;
pub mod state;
