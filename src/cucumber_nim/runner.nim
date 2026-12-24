import cucumber_nim/[core, gherkin, tags]

type
        RunStatus* = enum
                passed
                failed
                pending
                undefined
                ambiguous
                skipped

        StepResult* = object
                text*: string
                location*: SourceLocation
                status*: RunStatus
                message*: string

        ScenarioResult* = object
                name*: string
                location*: SourceLocation
                tags*: seq[string]
                status*: RunStatus
                steps*: seq[StepResult]
                message*: string

proc runStep(registry: StepRegistry, step: GherkinStep): StepResult =
        result = StepResult(
                text: step.text, location: step.location, status: RunStatus.passed
        )
        try:
                let matches = registry.matchSteps(step.text)
                case matches.len
                of 0:
                        result.status = RunStatus.undefined
                        result.message = "No matching step definition"
                of 1:
                        let definition = matches[0]
                        let args = newJArray()
                        for capture in definition["args"]:
                                args.add(capture["val"])
                        if not step.argument.isNil:
                                # Callbacks can mutate arguments; the parsed attachment may be reused.
                                args.add(step.argument.copy())
                        registry.invokeStep(definition["id"].getStr, args)
                else:
                        result.status = RunStatus.ambiguous
                        result.message = "Multiple matching step definitions:"
                        for definition in matches:
                                result.message.add(
                                        "\n  " & definition["regexp"].getStr & " at " &
                                                definition["source"].getStr
                                )
        except PendingStep as error:
                result.status = RunStatus.pending
                result.message = error.msg
        except CatchableError, AssertionDefect:
                result.status = RunStatus.failed
                result.message = getCurrentExceptionMsg()

proc runScenario(registry: StepRegistry, item: ScenarioCase): ScenarioResult =
        result = ScenarioResult(
                name: item.name,
                location: item.location,
                tags: item.tags,
                status: RunStatus.passed,
                steps: newSeqOfCap[StepResult](item.steps.len),
        )
        try:
                try:
                        registry.beginScenario()
                except PendingStep as error:
                        result.status = RunStatus.pending
                        result.message = "Before hook: " & error.msg
                except CatchableError, AssertionDefect:
                        result.status = RunStatus.failed
                        result.message = "Before hook: " & getCurrentExceptionMsg()

                for step in item.steps:
                        if result.status == RunStatus.passed:
                                let stepResult = registry.runStep(step)
                                if stepResult.status != RunStatus.passed:
                                        result.status = stepResult.status
                                        result.message =
                                                $stepResult.status & " step \"" &
                                                step.text & "\": " & stepResult.message
                                result.steps.add(stepResult)
                        else:
                                result.steps.add(
                                        StepResult(
                                                text: step.text,
                                                location: step.location,
                                                status: RunStatus.skipped,
                                        )
                                )
        finally:
                try:
                        registry.endScenario()
                except CatchableError, AssertionDefect:
                        result.status = RunStatus.failed
                        if result.message.len != 0:
                                result.message.add('\n')
                        result.message.add("After hook: " & getCurrentExceptionMsg())

proc runScenarios*(
        registry: StepRegistry, cases: openArray[ScenarioCase], tagExpression = ""
): seq[ScenarioResult] =
        ## Validate the filter before hooks run, then execute selected cases in input order.
        let filter = compileTagExpression(tagExpression)
        for item in cases:
                if filter.evaluate(item.tags):
                        result.add(registry.runScenario(item))
