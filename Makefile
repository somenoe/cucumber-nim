NIM ?= nim
NIMBLE ?= nimble
NPH ?= nph
NPH_REPO ?= https://github.com/somenoe/nph-indent
ACT ?= act
EXAMPLES ?= calculator checkout
ifeq ($(OS),Windows_NT)
EXE := .exe
endif
EXAMPLE_NATIVES := $(foreach ex,$(EXAMPLES),examples/$(ex)/native$(EXE))
NATIVE_MODULES := $(wildcard src/cucumber_nim/*.nim) src/cucumber_nim.nim
NIM_FILES := $(shell find src tests examples -type f -name '*.nim' -print)
TEST_SOURCES := $(sort $(wildcard tests/test_*.nim))
LINT_TARGETS := src/cucumber_nim.nim $(TEST_SOURCES) $(foreach ex,$(EXAMPLES),examples/$(ex)/native.nim)

.PHONY: check-nph install-nph format lint compile check test examples ci
.SILENT: check-nph format lint compile check $(EXAMPLE_NATIVES)

install-nph:
	$(NIMBLE) install_nph

check-nph:
	@command -v $(NPH) >/dev/null 2>&1 || { \
		echo "error: $(NPH) not found. Install it with: make install-nph (or nimble install -y $(NPH_REPO))" >&2; \
		exit 1; \
	}
	@$(NPH) --help 2>&1 | grep -q -- '--indent-width' || { \
		echo "error: $(NPH) does not support --indent-width (original nph detected). Install the fork with: make install-nph (or nimble install -y $(NPH_REPO))" >&2; \
		exit 1; \
	}

format: check-nph
	$(NPH) --indent-width:8 $(NIM_FILES)

lint: check-nph
	$(NPH) --indent-width:8 --check $(NIM_FILES)
	@for f in $(LINT_TARGETS); do \
		$(NIM) check --verbosity:0 --checks:on --styleCheck:error --path:src $$f || exit $$?; \
	done

compile: $(EXAMPLE_NATIVES)
	@for f in $(TEST_SOURCES); do \
		$(NIM) c --verbosity:0 --path:src $$f || exit $$?; \
	done

check: format lint compile

test:
	$(NIMBLE) test

.SECONDEXPANSION:
$(EXAMPLE_NATIVES): %/native$(EXE): $$*/native.nim $$(wildcard $$*/*.nim $$*/features/step_definitions/*.nim) $(NATIVE_MODULES) Makefile
	$(NIM) c --verbosity:0 --path:src --out:$@ $<

examples: $(EXAMPLE_NATIVES)
	@for ex in $(EXAMPLES); do \
		./examples/$$ex/native$(EXE) $(CUCUMBER_ARGS) || exit $$?; \
	done

ci:
	$(ACT) -j test --reuse --pull=false -P ubuntu-24.04=catthehacker/ubuntu:act-24.04
