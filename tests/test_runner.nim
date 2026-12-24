import std/[strutils, tables, unittest]
import cucumber_nim/[core, gherkin, runner]

proc statuses(item: ScenarioResult): seq[RunStatus] =
        for step in item.steps:
                result.add(step.status)

suite "native scenario execution":
        test "callbacks receive participating captures in group order before either attachment":
                let registry = newStepRegistry()
                var received: seq[JsonNode]
                registry.given(
                        r"^café ([^ ]+)(?: (optional))? by (\d+)$",
                        proc(world: var World, args: JsonNode) =
                                received.add(args),
                )
                let cases = parseFeature(
                        """
Feature: Argument order
  Scenario: Same definition with two attachments
    When café été by 12
      | drink  | amount |
      | café   | 12     |
    Then café crème optional by 34
      ```text/plain
      reçu
      deux lignes
      ```
""",
                        "arguments.feature",
                )

                let results = registry.runScenarios(cases)
                require results.len == 1
                check results[0].status == RunStatus.passed
                check results[0].statuses == @[RunStatus.passed, RunStatus.passed]
                check received ==
                        @[
                                %*[
                                        "été",
                                        "12",
                                        [["drink", "amount"], ["café", "12"]],
                                ],
                                %*["crème", "optional", "34", "reçu\ndeux lignes"],
                        ]

        test "mutating a background table cannot change another scenario or a rerun":
                let registry = newStepRegistry()
                registry.given(
                        "^I unpack a box$",
                        proc(world: var World, args: JsonNode) =
                                let row = args[0][1]
                                doAssert row == %*["sealed"],
                                        "the box must start sealed"
                                row.add(%"opened"),
                )
                let cases = parseFeature(
                        """
Feature: Reusable attachments
  Background:
    Given I unpack a box
      | status |
      | sealed |
  Scenario: First box
  Scenario: Second box
""",
                        "attachments.feature",
                )

                for _ in 1 .. 2:
                        let results = registry.runScenarios(cases)
                        require results.len == 2
                        for item in results:
                                check (item.status, item.message) ==
                                        (RunStatus.passed, "")

        test "setup precedes the background, cleanup always runs, and each row has a fresh World":
                let registry = newStepRegistry()
                var started = 0
                var cleaned: seq[string]
                registry.before(
                        proc(world: var World) =
                                inc started
                                doAssert "state" notin world,
                                        "previous scenario's World leaked"
                                world["state"] = %"setup"
                                if started == 1:
                                        raise newException(ValueError, "setup failed")
                )
                registry.given(
                        "^the background runs$",
                        proc(world: var World, args: JsonNode) =
                                doAssert world["state"].getStr == "setup"
                                world["state"] = %"background",
                )
                registry.then(
                        r"^the (\w+) row runs$",
                        proc(world: var World, args: JsonNode) =
                                doAssert world["state"].getStr == "background"
                                world["state"] = args[0],
                )
                registry.after(
                        proc(world: var World) =
                                cleaned.add(world["state"].getStr)
                                if started < 3:
                                        raise newException(IOError, "cleanup failed")
                )
                let cases = parseFeature(
                        """
Feature: Hook lifecycle
  Background:
    Given the background runs
  @rows
  Scenario Outline: Run <row>
    Then the <row> row runs
    Examples:
      | row    |
      | first  |
      | second |
      | third  |
""",
                        "hooks.feature",
                )

                let results = registry.runScenarios(cases)
                require results.len == 3
                check results[0].name == "Run first"
                check results[0].tags == @["@rows"]
                check results[0].location ==
                        SourceLocation(path: "hooks.feature", line: 9, column: 7)
                check results[0].status == RunStatus.failed
                check results[0].statuses == @[RunStatus.skipped, RunStatus.skipped]
                check results[0].steps[0].text == "the background runs"
                check results[0].steps[0].location ==
                        SourceLocation(path: "hooks.feature", line: 3, column: 5)
                check results[0].steps[1].text == "the first row runs"
                check "setup failed" in results[0].message
                check "cleanup failed" in results[0].message
                check results[1].status == RunStatus.failed
                check results[1].statuses == @[RunStatus.passed, RunStatus.passed]
                check "cleanup failed" in results[1].message
                check results[2].status == RunStatus.passed
                check results[2].statuses == @[RunStatus.passed, RunStatus.passed]
                check cleaned == @["setup", "second", "third"]

        test "nonpassing steps skip the rest, ambiguity invokes neither match, and later cases continue":
                let registry = newStepRegistry()
                var ambiguousCalls, laterCalls, cleanups: int
                let overlap: Step = proc(world: var World, args: JsonNode) =
                        inc ambiguousCalls
                registry.given("matches twice", overlap)
                registry.then("^matches twice$", overlap)
                registry.given(
                        "^comes later$",
                        proc(world: var World, args: JsonNode) =
                                core.pending("not ready"),
                )
                registry.given(
                        "^throws an error$",
                        proc(world: var World, args: JsonNode) =
                                raise newException(ValueError, "bad value"),
                )
                registry.given(
                        "^fails an assertion$",
                        proc(world: var World, args: JsonNode) =
                                doAssert false, "a checked requirement"
                        ,
                )
                registry.then(
                        "^a later step$",
                        proc(world: var World, args: JsonNode) =
                                inc laterCalls
                        ,
                )
                registry.after(
                        proc(world: var World) =
                                inc cleanups
                )
                let cases = parseFeature(
                        """
Feature: Step outcomes
  Scenario Outline: Stop after <problem>
    Given <problem>
    Then a later step
    Examples:
      | problem            |
      | comes later        |
      | has no definition  |
      | matches twice      |
      | throws an error    |
      | fails an assertion |
  Scenario: Carry on
    Then a later step
""",
                        "outcomes.feature",
                )

                let results = registry.runScenarios(cases)
                require results.len == 6
                let expected = [
                        (RunStatus.pending, "not ready"),
                        (RunStatus.undefined, "No matching step definition"),
                        (RunStatus.ambiguous, "^matches twice$"),
                        (RunStatus.failed, "bad value"),
                        (RunStatus.failed, "a checked requirement"),
                ]
                for i, expectation in expected:
                        let (status, message) = expectation
                        check results[i].status == status
                        check results[i].statuses == @[status, RunStatus.skipped]
                        check message in results[i].steps[0].message
                        check message in results[i].message
                check "\n  matches twice at " in results[2].steps[0].message
                check results[5].status == RunStatus.passed
                check results[5].statuses == @[RunStatus.passed]
                check ambiguousCalls == 0
                check laterCalls == 1
                check cleanups == 6

        test "cleanup failure overrides pending status without replacing the step outcome":
                let registry = newStepRegistry()
                registry.given(
                        "^unfinished work$",
                        proc(world: var World, args: JsonNode) =
                                core.pending("step not implemented"),
                )
                registry.after(
                        proc(world: var World) =
                                raise newException(IOError, "could not clean up")
                )
                let cases = parseFeature(
                        "Feature: Mixed outcomes\nScenario: Pending\n  Given unfinished work\n",
                        "cleanup.feature",
                )

                let results = registry.runScenarios(cases)
                require results.len == 1
                check results[0].status == RunStatus.failed
                check results[0].statuses == @[RunStatus.pending]
                check "step not implemented" in results[0].message
                check "could not clean up" in results[0].message

        test "fatal defects escape the runner after cleanup":
                let registry = newStepRegistry()
                var cleanups: int
                registry.given(
                        "^a broken invariant$",
                        proc(world: var World, args: JsonNode) =
                                raise newException(IndexDefect, "invalid index"),
                )
                registry.after(
                        proc(world: var World) =
                                inc cleanups
                )
                let cases = parseFeature(
                        "Feature: Defects\nScenario: Fatal error\n  Given a broken invariant\n",
                        "defects.feature",
                )

                expect IndexDefect:
                        discard registry.runScenarios(cases)
                check cleanups == 1

        test "filters are validated on empty inputs and never start excluded scenarios":
                let registry = newStepRegistry()
                var hooks: int
                registry.before(
                        proc(world: var World) =
                                inc hooks
                )
                registry.after(
                        proc(world: var World) =
                                inc hooks
                )
                let cases = parseFeature(
                        "Feature: Tags\n@chosen\nScenario: Only case\n", "tags.feature"
                )

                expect ValueError:
                        discard registry.runScenarios([], "@chosen or")
                expect ValueError:
                        discard registry.runScenarios(cases, "@chosen or")
                check registry.runScenarios(cases, "not @chosen").len == 0
                check hooks == 0

        test "duplicate identical patterns are reported as ambiguous without invoking either callback":
                let registry = newStepRegistry()
                var calls = 0
                registry.given(
                        "^duplicate step$",
                        proc(world: var World, args: JsonNode) =
                                inc calls
                        ,
                )
                registry.given(
                        "^duplicate step$",
                        proc(world: var World, args: JsonNode) =
                                inc calls
                        ,
                )
                let cases = parseFeature(
                        """
Feature: Duplicate patterns
  Scenario: Same regex registered twice
    Given duplicate step
""",
                        "duplicate.feature",
                )

                let results = registry.runScenarios(cases)
                require results.len == 1
                check results[0].status == RunStatus.ambiguous
                check results[0].statuses == @[RunStatus.ambiguous]
                check calls == 0
                check "^duplicate step$" in results[0].steps[0].message

        test "multiple after hooks all execute even when the first fails":
                let registry = newStepRegistry()
                var visited: seq[string]
                registry.given(
                        "^a step$",
                        proc(world: var World, args: JsonNode) =
                                visited.add("step"),
                )
                registry.after(
                        proc(world: var World) =
                                visited.add("first cleanup")
                                raise newException(IOError, "first cleanup failed")
                )
                registry.after(
                        proc(world: var World) =
                                visited.add("second cleanup")
                )
                let cases = parseFeature(
                        """
Feature: Cleanup
  Scenario: Multiple after hooks
    Given a step
""",
                        "after_hooks.feature",
                )

                let results = registry.runScenarios(cases)
                require results.len == 1
                check results[0].status == RunStatus.failed
                check "first cleanup failed" in results[0].message
                check visited == @["step", "first cleanup", "second cleanup"]
