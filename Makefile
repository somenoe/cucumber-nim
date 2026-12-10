NIM ?= nim
NIMBLE ?= nimble
BUNDLE ?= ruby -S bundle
CALCULATOR := examples/calculator
ifeq ($(OS),Windows_NT)
EXE := .exe
endif
SERVER := $(CALCULATOR)/server$(EXE)
SERVER_SOURCES := $(CALCULATOR)/server.nim $(wildcard $(CALCULATOR)/features/step_definitions/*.nim) src/cucumber_nim.nim

.PHONY: test build serve cuke

test:
	$(NIMBLE) test

build: $(SERVER)

$(SERVER): $(SERVER_SOURCES) Makefile
	$(NIM) c --path:src --out:$@ $<

serve: build
	./$(SERVER)

cuke: build
	cd $(CALCULATOR) && $(BUNDLE) exec ruby run.rb $(CUCUMBER_ARGS)
