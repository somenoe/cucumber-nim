NIM ?= nim
NIMBLE ?= nimble
BUNDLE ?= ruby -S bundle
ACT ?= act
CALCULATOR := examples/calculator
CHECKOUT := examples/checkout
ifeq ($(OS),Windows_NT)
EXE := .exe
endif
CALCULATOR_SERVER := $(CALCULATOR)/server$(EXE)
CHECKOUT_SERVER := $(CHECKOUT)/server$(EXE)
CALCULATOR_NATIVE := $(CALCULATOR)/native$(EXE)
CHECKOUT_NATIVE := $(CHECKOUT)/native$(EXE)
NATIVE_MODULES := $(wildcard src/cucumber_nim/*.nim) src/cucumber_nim.nim

.PHONY: test build serve cuke cuke-checkout cuke-wire cuke-checkout-wire ci

test:
	$(NIMBLE) test

build: $(CALCULATOR_SERVER)

.SECONDEXPANSION:
$(CALCULATOR_SERVER) $(CHECKOUT_SERVER): %/server$(EXE): $$*/server.nim $$(wildcard $$*/*.nim $$*/features/step_definitions/*.nim) src/cucumber_nim.nim src/cucumber_nim/core.nim Makefile
	$(NIM) c --path:src --out:$@ $<

$(CALCULATOR_NATIVE) $(CHECKOUT_NATIVE): %/native$(EXE): $$*/native.nim $$(wildcard $$*/*.nim $$*/features/step_definitions/*.nim) $(NATIVE_MODULES) Makefile
	$(NIM) c --path:src --out:$@ $<

serve: build
	./$(CALCULATOR_SERVER)

cuke: $(CALCULATOR_NATIVE)
	./$(CALCULATOR_NATIVE) $(CUCUMBER_ARGS)

cuke-checkout: $(CHECKOUT_NATIVE)
	./$(CHECKOUT_NATIVE) $(CUCUMBER_ARGS)

cuke-wire: build
	cd $(CALCULATOR) && $(BUNDLE) exec ruby ../run.rb $(CUCUMBER_ARGS)

cuke-checkout-wire: $(CHECKOUT_SERVER)
	cd $(CHECKOUT) && $(BUNDLE) exec ruby ../run.rb $(CUCUMBER_ARGS)

ci:
	$(ACT) -j test --reuse --pull=false -P ubuntu-24.04=catthehacker/ubuntu:act-24.04
