import std/os
import cucumber_nim/[cli, core]
import features/step_definitions/steps

let registry = newStepRegistry()
registry.registerSteps()
quit(runCli(registry, commandLineParams(), getAppDir() / "features"))
