import std/[algorithm, os, strutils, syncio]
import cucumber_nim/[core, gherkin, runner, tags]

when defined(windows):
        import std/[widestrs, winlean]

        proc getFinalPath(
                handle: Handle, buffer: WideCString, size, flags: DWORD
        ): DWORD {.stdcall, dynlib: "kernel32", importc: "GetFinalPathNameByHandleW".}

proc usage(program: string): string =
        "Usage: " & program &
                " [--tags <expression>] [--format progress] [<feature file or directory> ...]\n" &
                "       " & program & " --help"

proc optionValue(args: seq[string], i: var int): string =
        let option = args[i]
        inc i
        if i == args.len or args[i] in ["--help", "--tags", "--format"]:
                raise newException(ValueError, "Missing value for " & option)
        args[i]

proc resolvedPath(path: string): string =
        when defined(windows):
                # Unlike expandFilename, an opened handle resolves Windows reparse points.
                let handle = createFileW(
                        newWideCString(path),
                        0,
                        FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE,
                        nil,
                        OPEN_EXISTING,
                        0,
                        0,
                )
                if handle == INVALID_HANDLE_VALUE:
                        raiseOSError(osLastError(), path)
                defer:
                        discard closeHandle(handle)
                var capacity = DWORD(MAX_PATH)
                while true:
                        var buffer = newWideCString(capacity.int)
                        let size = getFinalPath(handle, buffer, capacity, 0)
                        if size == 0:
                                raiseOSError(osLastError(), path)
                        if size < capacity:
                                return $buffer
                        capacity = size
        else:
                expandFilename(path)

proc sourcePath(path: string): string =
        when defined(windows):
                # Keep the extended prefix for opening the file, but display a DOS/UNC path.
                if path.startsWith(r"\\?\UNC\"):
                        return r"\\" & path[8 .. ^1]
                if path.startsWith(r"\\?\"):
                        return path[4 .. ^1]
                path
        else:
                path

proc addDirectoryFeatures(dir: string, paths: var seq[string]) =
        var pending = @[dir]
        while pending.len > 0:
                let current = pending.pop()
                for kind, path in walkDir(current, checkDir = true, skipSpecial = true):
                        case kind
                        of pcDir:
                                pending.add(path)
                        of pcFile, pcLinkToFile:
                                if path.endsWith(".feature"):
                                        paths.add(resolvedPath(path))
                        of pcLinkToDir:
                                discard

proc featurePaths(paths: openArray[string]): seq[string] =
        for path in paths:
                if dirExists(path):
                        addDirectoryFeatures(path, result)
                elif fileExists(path):
                        result.add(resolvedPath(path))
                else:
                        raise newException(
                                OSError, "Feature path does not exist: " & path
                        )
        result.sort()

proc selected(filters: openArray[TagExpression], tags: openArray[string]): bool =
        for filter in filters:
                if not filter.evaluate(tags):
                        return false
        true

proc loadCases(
        paths: openArray[string], filters: openArray[TagExpression]
): seq[ScenarioCase] =
        var previous: string
        for path in featurePaths(paths):
                if path == previous:
                        continue
                previous = path
                var cases = parseFeature(readFile(path), sourcePath(path))
                for item in cases.mitems:
                        if selected(filters, item.tags):
                                result.add(move(item))

proc reportProgress(output: File, results: openArray[ScenarioResult]): int =
        const glyph: array[RunStatus, char] = ['.', 'F', 'P', 'U', 'A', '-']
        var counts: array[RunStatus, int]
        for scenario in results:
                inc counts[scenario.status]
                for step in scenario.steps:
                        output.write(glyph[step.status])
        output.writeLine("")
        for scenario in results:
                if scenario.status != RunStatus.passed:
                        let loc = scenario.location
                        output.writeLine(
                                loc.path, ":", loc.line, ":", loc.column, ": ",
                                scenario.name, " (", scenario.status, "): ",
                                scenario.message,
                        )
        output.writeLine(
                results.len,
                " scenarios (",
                counts[RunStatus.passed],
                " passed, ",
                counts[RunStatus.failed],
                " failed, ",
                counts[RunStatus.pending],
                " pending, ",
                counts[RunStatus.undefined],
                " undefined, ",
                counts[RunStatus.ambiguous],
                " ambiguous)",
        )
        if counts[RunStatus.passed] == results.len: 0 else: 1

proc runCli*(
        registry: StepRegistry,
        args: seq[string],
        defaultPath: string,
        output, errors: File,
): int =
        ## Run feature inputs, reporting progress and diagnostics to separate streams.
        var cases: seq[ScenarioCase]
        try:
                var paths: seq[string]
                var filters: seq[TagExpression]
                var i = 0
                while i < args.len:
                        case args[i]
                        of "--help":
                                let program = extractFilename(getAppFilename())
                                output.writeLine(
                                        usage(
                                                if program.len > 0:
                                                        program
                                                else:
                                                        "native"
                                        )
                                )
                                return 0
                        of "--tags":
                                filters.add(compileTagExpression(optionValue(args, i)))
                        of "--format":
                                let format = optionValue(args, i)
                                if format != "progress":
                                        raise newException(
                                                ValueError, "Unknown format: " & format
                                        )
                        else:
                                if args[i].startsWith("-"):
                                        raise newException(
                                                ValueError, "Unknown option: " & args[i]
                                        )
                                paths.add(args[i])
                        inc i
                if paths.len == 0:
                        paths.add(defaultPath)
                cases = loadCases(paths, filters)
        except ValueError, OSError, IOError:
                errors.writeLine(getCurrentExceptionMsg())
                return 2
        reportProgress(output, registry.runScenarios(cases))

proc runCli*(registry: StepRegistry, args: seq[string], defaultPath: string): int =
        runCli(registry, args, defaultPath, stdout, stderr)
