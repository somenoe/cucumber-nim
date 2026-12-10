import features/step_definitions/steps
import cucumber_nim

let server = newWireServer()

server.registerSteps()

server.serve()
