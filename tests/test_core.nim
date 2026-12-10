import std/[tables, unittest]
import cucumber_nim/core

suite "Step registry":
  test "a fresh World connects hooks and steps with captures and a table":
    let registry = newStepRegistry()
    var totals: seq[int]
    registry.before(proc (world: var World) =
      doAssert "total" notin world
      world["total"] = %0)
    registry.whenStep(r"^I add (\d+) (\w+)$", proc (world: var World; args: JsonNode) =
      doAssert args == %*["2", "apples", [["item", "price"], ["apples", "3"]]]
      world["total"] = %(world["total"].getInt + 6))
    registry.after(proc (world: var World) = totals.add(world["total"].getInt))

    let matches = registry.matchSteps("I add 2 apples")
    doAssert matches.len == 1
    let definition = matches[0]
    let args = newJArray()
    for capture in definition["args"]:
      args.add(capture["val"])
    args.add(%*[["item", "price"], ["apples", "3"]])
    for _ in 1..2:
      registry.beginScenario()
      registry.invokeStep(definition["id"].getStr, args)
      registry.endScenario()
    check totals == @[6, 6]

  test "a failing hook stops its hook list but permits cleanup":
    let registry = newStepRegistry()
    var visited: seq[string]
    registry.before(proc (world: var World) =
      world["state"] = %"setup"
      raise newException(ValueError, "setup failed"))
    registry.before(proc (world: var World) = visited.add("later setup"))
    registry.after(proc (world: var World) =
      visited.add(world["state"].getStr)
      raise newException(IOError, "cleanup failed"))
    registry.after(proc (world: var World) = visited.add("later cleanup"))

    expect ValueError:
      registry.beginScenario()
    expect IOError:
      registry.endScenario()
    check visited == @["setup"]
