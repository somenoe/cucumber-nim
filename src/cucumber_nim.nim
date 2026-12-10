import std/[json, net, nre, strutils, tables]

export json

type
  World* = Table[string, JsonNode]
  Step* = proc (world: var World; args: JsonNode) {.closure.}
  Hook* = proc (world: var World) {.closure.}
  PendingStep = object of CatchableError
  StepDefinition = object
    source: string
    regex: Regex
    run: Step
  WireServer* = ref object
    steps: OrderedTable[string, StepDefinition]
    beforeHooks, afterHooks: seq[Hook]
    world: World

proc newWireServer*(): WireServer = WireServer()

proc defineStep(server: WireServer; pattern: string; run: Step; source: string) =
  server.steps[pattern] = StepDefinition(regex: re("(*UTF8)" & pattern),
                                        run: run, source: source)

template registerStep(server: WireServer; pattern: string; run: Step) =
  const location = instantiationInfo()
  defineStep(server, pattern, run, location.filename & ":" & $location.line)

template given*(server: WireServer; pattern: string; run: Step) =
  registerStep(server, pattern, run)

template whenStep*(server: WireServer; pattern: string; run: Step) =
  registerStep(server, pattern, run)

template then*(server: WireServer; pattern: string; run: Step) =
  registerStep(server, pattern, run)

proc before*(server: WireServer; hook: Hook) = server.beforeHooks.add(hook)
proc after*(server: WireServer; hook: Hook) = server.afterHooks.add(hook)

proc pending*(message = "PENDING") {.noreturn.} =
  raise newException(PendingStep, message)

proc failure(message, exception: string): JsonNode =
  %*["fail", {"message": message, "exception": exception}]

proc required(args: JsonNode; field: string; kind: JsonNodeKind): JsonNode =
  if args != nil and args.kind == JObject:
    result = args{field}
  if result == nil or result.kind != kind:
    raise newException(ValueError, "Invalid wire field: " & field)

func characterOffset(text: string; byteOffset: int): int =
  for i in 0 ..< byteOffset:
    if (ord(text[i]) and 0xC0) != 0x80: inc result

proc stepMatches(server: WireServer; text: string): JsonNode =
  result = newJArray()
  for pattern, step in server.steps:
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
      return %*["success", server.stepMatches(args.required("name_to_match", JString).getStr)]
    of "begin_scenario":
      server.world.clear()
      for hook in server.beforeHooks: hook(server.world)
    of "end_scenario":
      for hook in server.afterHooks: hook(server.world)
    of "invoke":
      let id = args.required("id", JString).getStr
      let values = args.required("args", JArray)
      if id notin server.steps:
        raise newException(ValueError, "Unknown step: " & id)
      try:
        server.steps[id].run(server.world, values)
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
    server.world.clear()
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
