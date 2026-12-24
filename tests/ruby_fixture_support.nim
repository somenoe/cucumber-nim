import std/[os, strutils]

proc loadRubyDocStringCases*(): seq[tuple[name, stepSource: string]] =
        ## Read the scenarios' embedded step snippets, not the feature description.
        const
                path =
                        currentSourcePath().parentDir / "fixtures" / "ruby" /
                        "doc_strings.feature"
                scenarioPrefix = "  Scenario: "
                outerIndent = "      "
                outerFence = outerIndent & "\"\"\""
        var name, stepSource: string
        var inGherkin = false
        for line in readFile(path).splitLines:
                if inGherkin:
                        if line == outerFence:
                                result.add (name: name, stepSource: stepSource)
                                stepSource = ""
                                inGherkin = false
                        else:
                                let content =
                                        if line.startsWith(outerIndent):
                                                line[outerIndent.len .. ^1]
                                        else:
                                                line
                                stepSource.add content.replace("\\\"\\\"\\\"", "\"\"\"")
                                stepSource.add '\n'
                elif line.startsWith(scenarioPrefix):
                        name = line[scenarioPrefix.len .. ^1]
                elif line == outerFence & "gherkin":
                        inGherkin = true
        if inGherkin:
                raise newException(
                        ValueError, path & ": unterminated embedded Gherkin doc string"
                )
