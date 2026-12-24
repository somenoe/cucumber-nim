import std/[json, os, strutils, unittest]
import cucumber_nim/gherkin
import ruby_fixture_support

const fixtures = currentSourcePath().parentDir / "fixtures" / "native"

proc loadFeature(suite, name: string): seq[ScenarioCase] =
        let path = fixtures / suite / "features" / (name & ".feature")
        parseFeature(readFile(path), path)

proc texts(item: ScenarioCase): seq[string] =
        for step in item.steps:
                result.add step.text

proc names(cases: openArray[ScenarioCase]): seq[string] =
        for item in cases:
                result.add item.name

suite "native Gherkin fixtures":
        test "English calculator steps and source locations":
                let cases = loadFeature("calculator", "addition")
                require cases.len == 1
                let item = cases[0]
                let path = fixtures / "calculator" / "features" / "addition.feature"
                check item.name == "Add two numbers"
                check item.location == SourceLocation(path: path, line: 2, column: 3)
                check item.tags.len == 0
                check item.texts == @["I enter 12", "I add 30", "the total is 42"]
                check item.steps[0].location ==
                        SourceLocation(path: path, line: 3, column: 5)
                check item.steps[0].argument.isNil

        test "French calculator strips the full dialect-specific keywords":
                let cases = loadFeature("calculator", "addition_fr")
                require cases.len == 1
                check cases[0].name == "Additionner deux nombres"
                check cases[0].texts ==
                        @["je saisis 12", "j'ajoute 30", "le total vaut 42"]

        test "calculator outline attachments, example order and tags":
                let cases = loadFeature("calculator", "batch_addition")
                check cases.names ==
                        @[
                                "Add a table of deposits", "Add a table of deposits",
                                "Add a table of deposits",
                                "Add a JSON list of deposits",
                                "Add a JSON list of deposits",
                        ]
                require cases.len == 5
                check cases[0].tags == @["@batch", "@empty_balance"]
                check cases[1].tags == @["@batch", "@empty_balance"]
                check cases[2].tags == @["@batch", "@existing_balance"]
                check cases[3].tags == @["@batch"]
                check cases[4].tags == @["@batch"]
                check cases[0].location.line == 26
                check cases[0].location.column == 7
                check cases[0].steps[1].location.line == 7
                check cases[0].texts ==
                        @[
                                "I enter 0", "I add the amounts in the table",
                                "the total is 12", "the recorded table is",
                        ]
                check cases[0].steps[1].argument ==
                        %*[
                                ["label", "amount"],
                                ["cash|coins", "3"],
                                ["bank\\transfer", "4"],
                                ["gift\ncard", "5"],
                        ]
                check cases[0].steps[3].argument.getStr ==
                        "[\n  [\"label\", \"amount\"],\n" &
                        "  [\"cash|coins\", \"3\"],\n  [\"bank\\\\transfer\", \"4\"],\n  [\"gift\\ncard\", \"5\"]\n]"
                check cases[1].steps[2].text == "the total is 3"
                check cases[2].steps[0].text == "I enter 10"
                check cases[2].steps[2].text == "the total is 22"
                check cases[3].steps[1].argument == %*"[7, 10]"
                check cases[4].steps[1].argument == %*"[0, 1]"
                check cases[4].location.line == 45

        test "rule background and tags do not leak into a sibling rule":
                let cases = loadFeature("calculator", "rules")
                require cases.len == 2
                check cases[0].name == "Add two deposits after the credit"
                check cases[0].tags == @["@credit", "@smoke"]
                check cases[0].texts ==
                        @[
                                "I enter 10", "I add 2", "I add 3", "I add 4",
                                "the total is 19", "the total is not 17",
                        ]
                check cases[1].name == "Add two deposits to the starting balance"
                check cases[1].tags.len == 0
                check cases[1].texts ==
                        @["I enter 10", "I add 3", "I add 4", "the total is 17"]

        test "checkout cases preserve shipping transitions and order":
                let cases = loadFeature("checkout", "delivery")
                require cases.len == 14
                check cases[0].texts ==
                        @[
                                "my cart subtotal is $49.99",
                                "I choose standard shipping", "delivery costs $5.00",
                                "my order total is $54.99",
                        ]
                check cases[1].texts ==
                        @[
                                "my cart subtotal is $50.00",
                                "I choose standard shipping", "delivery costs $0.00",
                                "my order total is $50.00",
                        ]
                check cases[2].steps[0].text == "my cart subtotal is $50.01"
                check cases[3].name ==
                        "The shipping charge does not count toward free shipping"
                check cases[6].texts ==
                        @[
                                "my cart subtotal is $65.25",
                                "I choose standard shipping",
                                "I choose express shipping", "delivery costs $12.00",
                                "my order total is $77.25",
                        ]
                check cases[13].name ==
                        "Switch back to paid delivery after choosing store pickup"
                check cases[13].texts ==
                        @[
                                "my cart subtotal is $24.50", "I choose store pickup",
                                "my order total is $24.50",
                                "I choose standard shipping", "delivery costs $5.00",
                                "my order total is $29.50",
                        ]

        test "the preserved Ruby feature parses through fenced examples in its description":
                let path = fixtures.parentDir / "ruby" / "doc_strings.feature"
                let cases = parseFeature(readFile(path), path)
                check cases.names ==
                        @["Plain text Docstring", "DocString passed as String"]
                require cases.len == 2
                let originals = loadRubyDocStringCases()
                require originals.len == 2
                for i, item in cases:
                        check item.texts ==
                                @[
                                        "a scenario with a step that looks like this:",
                                        "a step definition that looks like this:",
                                        "I run the feature with the progress formatter",
                                        "the output should contain:",
                                ]
                        require item.steps.len == 4
                        check item.steps[0].argument ==
                                newJString(originals[i].stepSource[0 .. ^2])
                check cases[0].steps[3].argument == newJString("One\nTwo\nThree")
                check cases[1].steps[3].argument == newJString("String")

        test "upstream Ruby snippets retain their doc string values":
                let originals = loadRubyDocStringCases()
                require originals.len == 2
                let expected = [
                        ("I have a lot to say:", "One\nTwo\nThree"),
                        ("I have some code for you:", "hello"),
                ]
                for i, original in originals:
                        let cases = parseFeature(
                                "Feature: Doc strings\nScenario: " & original.name & "\n" &
                                        original.stepSource,
                                "doc_strings.feature",
                        )
                        require cases.len == 1
                        require cases[0].steps.len == 1
                        check cases[0].name == original.name
                        check cases[0].steps[0].text == expected[i][0]
                        check cases[0].steps[0].argument == newJString(expected[i][1])

