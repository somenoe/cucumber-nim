import std/[json, net, nre, strutils]
import cucumber_nim/core

export json
export core except resetWorld

type WireServer* = ref object of StepRegistry

proc newWireServer*(): WireServer = WireServer()

proc failure(message, exception: string): JsonNode =
  %*["fail", {"message": message, "exception": exception}]

proc required(args: JsonNode; field: string; kind: JsonNodeKind): JsonNode =
  if args != nil and args.kind == JObject:
    result = args{field}
  if result == nil or result.kind != kind:
    raise newException(ValueError, "Invalid wire field: " & field)

proc snippet(args: JsonNode): string =
  let verb = case args.required("step_keyword", JString).getStr.strip.toLowerAscii
    of "given": "given"
    of "when": "whenStep"
    of "then": "then"
    else: "given"
  let name = args.required("step_name", JString).getStr
  "server." & verb & "(" & escape("^" & escapeRe(name) & "$") &
    ", proc (world: var World; args: JsonNode) =\n  pending())"

proc respond*(server: WireServer; request: JsonNode): JsonNode =
  ## Dispatch one Cucumber Wire request. Capture offsets are zero-based characters.
  try:
    if request == nil or request.kind != JArray or request.len notin 1..2 or
        request[0].kind != JString:
      raise newException(ValueError, "Expected [command, optional arguments]")
    let args = if request.len == 2: request[1] else: nil
    case request[0].getStr
    of "step_matches":
      return %*["success", server.matchSteps(args.required("name_to_match", JString).getStr)]
    of "begin_scenario":
      server.beginScenario()
    of "end_scenario":
      server.endScenario()
    of "invoke":
      let id = args.required("id", JString).getStr
      let values = args.required("args", JArray)
      try:
        server.invokeStep(id, values)
      except PendingStep as error:
        return %*["pending", error.msg]
    of "snippet_text":
      return %*["success", snippet(args)]
    else:
      # Legacy clients may send optional wire messages not handled by this port.
      discard
    return %*["success"]
  except CatchableError, AssertionDefect:
    let error = getCurrentException()
    return failure(error.msg, $error.name)

proc respondLine(server: WireServer; line: string): JsonNode =
  try:
    return server.respond(parseJson(line))
  except JsonParsingError as error:
    return failure(error.msg, $error.name)

proc serve*(server: WireServer; host = "127.0.0.1"; port = Port(9666)) =
  ## Serve one Wire client at a time; each connection may run many scenarios.
  let listener = newSocket()
  defer: listener.close()
  listener.setSockOpt(OptReuseAddr, true)
  listener.bindAddr(port, host)
  listener.listen()
  let (address, actualPort) = listener.getLocalAddr()
  echo "Listening on ", address, ":", actualPort
  stdout.flushFile()
  while true:
    var client: Socket
    listener.accept(client)
    server.resetWorld()
    try:
      while true:
        let line = client.recvLine()
        if line.len == 0: break
        client.send($server.respondLine(line) & "\n")
    except OSError:
      # A dropped client should not stop the listener.
      discard
    finally:
      client.close()
