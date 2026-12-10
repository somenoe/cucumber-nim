NIM ?= nim
NIMBLE ?= nimble
BUNDLE ?= ruby -S bundle
CALCULATOR := examples/calculator
CHECKOUT := examples/checkout
ifeq ($(OS),Windows_NT)
EXE := .exe
endif
CALCULATOR_SERVER := $(CALCULATOR)/server$(EXE)
CHECKOUT_SERVER := $(CHECKOUT)/server$(EXE)

.PHONY: test build serve cuke cuke-checkout

test:
	$(NIMBLE) test

build: $(CALCULATOR_SERVER)

.SECONDEXPANSION:
$(CALCULATOR_SERVER) $(CHECKOUT_SERVER): %/server$(EXE): $$*/server.nim $$(wildcard $$*/*.nim $$*/features/step_definitions/*.nim) src/cucumber_nim.nim src/cucumber_nim/core.nim Makefile
	$(NIM) c --path:src --out:$@ $<

serve: build
	./$(CALCULATOR_SERVER)

cuke: build
	cd $(CALCULATOR) && $(BUNDLE) exec ruby ../run.rb $(CUCUMBER_ARGS)

cuke-checkout: $(CHECKOUT_SERVER)
	cd $(CHECKOUT) && $(BUNDLE) exec ruby ../run.rb $(CUCUMBER_ARGS)
