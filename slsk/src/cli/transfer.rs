//! `transfer`: transfers in flight.

use crate::cli::command::{
    command, flag, value, with_default, CommandId, CommandSpec, OptionSpec,
    PositionalSpec, ValueKind,
};
use crate::cli::error::ParseError;
use crate::cli::parse::Parsed;
use std::str::FromStr;

pub const KIND: OptionSpec = with_default(
    value(
        None,
        "kind",
        "KIND",
        ValueKind::Choice(TransferKind::CHOICES),
        "Which direction to list",
    ),
    "download",
);

pub const QUEUED: OptionSpec = flag(
    None,
    "queued",
    "Remove only the place in the queue, leaving any partial file intact",
);

#[derive(Copy, Clone, Debug, Default, PartialEq, Eq)]
pub enum TransferKind {
    #[default]
    Download,
    Upload,
}

impl TransferKind {
    pub const CHOICES: &'static [&'static str] = &["download", "upload"];
}

impl FromStr for TransferKind {
    type Err = ();

    fn from_str(value: &str) -> Result<Self, Self::Err> {
        match value {
            "download" => Ok(Self::Download),
            "upload" => Ok(Self::Upload),
            _ => Err(()),
        }
    }
}

#[derive(Debug)]
pub enum TransferCommand {
    List { kind: TransferKind },
    Pause { user: String, path: String },
    Resume { user: String, path: String },
    Remove { user: String, path: String, queued: bool },
    Cancel { user: String, path: String },
    Slots { slots: usize },
}

impl TransferCommand {
    pub fn from_parsed(
        id: CommandId,
        parsed: &Parsed,
    ) -> Result<Self, ParseError> {
        Ok(match id {
            CommandId::TransferList => Self::List {
                kind: parsed.enum_value(&KIND, TransferKind::Download)?,
            },
            CommandId::TransferPause => Self::Pause {
                user: parsed.required_string(0)?,
                path: parsed.required_string(1)?,
            },
            CommandId::TransferResume => Self::Resume {
                user: parsed.required_string(0)?,
                path: parsed.required_string(1)?,
            },
            CommandId::TransferRemove => Self::Remove {
                user: parsed.required_string(0)?,
                path: parsed.required_string(1)?,
                queued: parsed.flag(&QUEUED),
            },
            CommandId::TransferCancel => Self::Cancel {
                user: parsed.required_string(0)?,
                path: parsed.required_string(1)?,
            },
            CommandId::TransferSlots => {
                let raw = parsed.required_string(0)?;
                let slots: usize =
                    raw.parse().map_err(|_| invalid_slots(&raw))?;
                if !(1..=1024).contains(&slots) {
                    return Err(invalid_slots(&raw));
                }
                Self::Slots { slots }
            }
            _ => {
                return Err(ParseError::new(format!(
                    "internal: {id:?} is not a transfer command"
                )))
            }
        })
    }
}

fn invalid_slots(raw: &str) -> ParseError {
    ParseError::new(format!(
        "invalid slot count '{raw}': expected 1..=1024"
    ))
}

fn transfer_positionals(spec: CommandSpec) -> CommandSpec {
    spec.positional(PositionalSpec {
        name: "USER",
        required: true,
        repeatable: false,
        help: "The other side of the transfer",
    })
    .positional(PositionalSpec {
        name: "PATH",
        required: true,
        repeatable: false,
        help: "Remote path exactly as printed by `search`, `browse`, or `serve`",
    })
}

pub fn spec() -> CommandSpec {
    command(CommandId::Transfer, "transfer", "Transfers in flight")
        .subcommand(
            command(
                CommandId::TransferList,
                "list",
                "List downloads (or uploads with --kind upload) and their state",
            )
            .option(KIND),
        )
        .subcommand(transfer_positionals(command(
            CommandId::TransferPause,
            "pause",
            "Hold a queued or running download; resume later",
        )))
        .subcommand(transfer_positionals(command(
            CommandId::TransferResume,
            "resume",
            "Start a download that was paused",
        )))
        .subcommand(transfer_positionals(command(
            CommandId::TransferRemove,
            "remove",
            "Stop a download and delete its partial file",
        ))
        .option(QUEUED))
        .subcommand(transfer_positionals(command(
            CommandId::TransferCancel,
            "cancel",
            "Stop a download or upload; a cancelled download's partial file is deleted",
        )))
        .subcommand(
            command(
                CommandId::TransferSlots,
                "slots",
                "Set how many uploads may run at once",
            )
            .positional(PositionalSpec {
                name: "SLOTS",
                required: true,
                repeatable: false,
                help: "Uploads to run at once, from 1 to 1024",
            }),
        )
        .requires_subcommand()
        .with_help()
}
