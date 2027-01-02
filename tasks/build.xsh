##! Test slsk on this host, or build one release target. Run it with bootstrap/buildlib-tasks.
const SNAPSHOTS = ["test", "--locked", "--quiet", "-p", "slsk", "--features", "fixtures", "--test", "tui_snapshots"]
const RELEASE = ["build", "--locked", "--profile", "dist", "-p", "slsk", "-Z", "build-std=std", "-Z", "build-std-features="]

proc run_program(program: Str, arguments: List[Str]) -> Result[Unit, Error] {
  let status = process.run(process.command_argv(program, arguments))?
  exit status.shell_code()? unless status.ok
}

proc cargo(arguments: List[Str]) -> Result[Unit, Error] { run_program("cargo", ["cargo"] + arguments) }

# Cargo for a Linux target that links the Crabc libc pinned in crabc.lock.json.
proc crabc_cargo(target: Str, options: List[Str], arguments: List[Str]) -> Result[Unit, Error] {
  let entry = f"{env.get("XSH_MODULE_PATH")?}/crabc_cargo.xsh"
  let xsh = p"/proc/self/exe".readlink()?.display()
  let pins = ["--lock", "tasks/crabc.lock.json", "--target", target, "--cache", ".work/crabc"]
  run_program(xsh, ["xsh", entry, "--", "--"] + pins + options + ["--"] + arguments)
}

# The tests run on this machine, so a Linux target must have its architecture.
proc linux_release(target: Str) -> Result[Unit, Error] {
  let binary = f"target/{target}/dist/slsk"
  crabc_cargo(target, ["--binary", binary], RELEASE)?
  print fp"{binary}.crabc-link.json".read_text()?
  let std = ["-Z", "build-std=std"]
  crabc_cargo(target, [], ["test", "--locked", "--quiet"] + std)?
  crabc_cargo(target, [], SNAPSHOTS + std)?
  fp"{binary}".copy(to: fp"slsk-{target}-static", overwrite: true)?
}

cli main(task: Str, target: Str = "") {
  let scratch = fs.cwd()? / ".work/tmp"
  scratch.mkdir(parents: true)?
  env ({TMPDIR: scratch.display()}) {
    match task {
      "test" => {
        cargo(["test", "--locked", "--quiet"])?
        cargo(SNAPSHOTS)?
      }
      "release" if target.ends_with("-linux-musl") => linux_release(target)?
      "release" if target == "aarch64-apple-darwin" => {
        cargo(["clean", "-p", "slsk", "--profile", "dist", "--target", target])?
        env ({CARGO_TARGET_AARCH64_APPLE_DARWIN_RUSTFLAGS: "-Cpanic=abort"}) { cargo(RELEASE + ["--target", target])? }
      }
      "release" => { fail f"unsupported release target: {target}" }
      else => { fail f"unknown task: {task}" }
    }
  }
}
