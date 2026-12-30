##! Build, check and test the static Linux release against the Crabc libc pinned in crabc.lock.json.
##! Run it with bootstrap/buildlib-tasks on a host of the target's architecture.

proc crabc_cargo(target: Str, options: List[Str], arguments: List[Str]) -> Result[Unit, Error] {
  let entry = f"{env.get("XSH_MODULE_PATH")?}/crabc_cargo.xsh"
  let xsh = p"/proc/self/exe".readlink()?.display()
  let pins = ["--lock", "packaging/crabc.lock.json", "--target", target, "--cache", ".work/crabc"]
  let status = process.run(process.command_argv(xsh, ["xsh", entry, "--", "--"] + pins + options + ["--"] + arguments))?
  guard status.ok else { fail f"cargo {arguments[0]} failed for {target}" }
}

cli main(target: Str) {
  let std = ["-Z", "build-std=std", "-Z", "build-std-features="]
  let binary = f"target/{target}/dist/slsk"
  crabc_cargo(target, ["--binary", binary], ["build", "--locked", "--profile", "dist", "-p", "slsk"] + std)?
  print fp"{binary}.crabc-link.json".read_text()?
  let scratch = fs.cwd()? / ".work/tmp"
  scratch.mkdir(parents: true)?
  env ({TMPDIR: scratch.display()}) {
    crabc_cargo(target, [], ["test", "--locked", "--quiet", "-Z", "build-std=std"])?
    crabc_cargo(target, [], ["test", "--locked", "--quiet", "-Z", "build-std=std", "-p", "slsk", "--features", "fixtures", "--test", "tui_snapshots"])?
  }
  fp"{binary}".copy(to: fp"slsk-{target}-static", overwrite: true)?
}
