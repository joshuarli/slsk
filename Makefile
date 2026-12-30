NAME   := slsk
HOST   := $(shell rustc -vV | awk '/^host:/ {print $$2}')
TARGET ?= $(subst -unknown-linux-gnu,-unknown-linux-musl,$(HOST))

.PHONY: build test check lint bench release

build:
	cargo build

test:
	@mkdir -p .work/tmp
	TMPDIR="$(CURDIR)/.work/tmp" cargo test --quiet
	TMPDIR="$(CURDIR)/.work/tmp" cargo test -p slsk --features fixtures --test tui_snapshots --quiet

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
ifneq ($(findstring -linux-musl,$(TARGET)),)
	bootstrap/buildlib-tasks packaging/linux_release.xsh $(TARGET)
else
	cargo clean -p $(NAME) --profile dist --target $(TARGET)
	RUSTFLAGS="-Cpanic=abort" cargo build --profile dist -p $(NAME) \
	  -Z build-std=std \
	  -Z build-std-features= \
	  --target $(TARGET)
endif

.PHONY: clean
clean:
	@if test -L ./target || { test -e ./target && ! test -d ./target; }; then \
	  printf '%s\n' 'make clean: ./target must be a local build directory' >&2; exit 1; \
	fi
	rm -rf -- ./target
