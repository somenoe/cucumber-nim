import std/[json, nre, tables]

export json

type
  World* = Table[string, JsonNode]
  Step* = proc (world: var World; args: JsonNode) {.closure.}
  Hook* = proc (world: var World) {.closure.}
  PendingStep* = object of CatchableError
  StepDefinition = object
    source: string
    regex: Regex
    run: Step
  StepRegistry* = ref object of RootObj
    steps: OrderedTable[string, StepDefinition]
    beforeHooks, afterHooks: seq[Hook]
    world: World

proc newStepRegistry*(): StepRegistry = StepRegistry()

proc defineStep(registry: StepRegistry; pattern: string; run: Step; source: string) =
  registry.steps[pattern] = StepDefinition(regex: re("(*UTF8)" & pattern),
                                          run: run, source: source)

template registerStep(registry: StepRegistry; pattern: string; run: Step) =
  const location = instantiationInfo()
  defineStep(registry, pattern, run, location.filename & ":" & $location.line)

template given*(registry: StepRegistry; pattern: string; run: Step) =
  registerStep(registry, pattern, run)

template whenStep*(registry: StepRegistry; pattern: string; run: Step) =
  registerStep(registry, pattern, run)

template then*(registry: StepRegistry; pattern: string; run: Step) =
  registerStep(registry, pattern, run)

proc before*(registry: StepRegistry; hook: Hook) = registry.beforeHooks.add(hook)
proc after*(registry: StepRegistry; hook: Hook) = registry.afterHooks.add(hook)

proc pending*(message = "PENDING") {.noreturn.} =
  raise newException(PendingStep, message)

func characterOffset(text: string; byteOffset: int): int =
  for i in 0 ..< byteOffset:
    if (ord(text[i]) and 0xC0) != 0x80: inc result

proc matchSteps*(registry: StepRegistry; text: string): JsonNode =
  result = newJArray()
  for pattern, step in registry.steps:
    let found = text.find(step.regex)
    if found.isNone: continue
    let matched = found.get
    let bounds = matched.captureBounds
    let args = newJArray()
    for index in 0 ..< step.regex.captureCount:
      if index in bounds:
        args.add(%*{"val": matched.captures[index],
                    "pos": characterOffset(text, bounds[index].a)})
    result.add(%*{"id": pattern, "regexp": pattern, "source": step.source, "args": args})

proc resetWorld*(registry: StepRegistry) =
  registry.world.clear()

proc beginScenario*(registry: StepRegistry) =
  registry.resetWorld()
  for hook in registry.beforeHooks: hook(registry.world)

proc endScenario*(registry: StepRegistry) =
  for hook in registry.afterHooks: hook(registry.world)

proc invokeStep*(registry: StepRegistry; id: string; args: JsonNode) =
  if id notin registry.steps:
    raise newException(ValueError, "Unknown step: " & id)
  registry.steps[id].run(registry.world, args)
