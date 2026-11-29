# slsk

A Soulseek client for the terminal: a full-screen TUI, and a one-shot command
surface built for scripts and agents.

Website: <https://re-invention.nl/soulseek-rs/>

## Installation

```bash
brew install michel/tap/slsk   # macOS and Linux, prebuilt
cargo install slsk             # anywhere with a Rust toolchain
```

## Usage

Run it with no subcommand for the interactive TUI:

```bash
slsk
```

Anything else is a one-shot command that runs headless. stdout carries records
only, stderr carries progress, and the exit code carries the verdict:

```bash
slsk search <QUERY>                # print matching files
slsk searches list|results|forget  # reuse a search instead of repeating it
slsk get <QUERY>                   # search, pick the best, download
slsk download <USER> <PATH>        # fetch one known file
slsk download --stdin              # fetch files listed on stdin
slsk transfer list [--kind upload] # queue state, progress and verdict
slsk transfer pause|resume|remove <USER> <PATH>
slsk transfer cancel <USER> <PATH> # stop a download or upload
slsk transfer slots <N>            # set the upload slot cap
slsk privileges check|own          # refresh or read privileged status
slsk browse <USER>                 # list a user's shared files
slsk serve [--follow]              # stay online sharing, stream uploads
slsk whoami                        # confirm credentials and connection
slsk user <NAME>                   # a peer's status and share counts
slsk room list|join|leave|say|users|listen
slsk wish add|remove|list|run|interval
slsk message send|read
slsk shares list|add|remove|status|reindex
slsk config path|list|get|set
slsk --port-mapping auto serve     # opt in to UPnP then NAT-PMP mapping
slsk portmap                       # actively probe and undo a mapping
slsk completions install           # tab completion for bash/zsh/fish
```

Add `--json` for newline-delimited JSON instead of tab-separated text, so
commands compose:

```bash
slsk search "rjd2" --json \
  | jq -c 'select(.size > 5000000 and .free_slot)' \
  | slsk download --stdin
```

Run `slsk --help` for the complete command reference, including nested
commands, their arguments and options, and an example for each. Command-specific
help is also available, for example `slsk room listen --help`. Running
`slsk` without a command still starts the interactive TUI.

Exit codes: `0` success, `2` usage or config, `3` connect or login, `4` nothing
found, `5` timed out, `6` transfer failed, `7` session lost mid-command, `1`
unexpected error.

The [full README](https://github.com/joshuarli/slsk#readme) documents every
command, record shape, flag, environment variable and `config.toml` key.

## Building from Source

```bash
git clone https://github.com/joshuarli/slsk.git
cd slsk
cargo build --release
```

## Library

To build your own Soulseek client, use the
[slsk-lib](https://crates.io/crates/slsk-lib) crate: the protocol
implementation this client is built on.
