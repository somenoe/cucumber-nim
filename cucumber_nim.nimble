version = "0.2.0"
author = "Cucumber Nim contributors"
description = "Native Gherkin runner for Nim step definitions"
license = "MIT"
srcDir = "src"

requires "nim >= 2.0.0"

task test, "Run native runner tests":
  for suite in ["fixture_copies", "core", "gherkin", "tags", "runner",
                "acceptance", "cli"]:
    exec "nim c -r --path:src tests/test_" & suite & ".nim"

task install_nph, "Install the nph-indent formatter fork":
  exec "nimble install -y https://github.com/somenoe/nph-indent"
