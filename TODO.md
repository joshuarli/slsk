Prefix: SOUL
Next: 29

### SOUL-9 · P3 · Verify one controlled session against the public Soulseek network

- **Area:** Release verification
- **Where:** docs/protocol-coverage.md; scripts/interop_nicotine.py; docs/roadmap.md
- **Problem:** Local soulfind and Nicotine+ interoperability are verified, but live server behavior, real NAT conditions, and public peer behavior remain outside the checked evidence. Parked pending purpose-provided public-network credentials and the owner's authorization to use the live Soulseek network. Unblock when the owner supplies credentials and authorizes one bounded live verification; keep the local suites green meanwhile.
- **Recommendation:** When suitable credentials are available, run one bounded manual verification of login, search, browse, download, upload serving, and daemon reconnection against the public network, recording the client revision and any protocol deltas. Do not weaken the local suites to wait for it.
- **Fix with:** reference-parity
- **Effort:** M

### SOUL-10 · P3 · Decide the distribution contract the release workflow supports

- **Area:** Release and packaging
- **Where:** .github/workflows/release.yml:428-438,490-494; scripts/package-linux.sh:1-54; packaging/nfpm.yaml; README.md:83-105; docs/rfc/SOUL-10-decide-the-supported-distribution-contract.md
- **Problem:** The workflow publishes only three tar.xz archives and SHA256SUMS as release-<sha> prereleases, while the tree still carries an uncalled nfpm package path. The README now describes archive-only releases; older distribution channels are no longer documented as supported. The supported installation contract remains an owner decision. Evidence is shown by the workflow, README, RFC, and the absence of a caller for package-linux.sh. Parked: the linked RFC is still a draft and the distribution contract is an owner decision (tarball-only prereleases, first-class distribution packages, or a restored installer/nightly channel). Unblock when the owner accepts one RFC option; then implement that contract and delete the RFC in the ticket's closing commit.
- **Recommendation:** Decide among tarball-only prereleases, first-class distribution packages, or a restored installer/nightly channel using the linked RFC; then make the workflow, packaging files, metadata, and user docs implement that one contract.
- **Fix with:** dead-code-archaeology
- **Effort:** M
- **Design:** docs/rfc/SOUL-10-decide-the-supported-distribution-contract.md

### SOUL-27 · P3 · Brokered peer replies still use the stale session sender

- **Area:** Recovery and error propagation
- **Where:** slsk-lib/src/client/operations/peers.rs:87-99,131-159
- **Problem:** SOUL-23 moved report_cant_connect onto the stable server actor handle, but PeerConnectFailed still clones ctx.server_sender and discards send errors. That sender belongs to the dispatcher of the current connection; during the gap between a server disconnect and the next dispatcher, CantConnectToPeer and ConnectToPeer are sent into a receiver nobody reads and silently lost. Other operations-loop callers of ctx.server_sender share the pattern. Proven by source flow against SOUL-23's fix; no reconnect reproduction was run.
- **Recommendation:** Route these reply sends through the same server_actor_handle installed by SOUL-23 so the actor replays them until a session is live, and surface send failures. Audit the remaining ctx.server_sender clones for the same stale-window loss.
- **Fix with:** lifecycle-concurrency
- **Effort:** S

### SOUL-28 · P3 · Released builds report an all-zero revision

- **Area:** Owned-tool CLI
- **Where:** `slsk/build.rs`; `slsk/src/cli/version.rs`; the release workflow; https://github.com/joshuarli/usr/blob/728d4a2b/dotfiles/base/.agents/standards/design-cli.md#owned-tools
- **Problem:** `slsk --version` from release `458c1e6b` prints `git 000000000000`. `slsk/build.rs` falls back to zeros when `SLSK_GIT_SHA` is unset and git gives no commit, so a release cannot be traced to its source and nothing fails. The version also omits the maintainer footer on a terminal.
- **Recommendation:** Set `SLSK_GIT_SHA` in the release build, and make the release smoke test refuse the zero revision. On a terminal, end the version output with the maintainer footer once. Keep the redirected output as it is, because scripts read it. Test both on a PTY and redirected.
- **Acceptance:** A PTY test and a redirected test cover the version output, and the next release prints it.
- **Fix with:** none
- **Effort:** S

