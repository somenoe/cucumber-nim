Feature: Delivery charges at checkout
  Shoppers see the delivery charge and the amount they will pay before placing an order.
  The free shipping threshold applies to the merchandise subtotal.

  Rule: Standard shipping is free on orders of $50.00 or more
    Scenario Outline: Choose standard shipping at the threshold
      Given my cart subtotal is $<subtotal>
      When I choose standard shipping
      Then delivery costs $<delivery>
      And my order total is $<total>

      Examples:
        | subtotal | delivery | total |
        |    49.99 |     5.00 | 54.99 |
        |    50.00 |     0.00 | 50.00 |
        |    50.01 |     0.00 | 50.01 |

    Scenario: The shipping charge does not count toward free shipping
      Given my cart subtotal is $47.50
      When I choose standard shipping
      Then delivery costs $5.00
      And my order total is $52.50

    Scenario: Downgrade from express to paid standard shipping
      Given my cart subtotal is $32.75
      When I choose express shipping
      Then delivery costs $12.00
      When I choose standard shipping
      Then delivery costs $5.00
      And my order total is $37.75

    Scenario: Downgrade from express to free standard shipping
      Given my cart subtotal is $50.00
      When I choose express shipping
      Then my order total is $62.00
      When I choose standard shipping
      Then delivery costs $0.00
      And my order total is $50.00

  Rule: Express shipping costs $12.00 even when standard shipping is free
    Scenario: Upgrade to express shipping
      Given my cart subtotal is $65.25
      When I choose standard shipping
      And I choose express shipping
      Then delivery costs $12.00
      And my order total is $77.25

    Scenario: Upgrade from paid standard shipping without charging both fees
      Given my cart subtotal is $49.99
      When I choose standard shipping
      Then my order total is $54.99
      When I choose express shipping
      Then delivery costs $12.00
      And my order total is $61.99

    Scenario: Choose express shipping directly
      Given my cart subtotal is $125.80
      When I choose express shipping
      Then delivery costs $12.00
      And my order total is $137.80

    Scenario: Reselecting express shipping does not add a second fee
      Given my cart subtotal is $18.40
      When I choose express shipping
      And I choose express shipping
      Then delivery costs $12.00
      And my order total is $30.40

  Rule: Store pickup is always free
    Scenario: Switch from paid shipping to store pickup
      Given my cart subtotal is $24.50
      When I choose standard shipping
      And I choose store pickup
      Then delivery costs $0.00
      And my order total is $24.50

    Scenario: Switch from express shipping to store pickup
      Given my cart subtotal is $89.35
      When I choose express shipping
      Then my order total is $101.35
      When I choose store pickup
      Then delivery costs $0.00
      And my order total is $89.35

    Scenario: Choose store pickup directly
      Given my cart subtotal is $14.25
      When I choose store pickup
      Then delivery costs $0.00
      And my order total is $14.25

    Scenario: Switch back to paid delivery after choosing store pickup
      Given my cart subtotal is $24.50
      When I choose store pickup
      Then my order total is $24.50
      When I choose standard shipping
      Then delivery costs $5.00
      And my order total is $29.50
