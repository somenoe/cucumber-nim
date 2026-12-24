Feature: Starting balances
  The calculator can start with a balance and apply an optional credit.

  Background: Open the calculator with a balance
    Given I enter 10

  @credit
  Rule: A credit increases the starting balance
    Background: Apply the credit
      Given I add 2

    @smoke
    Example: Add two deposits after the credit
      When I add 3
      And I add 4
      Then the total is 19
      But the total is not 17

  Rule: Without a credit only deposits count
    Scenario: Add two deposits to the starting balance
      # Asterisks read like bullets for a list of steps.
      * I add 3
      * I add 4
      Then the total is 17
