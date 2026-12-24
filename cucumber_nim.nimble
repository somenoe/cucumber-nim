version = "0.1.0"
author = "Cucumber Nim contributors"
description = "Native Gherkin runner for Nim step definitions"
license = "MIT"
srcDir = "src"

requires "nim >= 2.0.0"

task test, "Run native runner tests":
  for suite in ["fixture_copies", "core", "gherkin", "tags", "runner",
                "acceptance", "cli"]:
    exec "nim c -r --path:src tests/test_" & suite & ".nim"
