import std/[os, strutils, syncio, tempfiles, unittest]
import cucumber_nim/[cli, core]

type CliResult = tuple[code: int, output, errors: string]

const zeroSummary =
        "\n0 scenarios (0 passed, 0 failed, 0 pending, 0 undefined, 0 ambiguous)\n"

proc invoke(
        registry: StepRegistry, args: seq[string], defaultPath, scratch: string
): CliResult =
        let (output, _) = createTempFile("out-", "", scratch)
        defer:
                output.close()
        let (errors, _) = createTempFile("err-", "", scratch)
        defer:
                errors.close()
        result.code = runCli(registry, args, defaultPath, output, errors)
        output.setFilePos(0)
        errors.setFilePos(0)
        result.output = output.readAll().replace("\r\n", "\n")
        result.errors = errors.readAll().replace("\r\n", "\n")

proc writeScenario(path, name: string) =
        writeFile(
                path,
                "Feature: Discovery\n  Scenario: " & name & "\n    Given visit " & name &
                        "\n",
        )

suite "native CLI":
        test "help skips discovery and prints usage on stdout":
                let scratch = createTempDir("cucumber-cli-", "")
                defer:
                        removeDir(scratch)
                let missing = scratch / "does-not-exist"
                let run = invoke(
                        newStepRegistry(), @[missing, "--help"], missing, scratch
                )
                check run.code == 0
                check run.output.startsWith("Usage:")
                check "--tags <expression>" in run.output
                check "--format progress" in run.output
                check run.errors == ""

        test "the default feature path is used when there are no positional inputs":
                let scratch = createTempDir("cucumber-cli-", "")
                defer:
                        removeDir(scratch)
                let feature = scratch / "default.feature"
                writeScenario(feature, "default")
                let registry = newStepRegistry()
                var visits: seq[string]
                registry.given(
                        "^visit (.+)$",
                        proc(world: var World, args: JsonNode) =
                                visits.add(args[0].getStr),
                )

                let run = invoke(registry, @[], feature, scratch)
                check run == (
                        0,
                        ".\n1 scenarios (1 passed, 0 failed, 0 pending, 0 undefined, 0 ambiguous)\n",
                        "",
                )
                check visits == @["default"]

        test "discovery recursively sorts files and runs repeated resolved paths only once":
                let scratch = createTempDir("cucumber-cli-", "")
                defer:
                        removeDir(scratch)
                let nested = scratch / "nested"
                createDir(nested)
                let last = scratch / "z.feature"
                writeScenario(last, "last")
                writeScenario(nested / "b.feature", "nested")
                writeScenario(scratch / "a.feature", "first")
                writeFile(nested / "ignored.txt", "not Gherkin")
                let registry = newStepRegistry()
                var visits: seq[string]
                registry.given(
                        "^visit (.+)$",
                        proc(world: var World, args: JsonNode) =
                                visits.add(args[0].getStr),
                )

                let alias = nested & DirSep & ".." & DirSep & "z.feature"
                let run = invoke(
                        registry,
                        @[last, "--format", "progress", scratch, alias, nested],
                        scratch / "missing",
                        scratch,
                )
                check run == (
                        0,
                        "...\n3 scenarios (3 passed, 0 failed, 0 pending, 0 undefined, 0 ambiguous)\n",
                        "",
                )
                check visits == @["first", "nested", "last"]

        test "distinct hard-link paths run separately but a symbolic alias does not":
                let scratch = createTempDir("cucumber-cli-", "")
                defer:
                        removeDir(scratch)
                let original = scratch / "a.feature"
                let hardLink = scratch / "b.feature"
                writeScenario(original, "linked")
                createHardlink(original, hardLink)
                when defined(posix):
                        createSymlink(original, scratch / "c.feature")

                let run = invoke(newStepRegistry(), @[], scratch, scratch)
                check run.code == 1
                check run.errors == ""
                check run.output.startsWith("UU\n")
                check expandFilename(original) & ":2:3: linked (undefined)" in run.output
                check expandFilename(hardLink) & ":2:3: linked (undefined)" in run.output
                check run.output.endsWith(
                        "\n2 scenarios (0 passed, 0 failed, 0 pending, 2 undefined, 0 ambiguous)\n"
                )

        when defined(posix):
                test "an unreadable nested directory stops discovery before callbacks":
                        let scratch = createTempDir("cucumber-cli-", "")
                        defer:
                                removeDir(scratch)
                        let blocked = scratch / "blocked"
                        createDir(blocked)
                        writeScenario(scratch / "a.feature", "accessible")
                        writeScenario(blocked / "hidden.feature", "inaccessible")
                        let permissions = getFilePermissions(blocked)
                        setFilePermissions(blocked, {})
                        defer:
                                setFilePermissions(blocked, permissions)

                        var canList = true
                        try:
                                for _ in walkDir(blocked, checkDir = true):
                                        discard
                        except OSError:
                                canList = false
                        if canList:
                                skip()
                        else:
                                let registry = newStepRegistry()
                                var started: int
                                registry.before(
                                        proc(world: var World) =
                                                inc started
                                )
                                let run = invoke(registry, @[], scratch, scratch)
                                check run.code == 2
                                check run.output == ""
                                check blocked in run.errors
                                check started == 0

        test "each tag expression must match, including an or starting with a hyphen":
                let scratch = createTempDir("cucumber-cli-", "")
                defer:
                        removeDir(scratch)
                let feature = scratch / "tags.feature"
                writeFile(
                        feature,
                        """
Feature: Filtering
  @picked @skip
  Scenario: Do not visit
    Given visit excluded
  @picked
  Scenario: Visit primary
    Given visit primary
  @also
  Scenario: Visit secondary
    Given visit secondary
  Scenario: Do not include untagged
    Given visit untagged
""",
                )
                let registry = newStepRegistry()
                var visits: seq[string]
                registry.given(
                        "^visit (.+)$",
                        proc(world: var World, args: JsonNode) =
                                visits.add(args[0].getStr),
                )

                let args = @[
                        "--tags", "-unused or @picked or @also", "--tags", "not @skip"
                ]
                let run = invoke(registry, args, feature, scratch)
                check run == (
                        0,
                        "..\n2 scenarios (2 passed, 0 failed, 0 pending, 0 undefined, 0 ambiguous)\n",
                        "",
                )
                check visits == @["primary", "secondary"]

        test "an empty directory or zero tag matches is a successful empty run":
                let scratch = createTempDir("cucumber-cli-", "")
                defer:
                        removeDir(scratch)
                let feature = scratch / "default.feature"
                writeScenario(feature, "excluded")
                let emptyDir = scratch / "empty"
                createDir(emptyDir)
                let registry = newStepRegistry()
                check invoke(registry, @[emptyDir], feature, scratch) ==
                        (0, zeroSummary, "")
                check invoke(registry, @["--tags", "@absent"], feature, scratch) ==
                        (0, zeroSummary, "")

        test "option, discovery and parse errors exit two before any hooks run":
                let scratch = createTempDir("cucumber-cli-", "")
                defer:
                        removeDir(scratch)
                let valid = scratch / "a.feature"
                writeScenario(valid, "would run")
                let malformed = scratch / "z.feature"
                writeFile(malformed, "# no feature header\n  Scenario: Malformed\n")
                let missing = scratch / "missing.feature"
                let registry = newStepRegistry()
                var started: int
                registry.before(
                        proc(world: var World) =
                                inc started
                )

                for (args, diagnostic) in [
                        (@["--unknown"], "Unknown option: --unknown"),
                        (@["--format", "pretty"], "Unknown format: pretty"),
                        (@["--format"], "Missing value for --format"),
                        (@["--tags"], "Missing value for --tags"),
                        (
                                @["--tags", "--format", "progress"],
                                "Missing value for --tags",
                        ),
                        (@["--tags", "@valid and"], "Invalid tag expression"),
                        (
                                @["--tags", "@valid) or (@other", "--tags", "@third"],
                                "Invalid tag expression",
                        ),
                        (@[valid, missing], "Feature path does not exist: " & missing),
                        (
                                @[valid, malformed],
                                expandFilename(malformed) &
                                        ":2:3: expected a Feature header",
                        ),
                ]:
                        let run = invoke(registry, args, valid, scratch)
                        check run.code == 2
                        check run.output == ""
                        check run.errors.startsWith(diagnostic)
                check started == 0

        test "invalid tag expressions fail even when discovery finds no scenarios":
                let scratch = createTempDir("cucumber-cli-", "")
                defer:
                        removeDir(scratch)
                let run =
                        invoke(newStepRegistry(), @["--tags", "not"], scratch, scratch)
                check run.code == 2
                check run.output == ""
                check run.errors.startsWith("Invalid tag expression")

        test "each nonpassing status exits one and writes located diagnostics after progress":
                let scratch = createTempDir("cucumber-cli-", "")
                defer:
                        removeDir(scratch)
                let feature = scratch / "outcomes.feature"
                writeFile(
                        feature,
                        """
Feature: Outcomes
  @failed
  Scenario: Failure
    Given a failure
    Then a passing step
  @pending
  Scenario: Pending
    Given a pending step
    Then a passing step
  @undefined
  Scenario: Undefined
    Given a missing definition
    Then a passing step
  @ambiguous
  Scenario: Ambiguous
    Given an ambiguous definition
    Then a passing step
  Scenario: Pass
    Given a passing step
""",
                )
                let registry = newStepRegistry()
                var passes: int
                registry.given(
                        "^a failure$",
                        proc(world: var World, args: JsonNode) =
                                raise newException(ValueError, "fixture failure"),
                )
                registry.given(
                        "^a pending step$",
                        proc(world: var World, args: JsonNode) =
                                pending("fixture pending"),
                )
                registry.given(
                        "^a passing step$",
                        proc(world: var World, args: JsonNode) =
                                inc passes
                        ,
                )
                let overlap: Step = proc(world: var World, args: JsonNode) =
                        inc passes
                registry.given("an ambiguous definition", overlap)
                registry.given("^an ambiguous definition$", overlap)

                let location = expandFilename(feature)
                for (tag, glyph, line, name, reason, counts) in [
                        (
                                "@failed", "F", "3", "Failure (failed)",
                                "fixture failure",
                                "1 failed, 0 pending, 0 undefined, 0 ambiguous",
                        ),
                        (
                                "@pending", "P", "7", "Pending (pending)",
                                "fixture pending",
                                "0 failed, 1 pending, 0 undefined, 0 ambiguous",
                        ),
                        (
                                "@undefined", "U", "11", "Undefined (undefined)",
                                "No matching step definition",
                                "0 failed, 0 pending, 1 undefined, 0 ambiguous",
                        ),
                        (
                                "@ambiguous", "A", "15", "Ambiguous (ambiguous)",
                                "Multiple matching step definitions",
                                "0 failed, 0 pending, 0 undefined, 1 ambiguous",
                        ),
                ]:
                        let run = invoke(registry, @["--tags", tag], feature, scratch)
                        check run.code == 1
                        check run.errors == ""
                        check run.output.startsWith(
                                glyph & "-\n" & location & ":" & line & ":3: " & name &
                                        ": "
                        )
                        check reason in run.output
                        check run.output.endsWith(
                                "\n1 scenarios (0 passed, " & counts & ")\n"
                        )
                check passes == 0

                let combined = invoke(registry, @[], feature, scratch)
                check combined.code == 1
                check combined.errors == ""
                check combined.output.startsWith("F-P-U-A-.\n")
                check combined.output.endsWith(
                        "\n5 scenarios (1 passed, 1 failed, 1 pending, 1 undefined, 1 ambiguous)\n"
                )
                check passes == 1

        test "a failed cleanup determines the scenario count even after passing steps":
                let scratch = createTempDir("cucumber-cli-", "")
                defer:
                        removeDir(scratch)
                let feature = scratch / "cleanup.feature"
                writeScenario(feature, "cleanup")
                let registry = newStepRegistry()
                registry.given(
                        "^visit cleanup$",
                        proc(world: var World, args: JsonNode) =
                                discard,
                )
                registry.after(
                        proc(world: var World) =
                                raise newException(IOError, "fixture cleanup")
                )
                let run = invoke(registry, @[], feature, scratch)
                check run.code == 1
                check run.errors == ""
                check run.output ==
                        ".\n" & expandFilename(feature) &
                        ":2:3: cleanup (failed): After hook: fixture cleanup\n" &
                        "1 scenarios (0 passed, 1 failed, 0 pending, 0 undefined, 0 ambiguous)\n"
