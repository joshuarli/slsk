//! Privileged status: `privileges`.

use super::{Ctx, Session};
use crate::output::{CliError, CliResult, PrivilegeRecord};

/// Ask the server to refresh its answer.
///
/// The server does not reply directly, so exit 0 means the request went out,
/// not that the account is privileged; `privileges own` reads the answer.
pub fn check(ctx: &Ctx) -> CliResult {
    let session = Session::open(ctx)?;
    session.client.check_privileges().map_err(|e| {
        CliError::connection(format!("cannot check privileges: {e}"))
    })
}

pub fn own(ctx: &Ctx) -> CliResult {
    let session = Session::open(ctx)?;
    ctx.out.emit(&PrivilegeRecord {
        user: session.client.username(),
        seconds: session.client.own_privilege_seconds(),
    });
    Ok(())
}
