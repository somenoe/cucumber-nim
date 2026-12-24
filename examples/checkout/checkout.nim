type DeliveryMethod* = enum
        standardShipping = "standard shipping"
        expressShipping = "express shipping"
        storePickup = "store pickup"

proc quote*(
        subtotalCents: int, delivery: DeliveryMethod
): tuple[deliveryCents, totalCents: int] =
        let fee =
                case delivery
                of standardShipping:
                        if subtotalCents >= 5_000: 0 else: 500
                of expressShipping:
                        1_200
                of storePickup:
                        0
        (fee, subtotalCents + fee)
