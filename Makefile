NIM ?= nim
NIMBLE ?= nimble
ACT ?= act
CALCULATOR := examples/calculator
CHECKOUT := examples/checkout
ifeq ($(OS),Windows_NT)
EXE := .exe
endif
CALCULATOR_NATIVE := $(CALCULATOR)/native$(EXE)
CHECKOUT_NATIVE := $(CHECKOUT)/native$(EXE)
NATIVE_MODULES := $(wildcard src/cucumber_nim/*.nim) src/cucumber_nim.nim

.PHONY: test cuke cuke-checkout ci

test:
	$(NIMBLE) test

.SECONDEXPANSION:
$(CALCULATOR_NATIVE) $(CHECKOUT_NATIVE): %/native$(EXE): $$*/native.nim $$(wildcard $$*/*.nim $$*/features/step_definitions/*.nim) $(NATIVE_MODULES) Makefile
	$(NIM) c --path:src --out:$@ $<

cuke: $(CALCULATOR_NATIVE)
	./$(CALCULATOR_NATIVE) $(CUCUMBER_ARGS)

cuke-checkout: $(CHECKOUT_NATIVE)
	./$(CHECKOUT_NATIVE) $(CUCUMBER_ARGS)

ci:
	$(ACT) -j test --reuse --pull=false -P ubuntu-24.04=catthehacker/ubuntu:act-24.04
