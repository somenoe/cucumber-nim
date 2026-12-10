version = "0.1.0"
author = "Cucumber Nim contributors"
description = "Native Gherkin runner and Cucumber Wire adapter for Nim step definitions"
license = "MIT"
srcDir = "src"

requires "nim >= 2.0.0"

task test, "Run native runner and Wire tests":
  for suite in ["wire", "fixture_copies", "core", "gherkin", "tags", "runner",
                "acceptance", "cli"]:
    exec "nim c -r --path:src tests/test_" & suite & ".nim"
