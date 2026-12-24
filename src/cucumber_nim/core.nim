import std/[json, nre, tables]

export json

type
        World* = Table[string, JsonNode]
        Step* = proc(world: var World, args: JsonNode) {.closure.}
        Hook* = proc(world: var World) {.closure.}
        PendingStep* = object of CatchableError
        StepDefinition = object
                pattern: string
                source: string
                regex: Regex
                run: Step

        StepRegistry* = ref object
                steps: seq[StepDefinition]
                beforeHooks, afterHooks: seq[Hook]
                world: World

proc newStepRegistry*(): StepRegistry =
        StepRegistry()

proc defineStep(registry: StepRegistry, pattern: string, run: Step, source: string) =
        registry.steps.add(
                StepDefinition(
                        pattern: pattern,
                        regex: re("(*UTF8)" & pattern),
                        run: run,
                        source: source,
                )
        )

template registerStep(registry: StepRegistry, pattern: string, run: Step) =
        const location = instantiationInfo()
        defineStep(registry, pattern, run, location.filename & ":" & $location.line)

template given*(registry: StepRegistry, pattern: string, run: Step) =
        registerStep(registry, pattern, run)

template whenStep*(registry: StepRegistry, pattern: string, run: Step) =
        registerStep(registry, pattern, run)

template then*(registry: StepRegistry, pattern: string, run: Step) =
        registerStep(registry, pattern, run)

proc before*(registry: StepRegistry, hook: Hook) =
        registry.beforeHooks.add(hook)

proc after*(registry: StepRegistry, hook: Hook) =
        registry.afterHooks.add(hook)

proc pending*(message = "PENDING") {.noreturn.} =
        raise newException(PendingStep, message)

func characterOffset(text: string, byteOffset: int): int =
        for i in 0 ..< byteOffset:
                if (ord(text[i]) and 0xC0) != 0x80:
                        inc result

proc matchSteps*(registry: StepRegistry, text: string): JsonNode =
        result = newJArray()
        for step in registry.steps:
                let found = text.find(step.regex)
                if found.isNone:
                        continue
                let matched = found.get
                let bounds = matched.captureBounds
                let args = newJArray()
                for index in 0 ..< step.regex.captureCount:
                        if index in bounds:
                                args.add(
                                        %*{
                                                "val": matched.captures[index],
                                                "pos": characterOffset(
                                                        text, bounds[index].a
                                                ),
                                        }
                                )
                result.add(
                        %*{
                                "id": step.pattern,
                                "regexp": step.pattern,
                                "source": step.source,
                                "args": args,
                        }
                )

proc beginScenario*(registry: StepRegistry) =
        registry.world.clear()
        for hook in registry.beforeHooks:
                hook(registry.world)

proc endScenario*(registry: StepRegistry) =
        var firstError: ref Exception
        for hook in registry.afterHooks:
                try:
                        hook(registry.world)
                except CatchableError, AssertionDefect:
                        if firstError.isNil:
                                firstError = getCurrentException()
        if not firstError.isNil:
                raise firstError

proc invokeStep*(registry: StepRegistry, id: string, args: JsonNode) =
        for step in registry.steps:
                if step.pattern == id:
                        step.run(registry.world, args)
                        return
        raise newException(ValueError, "Unknown step: " & id)
