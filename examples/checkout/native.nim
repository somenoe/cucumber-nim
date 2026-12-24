import std/os
import cucumber_nim
import features/step_definitions/steps

let registry = newStepRegistry()
registry.registerSteps()
quit(runCli(registry, commandLineParams(), getAppDir() / "features"))
