import std/unittest
import cucumber_nim/tags

suite "Tag expressions":
        test "empty, literal and case-sensitive expressions":
                check matchesTags("", [])
                check matchesTags(" \t\r\n", ["@slow"])
                check matchesTags("@smoke", ["@fast", "@smoke"])
                check not matchesTags("@smoke", ["@Smoke", "@smoketest"])
                check not matchesTags("@smoke", [])
                check matchesTags("android", ["android"])
                check matchesTags("@équipe", ["@équipe"])

        test "not binds more tightly than and, which binds more tightly than or":
                check matchesTags("@smoke or @ui and not @slow", ["@smoke", "@slow"])
                check not matchesTags("@smoke or @ui and not @slow", ["@ui", "@slow"])
                check not matchesTags("not @smoke and @ui", [])
                check matchesTags("not @smoke and @ui", ["@ui"])
                check matchesTags("not not @smoke", ["@smoke"])
                check not matchesTags("not not @smoke", [])

        test "grouping changes precedence and supports adjacent delimiters":
                check not matchesTags(
                        "(@smoke or(@ui))and not(@slow)", ["@smoke", "@slow"]
                )
                check matchesTags("(@smoke or(@ui))and not(@slow)", ["@ui"])
                check matchesTags("not (not (@smoke or @ui))", ["@smoke"])
                check not matchesTags("not (not (@smoke or @ui))", [])

        test "escaped parentheses, backslashes and whitespace stay in tag atoms":
                check matchesTags(r"@x\(1\) or @y\(2\)", ["@y(2)"])
                check not matchesTags(r"@x\(1\) or @y\(2\)", ["@y2"])
                check matchesTags(r"@x\\ or @y\\\) or @z\\", [r"@y\)"])
                check not matchesTags(r"@x\\ or @y\\\) or @z\\", ["@y)"])
                check matchesTags(r"@x\  and @y\ z", ["@x ", "@y z"])
                check not matchesTags(r"@x\  and @y\ z", ["@x", "@y z"])
                check matchesTags("@x\\\ty", ["@x\ty"])

        test "a compiled expression is reusable across unrelated tag sets":
                let expression = compileTagExpression("@batch and not @slow or @smoke")
                check expression.evaluate(["@batch"])
                check not expression.evaluate(["@batch", "@slow"])
                check expression.evaluate(["@smoke", "@slow"])
                check not expression.evaluate([])

        test "deeply nested operators can be compiled, evaluated and released":
                const depth = 20_000
                var source: string
                for _ in 1 .. depth:
                        source.add("not (@missing or ")
                source.add("@target")
                for _ in 1 .. depth:
                        source.add(')')
                let expression = compileTagExpression(source)
                check expression.evaluate(["@target"])
                check not expression.evaluate([])

        test "deeply nested unbalanced groups raise a syntax error":
                const depth = 20_000
                var source: string
                for _ in 1 .. depth:
                        source.add('(')
                source.add("@target")
                for _ in 1 ..< depth:
                        source.add(')')
                expect ValueError:
                        discard compileTagExpression(source)
                source.add("))")
                expect ValueError:
                        discard compileTagExpression(source)

        test "invalid input is rejected during compilation without a tag set":
                for expression in [
                        "()", "(@a", "@a)", "@a (@b)", "(@a @b)", "@a @b", "@a and",
                        "@a or", "not", "or @a", "@a and or @b", "@a not @b",
                        "@a and not", r"@a or @b\q", "@a\\", "\\",
                ]:
                        checkpoint expression
                        expect ValueError:
                                discard compileTagExpression(expression)
                expect ValueError:
                        discard matchesTags("@a or @b and", ["@a"])
