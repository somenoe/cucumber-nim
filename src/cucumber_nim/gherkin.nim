import std/[json, strutils]

type
        SourceLocation* = object
                path*: string
                line*, column*: int

        GherkinStep* = object
                text*: string
                argument*: JsonNode
                location*: SourceLocation

        ScenarioCase* = object
                name*: string
                tags*: seq[string]
                steps*: seq[GherkinStep]
                location*: SourceLocation

        GherkinError* = object of ValueError
                location*: SourceLocation

        Dialect = enum
                english
                french

        Section = enum
                noFeature
                feature
                rule
                background
                scenario
                outline
                examples

        Body = enum
                description
                steps
                table
                docString
                markdownFence

        Parser = object
                dialect: Dialect
                hasLanguage, inRule: bool
                section: Section
                body: Body
                pendingTags, featureTags, ruleTags, examplesTags: seq[string]
                tagLocation, examplesLocation, fenceLocation: SourceLocation
                featureBackground, ruleBackground: seq[GherkinStep]
                scenario: ScenarioCase
                exampleHeaders: seq[string]
                docFence, docText: string
                hasDocLine: bool
                markdownMarker: char
                markdownWidth: int
                cases: seq[ScenarioCase]

const
        # English and French entries from cucumber/gherkin's gherkin-languages.json.
        englishTitles = [
                (feature, "Feature"),
                (feature, "Business Need"),
                (feature, "Ability"),
                (rule, "Rule"),
                (background, "Background"),
                (scenario, "Example"),
                (scenario, "Scenario"),
                (outline, "Scenario Outline"),
                (outline, "Scenario Template"),
                (examples, "Examples"),
                (examples, "Scenarios"),
        ]
        frenchTitles = [
                (feature, "Fonctionnalité"),
                (rule, "Règle"),
                (background, "Contexte"),
                (scenario, "Exemple"),
                (scenario, "Scénario"),
                (outline, "Plan du scénario"),
                (outline, "Plan du Scénario"),
                (examples, "Exemples"),
        ]
        englishSteps = ["Given ", "When ", "Then ", "And ", "But ", "* "]
        # Longer overlapping prefixes come before the shorter ones.
        frenchSteps = [
                "Soit ", "Sachant que ", "Sachant qu'", "Sachant ", "Etant donné que ",
                "Etant donné qu'", "Etant donné ", "Etant donnée ", "Etant donnés ",
                "Etant données ", "Étant donné que ", "Étant donné qu'",
                "Étant donné ", "Étant donnée ", "Étant donnés ",
                "Étant données ", "Quand ", "Lorsque ", "Lorsqu'", "Alors ", "Donc ",
                "Et que ", "Et qu'", "Et ", "Mais que ", "Mais qu'", "Mais ", "* ",
        ]
        padding = {' ', '\t', '\v', '\f', '\r'}

proc invalid(location: SourceLocation, message: string) {.noreturn.} =
        var error = newException(
                GherkinError,
                location.path & ":" & $location.line & ":" & $location.column & ": " &
                        message,
        )
        error.location = location
        raise error

func skipPadding(line: string, start: int): int =
        result = start
        while result < line.len and line[result] in padding:
                inc result

func markerRun(line: string, start: int, marker: char): int =
        while start + result < line.len and line[start + result] == marker:
                inc result

func titleAt(
        line: string, start: int, titles: openArray[(Section, string)]
): tuple[kind: Section, content: int] =
        for (kind, keyword) in titles:
                let afterKeyword = start + keyword.len
                if afterKeyword < line.len and line[afterKeyword] == ':' and
                                line.continuesWith(keyword, start):
                        return (kind, afterKeyword + 1)

func stepAt(line: string, start: int, keywords: openArray[string]): int =
        for keyword in keywords:
                if line.continuesWith(keyword, start):
                        return start + keyword.len
        -1

proc readComment(p: var Parser, line: string, start: int, location: SourceLocation) =
        let word = skipPadding(line, start + 1)
        if not line.continuesWith("language", word):
                return
        let colon = skipPadding(line, word + "language".len)
        if colon == line.len or line[colon] != ':':
                return
        if p.section != noFeature or p.hasLanguage or p.pendingTags.len != 0:
                invalid(
                        location,
                        "language directive must appear before the Feature and its tags",
                )
        let language = line[colon + 1 .. ^1].strip
        case language
        of "en":
                p.dialect = english
        of "fr":
                p.dialect = french
        else:
                invalid(location, "unsupported Gherkin language: " & language)
        p.hasLanguage = true

proc readTags(p: var Parser, line: string, start: int, location: SourceLocation) =
        if p.pendingTags.len == 0:
                p.tagLocation = location
        var i = start
        while i < line.len and line[i] != '#':
                if line[i] != '@':
                        invalid(location, "expected a tag starting with '@'")
                let tag = i
                inc i
                while i < line.len and line[i] notin padding and line[i] != '@':
                        inc i
                if i == tag + 1:
                        invalid(location, "tag name must not be empty")
                p.pendingTags.add line[tag ..< i]
                i = skipPadding(line, i)

