NIM ?= nim
NIMBLE ?= nimble
ACT ?= act
EXAMPLES ?= calculator checkout
ifeq ($(OS),Windows_NT)
EXE := .exe
endif
EXAMPLE_NATIVES := $(foreach ex,$(EXAMPLES),examples/$(ex)/native$(EXE))
NATIVE_MODULES := $(wildcard src/cucumber_nim/*.nim) src/cucumber_nim.nim

.PHONY: test examples ci

test:
	$(NIMBLE) test

.SECONDEXPANSION:
$(EXAMPLE_NATIVES): %/native$(EXE): $$*/native.nim $$(wildcard $$*/*.nim $$*/features/step_definitions/*.nim) $(NATIVE_MODULES) Makefile
	$(NIM) c --path:src --out:$@ $<

examples: $(EXAMPLE_NATIVES)
	@for ex in $(EXAMPLES); do \
		./examples/$$ex/native$(EXE) $(CUCUMBER_ARGS) || exit $$?; \
	done

ci:
	$(ACT) -j test --reuse --pull=false -P ubuntu-24.04=catthehacker/ubuntu:act-24.04
