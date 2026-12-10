import std/[strutils, tables]
import cucumber_nim

proc registerSteps*(server: WireServer) =
  server.before(proc (world: var World) =
    world["total"] = %0)

  server.given(r"^I enter (\d+)$", proc (world: var World; args: JsonNode) =
    world["total"] = %parseInt(args[0].getStr))

  server.whenStep(r"^I add (\d+)$", proc (world: var World; args: JsonNode) =
    world["total"] = %(world["total"].getInt + parseInt(args[0].getStr)))

  server.then(r"^the total is (\d+)$", proc (world: var World; args: JsonNode) =
    let expected = parseInt(args[0].getStr)
    let actual = world["total"].getInt
    doAssert actual == expected, "Expected " & $expected & ", got " & $actual)
