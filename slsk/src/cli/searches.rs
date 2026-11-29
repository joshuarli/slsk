//! `searches`: state of searches this session has already run.

use crate::cli::command::{command, CommandId, CommandSpec, PositionalSpec};
use crate::cli::error::ParseError;
use crate::cli::parse::Parsed;

#[derive(Debug)]
pub enum SearchesCommand {
    List,
    Results { query: String },
    Forget { query: String },
}

impl SearchesCommand {
    pub fn from_parsed(
        id: CommandId,
        parsed: &Parsed,
    ) -> Result<Self, ParseError> {
        Ok(match id {
            CommandId::SearchesList => Self::List,
            CommandId::SearchesResults => Self::Results {
                query: parsed.required_string(0)?,
            },
            CommandId::SearchesForget => Self::Forget {
                query: parsed.required_string(0)?,
            },
            _ => {
                return Err(ParseError::new(format!(
                    "internal: {id:?} is not a searches command"
                )))
            }
        })
    }
}

pub fn spec() -> CommandSpec {
    command(CommandId::Searches, "searches", "Searches this session knows")
        .subcommand(command(
            CommandId::SearchesList,
            "list",
            "List searches and how many files each has collected",
        ))
        .subcommand(
            command(
                CommandId::SearchesResults,
                "results",
                "Print the files collected by an earlier search",
            )
            .positional(PositionalSpec {
                name: "QUERY",
                required: true,
                repeatable: false,
                help: "The query exactly as it was searched",
            }),
        )
        .subcommand(
            command(
                CommandId::SearchesForget,
                "forget",
                "Drop a search and its results from the session",
            )
            .positional(PositionalSpec {
                name: "QUERY",
                required: true,
                repeatable: false,
                help: "The query exactly as it was searched",
            }),
        )
        .requires_subcommand()
        .with_help()
}
