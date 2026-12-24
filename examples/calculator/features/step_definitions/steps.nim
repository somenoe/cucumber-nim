import std/[strutils, tables]
import cucumber_nim

proc registerSteps*(registry: StepRegistry) =
        registry.before(
                proc(world: var World) =
                        world["total"] = %0
        )

        registry.given(
                r"^(?:I enter|je saisis) (\d+)$",
                proc(world: var World, args: JsonNode) =
                        world["total"] = %parseInt(args[0].getStr),
        )

        registry.whenStep(
                r"^(?:I add|j'ajoute) (\d+)$",
                proc(world: var World, args: JsonNode) =
                        world["total"] =
                                %(world["total"].getInt + parseInt(args[0].getStr)),
        )

        registry.then(
                r"^(?:the total is|le total vaut) (\d+)$",
                proc(world: var World, args: JsonNode) =
                        let expected = parseInt(args[0].getStr)
                        let actual = world["total"].getInt
                        doAssert actual == expected,
                                "Expected " & $expected & ", got " & $actual
                ,
        )

        registry.then(
                r"^the total is not (\d+)$",
                proc(world: var World, args: JsonNode) =
                        let unexpected = parseInt(args[0].getStr)
                        doAssert world["total"].getInt != unexpected,
                                "Unexpected total: " & $unexpected
                ,
        )

        registry.whenStep(
                r"^I add the amounts in the table$",
                proc(world: var World, args: JsonNode) =
                        let rows = args[0]
                        var total = world["total"].getInt
                        for i in 1 ..< rows.len:
                                total += parseInt(rows[i][1].getStr)
                        world["total"] = %total
                        world["entries"] = rows,
        )

        registry.then(
                r"^the recorded table is$",
                proc(world: var World, args: JsonNode) =
                        let expected = parseJson(args[0].getStr)
                        let actual = world["entries"]
                        doAssert actual == expected,
                                "Expected " & $expected & ", got " & $actual
                ,
        )

        registry.whenStep(
                r"^I add the amounts in the JSON list$",
                proc(world: var World, args: JsonNode) =
                        var total = world["total"].getInt
                        for amount in parseJson(args[0].getStr):
                                total += amount.getInt
                        world["total"] = %total,
        )
