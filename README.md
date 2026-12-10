# Cucumber Nim

A native English and French Gherkin runner for compiled Nim step definitions. A TCP adapter also supports Cucumber Ruby over the Wire protocol.

## Run the calculator example

Install Nim 2.0+ with a C compiler and the PCRE 8 runtime used by `std/nre` (for example, `pcre64.dll` on 64-bit Windows or `libpcre.so.3` on Debian). Keep the DLL on `PATH` on Windows. From the repository root:

```sh
make cuke
```

This builds and runs the native calculator executable without Ruby or a server. Pass feature files, directories, or options through `CUCUMBER_ARGS`. The native runner supports `--tags <expression>`, `--format progress` (the default), and `--help`. It exits 0 when all selected scenarios pass or none are selected, 1 for nonpassing scenarios, and 2 for input errors.

The [calculator features](examples/calculator/features) cover the English Gherkin keywords and aliases, feature and rule backgrounds, outlines with tagged example sets, data tables, both doc-string delimiters, and a French dialect example. Run `make cuke CUCUMBER_ARGS="--tags @batch"` to select only the batch-addition scenarios.

## Run the checkout example

The [checkout example](examples/checkout) specifies an online store's delivery policy in customer terms: standard shipping is free at $50, express shipping still costs extra, and store pickup is free. The [feature](examples/checkout/features/delivery.feature) exercises the threshold and how it affects the payable total; the shipping policy lives in [checkout.nim](examples/checkout/checkout.nim), separate from the step definitions.

Run `make cuke-checkout` from the repository root. `CUCUMBER_ARGS` works for this target too.

## Run with Cucumber Ruby over Wire

Install Ruby and Bundler, then run `bundle install` in each example directory you want to run. From the repository root, use `make cuke-wire` or `make cuke-checkout-wire`. These targets start the Wire server, run Cucumber Ruby with `CUCUMBER_ARGS`, and stop the server.

For manual debugging, `make build` compiles the calculator server and `make serve` starts it. In another terminal, run `bundle exec cucumber` from `examples/calculator`.

The `.wire` files point to loopback on port `9666` for calculator and `9667` for checkout. Pass `host` or `port` to `serve()` and update the `.wire` file to change the endpoint. Wire has no authentication; keep the listener on loopback for local testing.

## Write steps

Import `cucumber_nim`, create a `newStepRegistry()` for native execution (with `runCli` from `cucumber_nim/cli`) or a `newWireServer()` for Wire, and register callbacks with `given`, `whenStep` (`when` is reserved in Nim), and `then`. Each callback receives a mutable `World` and a JSON array containing the captures followed by any doc string or table. Use `before` and `after` for scenario hooks. Each scenario starts with a fresh `World`. Call `pending("reason")` to mark a step pending, or raise an exception to fail it. The [calculator step definitions](examples/calculator/features/step_definitions/steps.nim) are shared by `native.nim` and `server.nim`.

Patterns are PCRE regular expressions, not Lua patterns: use `r"(\d+)"` instead of `"(%d+)"`. Matching searches the step text unless the pattern is anchored; every matching definition is returned so Cucumber can detect ambiguity. Capture offsets count Unicode characters from zero. Only participating groups are sent; use alternatives in separate step patterns if a callback requires a fixed argument layout.

## Upstream design

The Wire adapter was ported from [cucumber/cucumber-lua at `53002bd`](https://github.com/cucumber/cucumber-lua/tree/53002bd5105a1b5779e553dce71dcc692878deff). It preserves the five Wire operations: `step_matches`, `invoke`, `begin_scenario`, `end_scenario`, and `snippet_text`. Nim definitions are compiled: after changing a callback, rebuild the executable.

Run the native and Wire protocol tests with `make test` (or `nimble test`). Neither requires Ruby.
