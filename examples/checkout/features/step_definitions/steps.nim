import std/[strutils, tables]
import cucumber_nim
import ../../checkout

proc cents(args: JsonNode): int =
        parseInt(args[0].getStr) * 100 + parseInt(args[1].getStr)

proc expectCents(actual, expected: int) =
        doAssert actual == expected, "Expected " & $expected & " cents, got " & $actual

proc registerSteps*(registry: StepRegistry) =
        registry.given(
                r"^my cart subtotal is \$(\d+)\.(\d{2})$",
                proc(world: var World, args: JsonNode) =
                        world["subtotal"] = %cents(args),
        )

        registry.whenStep(
                r"^I choose (standard shipping|express shipping|store pickup)$",
                proc(world: var World, args: JsonNode) =
                        let delivery = parseEnum[DeliveryMethod](args[0].getStr)
                        let price = quote(world["subtotal"].getInt, delivery)
                        world["delivery"] = %price.deliveryCents
                        world["total"] = %price.totalCents,
        )

        registry.then(
                r"^delivery costs \$(\d+)\.(\d{2})$",
                proc(world: var World, args: JsonNode) =
                        expectCents(world["delivery"].getInt, cents(args)),
        )

        registry.then(
                r"^my order total is \$(\d+)\.(\d{2})$",
                proc(world: var World, args: JsonNode) =
                        expectCents(world["total"].getInt, cents(args)),
        )
