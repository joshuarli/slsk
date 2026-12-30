HOST   := $(shell rustc -vV | awk '/^host:/ {print $$2}')
TARGET ?= $(subst -unknown-linux-gnu,-unknown-linux-musl,$(HOST))

.PHONY: build test check lint bench release

build:
	cargo build

test:
	bootstrap/buildlib-tasks tasks/build.xsh test

check:
	@mkdir -p .work/tmp
	TMPDIR="$(CURDIR)/.work/tmp" CARGO_BUILD_WARNINGS=deny cargo check --workspace --all-targets
	TMPDIR="$(CURDIR)/.work/tmp" cargo test --workspace --lib --tests

lint:
	CARGO_BUILD_WARNINGS=deny cargo check --workspace --all-targets

# The mixed-load stress workload needs a local soulfind; it is deliberately
# not part of make test or CI. Point SOULFIND_BIN at a server first.
bench:
	@mkdir -p .work/tmp
	TMPDIR="$(CURDIR)/.work/tmp" ./scripts/stress.sh

# Linux releases link the pinned Crabc libc, and their tests run against it.
release:
	bootstrap/buildlib-tasks tasks/build.xsh release --target $(TARGET)

.PHONY: clean
clean:
	@if test -L ./target || { test -e ./target && ! test -d ./target; }; then \
	  printf '%s\n' 'make clean: ./target must be a local build directory' >&2; exit 1; \
	fi
	rm -rf -- ./target
