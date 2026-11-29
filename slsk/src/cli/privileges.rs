//! `privileges`: the account's standing with the server.

use crate::cli::command::{command, CommandId, CommandSpec};
use crate::cli::error::ParseError;
use crate::cli::parse::Parsed;

#[derive(Debug)]
pub enum PrivilegesCommand {
    Check,
    Own,
}

impl PrivilegesCommand {
    pub fn from_parsed(
        id: CommandId,
        _parsed: &Parsed,
    ) -> Result<Self, ParseError> {
        match id {
            CommandId::PrivilegesCheck => Ok(Self::Check),
            CommandId::PrivilegesOwn => Ok(Self::Own),
            _ => Err(ParseError::new(format!(
                "internal: {id:?} is not a privileges command"
            ))),
        }
    }
}

pub fn spec() -> CommandSpec {
    command(
        CommandId::Privileges,
        "privileges",
        "Check privileged status on the server",
    )
    .subcommand(command(
        CommandId::PrivilegesCheck,
        "check",
        "Ask the server to refresh this account's privilege status",
    ))
    .subcommand(command(
        CommandId::PrivilegesOwn,
        "own",
        "Print the privilege seconds the server last reported",
    ))
    .requires_subcommand()
    .with_help()
}
