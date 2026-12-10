from std/net import Port
import cucumber_nim
import features/step_definitions/steps

let server = newWireServer()
server.registerSteps()
server.serve(port = Port(9667))
