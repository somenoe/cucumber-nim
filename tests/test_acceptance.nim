import std/[os, unittest]
import cucumber_nim/[core, gherkin, runner]
import ../examples/calculator/features/step_definitions/steps as calculatorSteps
import ../examples/checkout/features/step_definitions/steps as checkoutSteps
import ruby_fixture_support

const fixtures = currentSourcePath().parentDir / "fixtures" / "native"

proc loadCases(suite: string, features: openArray[string]): seq[ScenarioCase] =
        for name in features:
                let path = fixtures / suite / "features" / (name & ".feature")
                result.add parseFeature(readFile(path), path)

proc checkPassed(
        results: openArray[ScenarioResult], expected: openArray[(string, int)]
) =
        require results.len == expected.len
        for i, item in results:
                check (item.name, item.location.line) == expected[i]
                check (item.status, item.message) == (RunStatus.passed, "")
                for step in item.steps:
                        check step.status == RunStatus.passed

suite "native compatibility with Ruby fixtures":
        test "calculator executes all nine cases and selects the five specific batch rows":
                let registry = newStepRegistry()
                calculatorSteps.registerSteps(registry)
                let cases = loadCases(
                        "calculator",
                        ["addition", "addition_fr", "batch_addition", "rules"],
                )
                const expected = [
                        ("Add two numbers", 2),
                        ("Additionner deux nombres", 3),
                        ("Add a table of deposits", 26),
                        ("Add a table of deposits", 27),
                        ("Add a table of deposits", 32),
                        ("Add a JSON list of deposits", 44),
                        ("Add a JSON list of deposits", 45),
                        ("Add two deposits after the credit", 13),
                        ("Add two deposits to the starting balance", 20),
                ]
                checkPassed(registry.runScenarios(cases), expected)
                checkPassed(
                        registry.runScenarios(cases, "@batch"),
                        expected.toOpenArray(2, 6),
                )

        test "checkout executes all fourteen cases and selects none for the calculator tag":
                let registry = newStepRegistry()
                checkoutSteps.registerSteps(registry)
                let cases = loadCases("checkout", ["delivery"])
                checkPassed(
                        registry.runScenarios(cases),
                        [
                                ("Choose standard shipping at the threshold", 14),
                                ("Choose standard shipping at the threshold", 15),
                                ("Choose standard shipping at the threshold", 16),
                                (
                                        "The shipping charge does not count toward free shipping",
                                        18,
                                ),
                                ("Downgrade from express to paid standard shipping", 24),
                                ("Downgrade from express to free standard shipping", 32),
                                ("Upgrade to express shipping", 41),
                                (
                                        "Upgrade from paid standard shipping without charging both fees",
                                        48,
                                ),
                                ("Choose express shipping directly", 56),
                                (
                                        "Reselecting express shipping does not add a second fee",
                                        62,
                                ),
                                ("Switch from paid shipping to store pickup", 70),
                                ("Switch from express shipping to store pickup", 77),
                                ("Choose store pickup directly", 85),
                                (
                                        "Switch back to paid delivery after choosing store pickup",
                                        91,
                                ),
                        ],
                )
                check registry.runScenarios(cases, "@batch").len == 0

        test "the two upstream doc-string examples reach callbacks as the original text and a JSON string":
                let registry = newStepRegistry()
                var plainText, codeText: JsonNode
                registry.given(
                        "say",
                        proc(world: var World, args: JsonNode) =
                                doAssert args.len == 1
                                plainText = args[0],
                )
                registry.given(
                        "code",
                        proc(world: var World, args: JsonNode) =
                                doAssert args.len == 1
                                codeText = args[0],
                )
                var cases: seq[ScenarioCase]
                for original in loadRubyDocStringCases():
                        cases.add parseFeature(
                                "Feature: Doc strings\nScenario: " & original.name & "\n" &
                                        original.stepSource,
                                "embedded_doc_strings.feature",
                        )

                checkPassed(
                        registry.runScenarios(cases),
                        [("Plain text Docstring", 2), ("DocString passed as String", 2)],
                )
                check plainText == %"One\nTwo\nThree"
                require not codeText.isNil
                check codeText.kind == JString
                check codeText.getStr == "hello"
