version = "0.1.0"
author = "Cucumber Nim contributors"
description = "Cucumber Wire server for Nim step definitions"
license = "MIT"
srcDir = "src"

requires "nim >= 2.0.0"

task test, "Run the Wire protocol unit tests":
  exec "nim c -r --path:src tests/test_wire.nim"
