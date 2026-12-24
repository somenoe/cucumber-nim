import std/[os, unittest]
import ruby_fixture_support

const
        testsDir = currentSourcePath().parentDir
        examplesDir = testsDir.parentDir / "examples"
        nativeDir = testsDir / "fixtures" / "native"

suite "Ruby fixture fidelity":
        for (example, feature) in [
                ("calculator", "addition.feature"),
                ("calculator", "addition_fr.feature"),
                ("calculator", "batch_addition.feature"),
                ("calculator", "rules.feature"),
                ("checkout", "delivery.feature"),
        ]:
                test example & "/" & feature & " is a byte-for-byte copy":
                        let suffix = example / "features" / feature
                        check readFile(nativeDir / suffix) ==
                                readFile(examplesDir / suffix)

        test "both upstream scenarios retain their inner step and doc string":
                check loadRubyDocStringCases() ==
                        @[
                                (
                                        name: "Plain text Docstring",
                                        stepSource:
                                                "Given I have a lot to say:\n  \"\"\"\n  One\n  Two\n  Three\n  \"\"\"\n",
                                ),
                                (
                                        name: "DocString passed as String",
                                        stepSource:
                                                "Given I have some code for you:\n  \"\"\"\n  hello\n  \"\"\"\n",
                                ),
                        ]
