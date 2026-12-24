# Cucumber Nim

A native Gherkin runner for compiled Nim step definitions.

- Library code: [`src/cucumber_nim.nim`](src/cucumber_nim.nim) and [`src/cucumber_nim/`](src/cucumber_nim) (`cli.nim`, `core.nim`, `gherkin.nim`, `runner.nim`, `tags.nim`)
- Examples: [`examples/calculator/`](examples/calculator) and [`examples/checkout/`](examples/checkout)
- Tests: [`tests/`](tests)
- Tasks & changes: [`Makefile`](Makefile) and [`CHANGELOG.md`](CHANGELOG.md)

```sh
make examples   # build and run examples (EXAMPLES=calculator|checkout, CUCUMBER_ARGS="...")
make test       # run test suite (or: nimble test)
make check      # format, lint, and compile (see Makefile for nph setup)
```
