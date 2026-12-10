@batch
Feature: Batch addition
  Add multiple amounts in a single step, using either a table or a JSON list.

  Scenario Outline: Add a table of deposits
    Given I enter <balance>
    When I add the amounts in the table
      | label          | amount   |
      | cash\|coins    | <cash>   |
      | bank\\transfer | <bank>   |
      | gift\ncard     | <gift>   |
    Then the total is <total>
    And the recorded table is
      """json
      [
        ["label", "amount"],
        ["cash|coins", "<cash>"],
        ["bank\\transfer", "<bank>"],
        ["gift\ncard", "<gift>"]
      ]
      """

    @empty_balance
    Examples: Start at zero
      | balance | cash | bank | gift | total |
      |       0 |    3 |    4 |    5 |    12 |
      |       0 |    1 |    1 |    1 |     3 |

    @existing_balance
    Examples: Start with a balance
      | balance | cash | bank | gift | total |
      |      10 |    3 |    4 |    5 |    22 |

  Scenario Template: Add a JSON list of deposits
    Given I enter <balance>
    When I add the amounts in the JSON list
      ```json
      [<first>, <second>]
      ```
    Then the total is <total>

    Scenarios: Deposit pairs
      | balance | first | second | total |
      |       5 |     7 |     10 |    22 |
      |       9 |     0 |      1 |    10 |
