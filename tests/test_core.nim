import std/[strutils, tables, unittest]
import cucumber_nim/core

suite "Step registry":
        test "a fresh World connects hooks and steps with captures and a table":
                let registry = newStepRegistry()
                var totals: seq[int]
                registry.before(
                        proc(world: var World) =
                                doAssert "total" notin world
                                world["total"] = %0
                )
                registry.whenStep(
                        r"^I add (\d+) (\w+)$",
                        proc(world: var World, args: JsonNode) =
                                doAssert args ==
                                        %*[
                                                "2",
                                                "apples",
                                                [["item", "price"], ["apples", "3"]],
                                        ]
                                world["total"] = %(world["total"].getInt + 6),
                )
                registry.after(
                        proc(world: var World) =
                                totals.add(world["total"].getInt)
                )

                let matches = registry.matchSteps("I add 2 apples")
                doAssert matches.len == 1
                let definition = matches[0]
                let args = newJArray()
                for capture in definition["args"]:
                        args.add(capture["val"])
                args.add(%*[["item", "price"], ["apples", "3"]])
                for _ in 1 .. 2:
                        registry.beginScenario()
                        registry.invokeStep(definition["id"].getStr, args)
                        registry.endScenario()
                check totals == @[6, 6]

        test "a failing before hook stops setup while after runs all cleanup hooks":
                let registry = newStepRegistry()
                var visited: seq[string]
                registry.before(
                        proc(world: var World) =
                                world["state"] = %"setup"
                                raise newException(ValueError, "setup failed")
                )
                registry.before(
                        proc(world: var World) =
                                visited.add("later setup")
                )
                registry.after(
                        proc(world: var World) =
                                visited.add(world["state"].getStr)
                                raise newException(IOError, "cleanup failed")
                )
                registry.after(
                        proc(world: var World) =
                                visited.add("later cleanup")
                )

                expect ValueError:
                        registry.beginScenario()
                expect IOError:
                        registry.endScenario()
                check visited == @["setup", "later cleanup"]

        test "undefined, literal, and overlapping definitions":
                let registry = newStepRegistry()
                let noop: Step = proc(world: var World, args: JsonNode) =
                        discard
                registry.given("I have toast", noop)
                registry.then("^I have toast$", noop)
                check registry.matchSteps("I am lost") == %*[]
                let matches = registry.matchSteps("I have toast")
                check matches.len == 2
                for index, pattern in ["I have toast", "^I have toast$"]:
                        let definition = matches[index]
                        check definition["id"] == %pattern
                        check definition["regexp"] == %pattern
                        check definition["args"] == %*[]
                        let source = definition["source"].getStr
                        check source.startsWith("test_core.nim:")
                        check parseInt(source.split(':')[^1]) > 0
                check matches[0]["source"] != matches[1]["source"]

        test "duplicate identical patterns are both returned with distinct sources":
                let registry = newStepRegistry()
                let noop: Step = proc(world: var World, args: JsonNode) =
                        discard
                registry.given("^same pattern$", noop)
                registry.given("^same pattern$", noop)
                let matches = registry.matchSteps("same pattern")
                check matches.len == 2
                check matches[0]["id"] == %"^same pattern$"
                check matches[1]["id"] == %"^same pattern$"
                check matches[0]["regexp"] == %"^same pattern$"
                check matches[1]["regexp"] == %"^same pattern$"
                check matches[0]["source"] != matches[1]["source"]

        test "captures carry character offsets in group order":
                let registry = newStepRegistry()
                let pattern = r"café (\d+)(?: (optional))? by (\d+)"
                registry.given(
                        pattern,
                        proc(world: var World, args: JsonNode) =
                                discard,
                )
                check registry.matchSteps("café 12 by 12")[0]["args"] ==
                        %*[{"val": "12", "pos": 5}, {"val": "12", "pos": 11}]

        test "pending raises PendingStep and unknown steps raise ValueError":
                let registry = newStepRegistry()
                registry.given(
                        "pending",
                        proc(world: var World, args: JsonNode) =
                                pending("coming soon"),
                )
                try:
                        registry.invokeStep("pending", newJArray())
                        fail()
                except PendingStep as error:
                        check error.msg == "coming soon"
                expect ValueError:
                        registry.invokeStep("missing", newJArray())