proc rejectTags(p: Parser) =
        if p.pendingTags.len != 0:
                invalid(
                        p.tagLocation,
                        "tags must precede a Feature, Rule, Scenario or Examples header",
                )

proc readTableRow(line: string, start: int, location: SourceLocation): seq[string] =
        var stop = line.len
        while stop > start and line[stop - 1] in padding:
                dec stop
        var cell: string
        var i = start + 1
        var closed = false
        while i < stop:
                closed = false
                case line[i]
                of '|':
                        # Keep newlines introduced by escapes, even at cell boundaries.
                        result.add cell.strip(chars = padding)
                        cell.setLen(0)
                        closed = true
                of '\\':
                        inc i
                        if i == stop:
                                break
                        case line[i]
                        of 'n':
                                cell.add '\n'
                        of '|', '\\':
                                cell.add line[i]
                        else:
                                cell.add '\\'
                                cell.add line[i]
                else:
                        cell.add line[i]
                inc i
        if not closed:
                invalid(
                        location,
                        "table row must end with an unescaped '|' and contain a cell",
                )

proc requireWidth(width, expected: int, location: SourceLocation) =
        if width != expected:
                invalid(
                        location,
                        "table row has " & $width & " cells; expected " & $expected,
                )

func interpolate(text: string, headers, values: openArray[string]): string =
        var i, copied: int
        while i < text.len:
                if text[i] != '<':
                        inc i
                        continue
                var match = -1
                var closing = i
                for col, name in headers:
                        let ending = i + name.len + 1
                        if ending > closing and ending < text.len and text[ending] == '>' and
                                        text.continuesWith(name, i + 1):
                                match = col
                                closing = ending
                if match >= 0:
                        result.add text[copied ..< i]
                        result.add values[match]
                        i = closing + 1
                        copied = i
                else:
                        inc i
        if copied == 0:
                return text
        result.add text[copied .. ^1]

proc expanded(step: GherkinStep, headers, values: openArray[string]): GherkinStep =
        result.text = interpolate(step.text, headers, values)
        result.location = step.location
        if not step.argument.isNil:
                if step.argument.kind == JString:
                        result.argument = newJString(
                                interpolate(step.argument.getStr, headers, values)
                        )
                else:
                        result.argument = newJArray()
                        for row in step.argument:
                                let expandedRow = newJArray()
                                for cell in row:
                                        expandedRow.add newJString(
                                                interpolate(
                                                        cell.getStr, headers, values
                                                )
                                        )
                                result.argument.add expandedRow

proc caseAt(
        p: Parser,
        name: string,
        location: SourceLocation,
        exampleTags: openArray[string],
): ScenarioCase =
        result.name = name
        result.location = location
        result.tags = newSeqOfCap[string](
                p.featureTags.len + p.ruleTags.len + p.scenario.tags.len +
                        exampleTags.len
        )
        result.tags.add p.featureTags
        result.tags.add p.ruleTags
        result.tags.add p.scenario.tags
        result.tags.add exampleTags
        result.steps = newSeqOfCap[GherkinStep](
                p.featureBackground.len + p.ruleBackground.len + p.scenario.steps.len
        )
        result.steps.add p.featureBackground
        result.steps.add p.ruleBackground

proc finishSection(p: var Parser) =
        case p.section
        of scenario:
                var item = p.caseAt(p.scenario.name, p.scenario.location, [])
                item.steps.add p.scenario.steps
                p.cases.add item
        of examples:
                if p.body != table:
                        invalid(
                                p.examplesLocation,
                                "Examples block is missing a table header",
                        )
        else:
                discard

proc startSection(
        p: var Parser, kind: Section, name: string, location: SourceLocation
) =
        case kind
        of feature:
                if p.section != noFeature:
                        invalid(location, "only one Feature is allowed per file")
                p.featureTags = move(p.pendingTags)
        of rule:
                p.finishSection()
                p.inRule = true
                p.ruleTags = move(p.pendingTags)
                p.ruleBackground.setLen(0)
        of background:
                p.rejectTags()
                if p.section notin {feature, rule}:
                        invalid(
                                location,
                                "Background must appear before the first Scenario in its Feature or Rule",
                        )
        of scenario, outline:
                p.finishSection()
                p.scenario = ScenarioCase(
                        name: name, tags: move(p.pendingTags), location: location
                )
        of examples:
                if p.section notin {outline, examples}:
                        invalid(location, "Examples must follow a Scenario Outline")
                p.finishSection()
                p.examplesLocation = location
                p.examplesTags = move(p.pendingTags)
        of noFeature:
                discard
        p.section = kind
        p.body = description

proc currentSteps(p: var Parser): var seq[GherkinStep] =
        if p.section == background:
                if p.inRule:
                        return p.ruleBackground
                return p.featureBackground
        p.scenario.steps