suite "native Gherkin grammar":
        test "case tags inherit all enclosing scopes but not sibling Examples":
                let cases = parseFeature(
                        """
@feature @common  # section tags
Business Need: software
  A feature description with a colon: here.
  # A comment between the lines of a description.
  Another description line.
  Background:
    Given a feature setup
  @top
  Scenario: a top-level scenario
    Then a result
  @rule
  Rule: a rule
    Background:
      Given a rule setup
    @outline
    Scenario Outline: use <value>, not <missing>
      Given I enter <value>
      And I enter <value> again
        | raw | <value> | \n<value>\n | <missing> |
      Then I see the text
        ```text/plain
        <value> and <missing>
        ```
      @first
      Examples: first group
        An Examples description.
        | value |
        | alpha |
      @second
      Examples: second group
        | value |
        | beta |
    Example: a regular rule scenario
      Then a result
  Rule: a sibling
    Scenario: another regular scenario
      Then a result
""",
                        "tags.feature",
                )
                check cases.names ==
                        @[
                                "a top-level scenario", "use alpha, not <missing>",
                                "use beta, not <missing>", "a regular rule scenario",
                                "another regular scenario",
                        ]
                require cases.len == 5
                check cases[0].tags == @["@feature", "@common", "@top"]
                check cases[1].tags ==
                        @["@feature", "@common", "@rule", "@outline", "@first"]
                check cases[2].tags ==
                        @["@feature", "@common", "@rule", "@outline", "@second"]
                check cases[3].tags == @["@feature", "@common", "@rule"]
                check cases[4].tags == @["@feature", "@common"]
                check cases[1].texts ==
                        @[
                                "a feature setup", "a rule setup", "I enter alpha",
                                "I enter alpha again", "I see the text",
                        ]
                check cases[1].steps[3].argument ==
                        %*[["raw", "alpha", "\nalpha\n", "<missing>"]]
                check cases[2].steps[3].argument ==
                        %*[["raw", "beta", "\nbeta\n", "<missing>"]]
                check cases[2].steps[4].argument == %*"beta and <missing>"
                check cases[3].texts == @["a feature setup", "a rule setup", "a result"]
                check cases[4].texts == @["a feature setup", "a result"]

        test "French structural synonyms and overlapping step prefixes":
                let cases = parseFeature(
                        """
# An ordinary comment before the language directive.
# language: fr
Fonctionnalité: Les formes françaises
  Contexte:
    Soit le premier
  Règle: Une règle
    Plan du scénario: première valeur <nombre>
      Sachant que j'ai <nombre>
      Et qu'il reste un
      Mais que la règle s'applique
      Lorsqu'il est tard
      Donc le total est <nombre>
      Exemples:
        | nombre |
        | 7      |
    Plan du Scénario: seconde valeur <nombre>
      Etant donné qu'il y a <nombre>
      Étant données deux valeurs
      Lorsque je continue
      Mais qu'il reste un
      Alors le total est <nombre>
      Exemples:
        | nombre |
        | 8      |
    Exemple: Un exemple français
      Sachant la règle
      Et que le mot suivant compte
      * une étape
""",
                        "french.feature",
                )
                check cases.names ==
                        @[
                                "première valeur 7", "seconde valeur 8",
                                "Un exemple français",
                        ]
                require cases.len == 3
                check cases[0].texts ==
                        @[
                                "le premier", "j'ai 7", "il reste un",
                                "la règle s'applique", "il est tard", "le total est 7",
                        ]
                check cases[1].texts ==
                        @[
                                "le premier", "il y a 8", "deux valeurs", "je continue",
                                "il reste un", "le total est 8",
                        ]
                check cases[2].texts ==
                        @[
                                "le premier", "la règle", "le mot suivant compte",
                                "une étape",
                        ]

        test "doc strings remove fence indentation and keep literal content and blank lines":
                let cases = parseFeature(
                        "\xEF\xBB\xBFAbility: documents\r\n" &
                                "  Example: preserve the body\r\n" & "    * text\r\n" &
                                "      ```text/plain\r\n" & "\r\n" &
                                "        indented  \r\n" & "    less indented\r\n" &
                                "      # language: not-a-language\r\n" &
                                "      Scenario: still in a string\r\n" &
                                "      \"\"\"\r\n" & "      \\`\\`\\`\r\n" & "\r\n" &
                                "      ```  \r\n" & "    Then an empty string\r\n" &
                                "      \"\"\"\r\n" & "      \"\"\"\r\n",
                        "fences.feature",
                )
                require cases.len == 1
                require cases[0].steps.len == 2
                check cases[0].steps[0].argument ==
                        newJString(
                                "\n  indented  \nless indented\n" &
                                        "# language: not-a-language\nScenario: still in a string\n\"\"\"\n```\n"
                        )
                check cases[0].steps[1].argument == newJString("")

        test "tables trim padding but preserve escaped boundaries and unknown escapes":
                let cases = parseFeature(
                        "Feature: Table\nScenario: Escapes\n  Given values\n" &
                                "    |  label   | value   |\n" &
                                "    |  pipe\\| | \\n\\\\\\q\\n |\n" &
                                "    | # literal |  |  \n",
                        "table.feature",
                )
                require cases.len == 1
                require cases[0].steps.len == 1
                check cases[0].steps[0].argument ==
                        %*[
                                ["label", "value"],
                                ["pipe|", "\n\\\\q\n"],
                                ["# literal", ""],
                        ]

        test "outline placeholders match whole header names containing angle brackets":
                let cases = parseFeature(
                        """
Feature: Names with angle brackets
  Scenario Outline: select <vector<T>>, <T>, and <missing<U>>
    Given a <vector<T>> for <T>
      | <vector<T>> | <missing<U>> |
    Then show the values
      ```text
      <vector<T>> and <T> and <missing>
      ```
    Examples:
      | T | vector<T> |
      | 7 | sequence  |
""",
                        "placeholders.feature",
                )
                check cases.names == @["select sequence, 7, and <missing<U>>"]
                require cases.len == 1
                check cases[0].texts == @["a sequence for 7", "show the values"]
                require cases[0].steps.len == 2
                check cases[0].steps[0].argument == %*[["sequence", "<missing<U>>"]]
                check cases[0].steps[1].argument ==
                        newJString("sequence and 7 and <missing>")

        test "outlines without data rows do not become executable scenarios":
                let cases = parseFeature(
                        """
Feature: Selection
  Scenario Outline: no examples
    Given <value>
  Scenario Outline: header only
    Given <value>
    Examples:
      | value |
  Scenario: still present
    Given a value
""",
                        "empty.feature",
                )
                check cases.names == @["still present"]

        test "empty, comment-only and feature-only sources have no cases":
                check parseFeature("", "empty.feature").len == 0
                check parseFeature("  # comment\n\n", "comments.feature").len == 0
                check parseFeature(
                        "Feature: no scenarios\n  Just a description.\n",
                        "empty.feature",
                ).len == 0

