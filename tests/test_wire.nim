import std/[strutils, tables, unittest]
import cucumber_nim

proc matches(server: WireServer; text: string): JsonNode =
  server.respond(%*["step_matches", {"name_to_match": text}])

proc invoke(server: WireServer; id: string; args = newJArray()): JsonNode =
  server.respond(%*["invoke", {"id": id, "args": args}])

suite "Cucumber Wire":
  var server: WireServer
  setup:
    server = newWireServer()

  test "undefined, literal, and overlapping definitions":
    let noop: Step = proc (world: var World; args: JsonNode) = discard
    server.given("I have toast", noop)
    server.then("^I have toast$", noop)
    check server.matches("I am lost") == %*["success", []]
    let response = server.matches("I have toast")
    check response[0] == %"success"
    check response[1].len == 2
    for index, pattern in ["I have toast", "^I have toast$"]:
      let definition = response[1][index]
      check definition["id"] == %pattern
      check definition["regexp"] == %pattern
      check definition["args"] == %*[]
      let source = definition["source"].getStr
      check source.startsWith("test_wire.nim:")
      check parseInt(source.split(':')[^1]) > 0
    check response[1][0]["source"] != response[1][1]["source"]

  test "captures carry character offsets in group order":
    let pattern = r"café (\d+)(?: (optional))? by (\d+)"
    server.given(pattern, proc (world: var World; args: JsonNode) = discard)
    check server.matches("café 12 by 12")[1][0]["args"] ==
      %*[{"val": "12", "pos": 5}, {"val": "12", "pos": 11}]

  test "hooks share scenario state and each scenario starts clean":
    server.before(proc (world: var World) =
      doAssert "log" notin world
      world["log"] = %"a")
    server.before(proc (world: var World) = world["log"] = %(world["log"].getStr & "b"))
    server.whenStep("append", proc (world: var World; args: JsonNode) =
      world["log"] = %(world["log"].getStr & args[0].getStr)
      doAssert args[1] == %*[["header"], ["value"]])
    server.after(proc (world: var World) = world["log"] = %(world["log"].getStr & "d"))
    server.after(proc (world: var World) = doAssert world["log"].getStr == "abcd")
    for scenario in 1..2:
      check server.respond(%*["begin_scenario"]) == %*["success"]
      check server.invoke("append", %*["c", [["header"], ["value"]]]) == %*["success"]
      check server.respond(%*["end_scenario"]) == %*["success"]

  test "pending and failures remain distinct and do not poison later calls":
    server.given("pending", proc (world: var World; args: JsonNode) = pending("coming soon"))
    server.then("fail", proc (world: var World; args: JsonNode) =
      raise newException(ValueError, args[0].getStr))
    server.then("pass", proc (world: var World; args: JsonNode) = discard)
    check server.invoke("pending") == %*["pending", "coming soon"]
    check server.invoke("fail", %*["bang {}"]) ==
      %*["fail", {"message": "bang {}", "exception": "ValueError"}]
    check server.invoke("missing")[0] == %"fail"
    check server.invoke("pass") == %*["success"]

  test "hook failures fail the scenario":
    server.before(proc (world: var World) = raise newException(ValueError, "setup failed"))
    server.after(proc (world: var World) = raise newException(IOError, "cleanup failed"))
    check server.respond(%*["begin_scenario"])[1]["message"] == %"setup failed"
    check server.respond(%*["end_scenario"])[1]["message"] == %"cleanup failed"

  test "snippets escape text as a literal Nim regex and use valid keywords":
    let response = server.respond(%*["snippet_text", {"step_keyword": "When ",
      "step_name": "I say \"hi\" (again)?"}])
    check response == %*["success", "server.whenStep(\"^I say \\\"hi\\\" \\\\(again\\\\)\\\\?$\", proc (world: var World; args: JsonNode) =\n  pending())"]

  test "bad request shape and argument types fail without stopping dispatch":
    check server.respond(%*[])[0] == %"fail"
    check server.respond(%*["invoke", {"id": "step", "args": "not an array"}])[0] == %"fail"
    check server.matches("missing") == %*["success", []]