proc requireStep(p: Parser, location: SourceLocation, argument: string) =
        if p.section notin {background, scenario, outline} or p.body notin {
                steps, table
        }:
                invalid(location, argument & " must follow a step")

proc addTableRow(p: var Parser, line: string, start: int, location: SourceLocation) =
        if p.section == examples:
                let cells = readTableRow(line, start, location)
                if p.body == description:
                        p.exampleHeaders = cells
                        p.body = table
                else:
                        requireWidth(cells.len, p.exampleHeaders.len, location)
                        var item = p.caseAt(
                                interpolate(p.scenario.name, p.exampleHeaders, cells),
                                location,
                                p.examplesTags,
                        )
                        for step in p.scenario.steps:
                                item.steps.add expanded(step, p.exampleHeaders, cells)
                        p.cases.add item
        else:
                p.requireStep(location, "table")
                let cells = readTableRow(line, start, location)
                let step = addr p.currentSteps()[^1]
                if p.body == table:
                        requireWidth(cells.len, step.argument[0].len, location)
                else:
                        if not step.argument.isNil:
                                invalid(
                                        location,
                                        "a step can have only one multiline argument",
                                )
                        step.argument = newJArray()
                        p.body = table
                let row = newJArray()
                for cell in cells:
                        row.add newJString(cell)
                step.argument.add row

proc addDocLine(p: var Parser, line: string, start: int) =
        if line.continuesWith(p.docFence, start) and
                        skipPadding(line, start + p.docFence.len) == line.len:
                p.currentSteps()[^1].argument = newJString(move(p.docText))
                p.body = steps
        else:
                if p.hasDocLine:
                        p.docText.add '\n'
                let content = line[min(start, p.fenceLocation.column - 1) .. ^1]
                if '\\' in content:
                        let escaped =
                                if p.docFence == "\"\"\"":
                                        "\\\"\\\"\\\""
                                else:
                                        "\\`\\`\\`"
                        p.docText.add content.replace(escaped, p.docFence)
                else:
                        p.docText.add content
                p.hasDocLine = true

proc parseLine(p: var Parser, line, path: string, number: int) =
        let offset = if number == 1 and line.startsWith("\xEF\xBB\xBF"): 3 else: 0
        let start = skipPadding(line, offset)
        if p.body == docString:
                p.addDocLine(line, start)
                return
        if p.body == markdownFence:
                let width = markerRun(line, start, p.markdownMarker)
                if width >= p.markdownWidth and
                                skipPadding(line, start + width) == line.len:
                        p.body = description
                return
        if start == line.len:
                return

        let location =
                SourceLocation(path: path, line: number, column: start - offset + 1)
        case line[start]
        of '#':
                p.readComment(line, start, location)
                return
        of '@':
                p.readTags(line, start, location)
                return
        else:
                discard

        let title =
                if p.dialect == english:
                        titleAt(line, start, englishTitles)
                else:
                        titleAt(line, start, frenchTitles)
        if p.section == noFeature and title.kind != feature:
                invalid(location, "expected a Feature header")
        if title.kind != noFeature:
                p.startSection(title.kind, line[title.content .. ^1].strip, location)
                return

        p.rejectTags()
        if p.body == description and line[start] in {'`', '~'}:
                let width = markerRun(line, start, line[start])
                if width >= 3:
                        p.markdownMarker = line[start]
                        p.markdownWidth = width
                        p.fenceLocation = location
                        p.body = markdownFence
                        return
        let step =
                if p.dialect == english:
                        stepAt(line, start, englishSteps)
                else:
                        stepAt(line, start, frenchSteps)
        if step >= 0:
                if p.section notin {background, scenario, outline}:
                        invalid(
                                location, "step must appear in a Background or Scenario"
                        )
                p.currentSteps().add GherkinStep(
                        text: line[step .. ^1].strip, location: location
                )
                p.body = steps
        elif line[start] == '|':
                p.addTableRow(line, start, location)
        elif line.continuesWith("\"\"\"", start) or line.continuesWith("```", start):
                p.requireStep(location, "doc string")
                if not p.currentSteps()[^1].argument.isNil:
                        invalid(location, "a step can have only one multiline argument")
                p.docFence = line[start ..< start + 3]
                p.fenceLocation = location
                p.hasDocLine = false
                p.body = docString
        elif p.body != description:
                invalid(location, "unexpected text after steps or table rows")

proc parseFeature*(source, path: string): seq[ScenarioCase] =
        ## Parse a single English or French Gherkin feature into executable cases.
        var p: Parser
        var line = 0
        for text in source.splitLines:
                inc line
                p.parseLine(text, path, line)
        case p.body
        of docString:
                invalid(p.fenceLocation, "unterminated doc string")
        of markdownFence:
                invalid(p.fenceLocation, "unterminated Markdown fence in description")
        else:
                discard
        if p.section == noFeature and p.pendingTags.len != 0:
                invalid(p.tagLocation, "expected a Feature header after tags")
        p.rejectTags()
        p.finishSection()
        result = move(p.cases)