proc checkError(source: string, line, column: int, detail: string) =
        try:
                discard parseFeature(source, "invalid.feature")
                check false
        except GherkinError as error:
                check error.location ==
                        SourceLocation(
                                path: "invalid.feature", line: line, column: column
                        )
                check error.msg.startsWith(
                        "invalid.feature:" & $line & ":" & $column & ": "
                )
                check detail in error.msg

suite "native Gherkin diagnostics":
        test "missing Feature header":
                checkError(
                        "\n# note\n  Scenario: orphan\n", 3, 3,
                        "expected a Feature header",
                )
                checkError("  @orphan\n", 1, 3, "expected a Feature header")

        test "unsupported or misplaced language directive":
                checkError(
                        "  # language: de\nFeature: ignored", 1, 3,
                        "unsupported Gherkin language: de",
                )
                checkError(
                        "Feature: Already started\n  # language: fr", 2, 3,
                        "language directive must appear before",
                )

        test "misplaced structural keywords and tags":
                checkError("Feature: once\n  Feature: twice", 2, 3, "only one Feature")
                checkError(
                        "Feature: f\n  Given before a scenario", 2, 3,
                        "step must appear",
                )
                checkError(
                        "Feature: f\n  Scenario: s\n  Background: late", 3, 3,
                        "Background must appear before",
                )
                checkError(
                        "Feature: f\n  Background: first\n  Background: duplicate", 3,
                        3, "Background must appear before",
                )
                checkError(
                        "Feature: f\nScenario: s\n  Examples: misplaced", 3, 3,
                        "Examples must follow a Scenario Outline",
                )
                checkError(
                        "Feature: f\n  @tag\n  Background: not taggable", 2, 3,
                        "tags must precede",
                )
                checkError("Feature: f\n  @tag\n", 2, 3, "tags must precede")

        test "malformed tables and inconsistent row widths":
                let step = "Feature: f\nScenario: s\n  Given a table\n"
                checkError(step & "    | no closing pipe", 4, 5, "table row must end")
                checkError(
                        step & "    | escaped closing pipe \\|",
                        4,
                        5,
                        "table row must end",
                )
                checkError(step & "    |", 4, 5, "contain a cell")
                checkError(
                        step & "    | a | b |\n    | x |",
                        5,
                        5,
                        "table row has 1 cells; expected 2",
                )
                checkError(
                        "Feature: f\nScenario Outline: s\n  Examples:\n    | a |\n    | x | y |",
                        5, 5, "table row has 2 cells; expected 1",
                )
                checkError(
                        "Feature: f\nScenario: s\n  | detached |", 3, 3,
                        "table must follow a step",
                )

        test "missing Examples table headers at EOF or a new section":
                let missing =
                        "Feature: f\nScenario Outline: s\n  Examples: missing\n    # no rows\n"
                checkError(missing, 3, 3, "missing a table header")
                checkError(missing & "Scenario: later", 3, 3, "missing a table header")

        test "doc strings need a step, matching closing fence and no other argument":
                checkError(
                        "Feature: f\nScenario: s\n  \"\"\"", 3, 3,
                        "doc string must follow a step",
                )
                let step = "Feature: f\nScenario: s\n  Given text\n"
                checkError(
                        step & "    \"\"\"text/plain\n    text\n    ```",
                        4,
                        5,
                        "unterminated doc string",
                )
                checkError(
                        step & "    | first |\n    \"\"\"\n    second\n    \"\"\"",
                        5,
                        5,
                        "only one multiline argument",
                )
