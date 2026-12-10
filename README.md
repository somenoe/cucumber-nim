# Cucumber Nim

A TCP server for the Cucumber Wire protocol. Cucumber Ruby reads Gherkin and reports results; compiled Nim callbacks execute the steps.

## Run the calculator example

Install Nim 2.0+ with a C compiler, Ruby and Bundler, and the PCRE 8 runtime used by `std/nre` (for example, `pcre64.dll` on 64-bit Windows or `libpcre.so.3` on Debian). Keep the DLL on `PATH` on Windows.

Install the calculator's Ruby dependencies once with `bundle install` from `examples/calculator`. Then, from the repository root:

```sh
make cuke
```

This builds and starts the Nim server, waits for it to listen, runs Cucumber, and stops the server even if Cucumber fails. Pass extra Cucumber arguments with `CUCUMBER_ARGS`, for example `make cuke CUCUMBER_ARGS="--format progress"`.

For manual debugging, `make build` compiles the server and `make serve` builds and starts it. In another terminal, run `bundle exec cucumber` from `examples/calculator`.

The [calculator features](examples/calculator/features) cover the English Gherkin keywords and aliases, feature and rule backgrounds, outlines with tagged example sets, data tables, both doc-string delimiters, and a French dialect example. Run `make cuke CUCUMBER_ARGS="--tags @batch"` to select only the batch-addition scenarios.

`features/support/wire.rb` loads the Wire adapter. The `.wire` file points it to `127.0.0.1:9666`, the default for `serve()`. Pass `host` or `port` to `serve()` to change the endpoint and update the `.wire` file. Wire has no authentication; keep the listener on loopback for local testing.

## Run the checkout example

The [checkout example](examples/checkout) specifies an online store's delivery policy in customer terms: standard shipping is free at $50, express shipping still costs extra, and store pickup is free. The [feature](examples/checkout/features/delivery.feature) exercises the threshold and how it affects the payable total; the shipping policy lives in [checkout.nim](examples/checkout/checkout.nim), separate from the Wire steps.

Run `bundle install` once in `examples/checkout`, then run `make cuke-checkout` from the repository root. The checkout server uses port `9667`. `CUCUMBER_ARGS` works for this target too.

## Write steps

Import `cucumber_nim`, create a `newWireServer()`, and register callbacks with `given`, `whenStep` (`when` is reserved in Nim), and `then`. Each callback receives a mutable `World` and a JSON array containing the captures and any doc string or table sent by Cucumber. Use `before` and `after` for scenario hooks. `begin_scenario` clears `World` before running setup hooks. Call `pending("reason")` to mark a step pending, or raise an exception to fail it. The [calculator step definitions](examples/calculator/features/step_definitions/steps.nim) live beside the `.wire` file; `server.nim` imports and registers them.

Patterns are PCRE regular expressions, not Lua patterns: use `r"(\d+)"` instead of `"(%d+)"`. Matching searches the step text unless the pattern is anchored; every matching definition is returned so Cucumber can detect ambiguity. Capture offsets count Unicode characters from zero. Only participating groups are sent; use alternatives in separate step patterns if a callback requires a fixed argument layout.

## Upstream design

Ported from [cucumber/cucumber-lua at `53002bd`](https://github.com/cucumber/cucumber-lua/tree/53002bd5105a1b5779e553dce71dcc692878deff). The upstream server registers step patterns and hooks, resets `World` per scenario, and exchanges newline-delimited JSON with Cucumber. This port preserves that split and the five wire operations: `step_matches`, `invoke`, `begin_scenario`, `end_scenario`, and `snippet_text`. Unlike Lua, Nim definitions are compiled: after changing a callback, rebuild and restart the server. This is a Wire adapter, not a standalone Gherkin runner.

Run the protocol tests with `make test` (or `nimble test`).
