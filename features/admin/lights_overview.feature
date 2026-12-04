Feature: Admin Lights Overview
  As an operator responsible for a running application
  I want one page listing every light and what it is currently doing
  So that I can tell at a glance which dependencies are broken and why

  Background:
    Given an admin panel backed by a persistent data store

  Rule: The panel lists every registered light, worst first

    Scenario: Lights are ordered red, then yellow, then green
      Given the following lights exist:
        | Name              | Color  |
        | Audit Logging     | green  |
        | Payment Gateway   | red    |
        | Social Media      | yellow |
        | Backup Service    | green  |
      When I visit the lights page
      Then the lights are listed in this order:
        | Payment Gateway |
        | Social Media    |
        | Audit Logging   |
        | Backup Service  |

    Scenario: Lights of the same color are ordered by name
      Given the following lights exist:
        | Name            | Color |
        | Payment Gateway | red   |
        | Cache Layer     | red   |
      When I visit the lights page
      Then the lights are listed in this order:
        | Cache Layer     |
        | Payment Gateway |

    Scenario: Each color is counted, with its share of all lights as a tooltip
      Given the following lights exist:
        | Name            | Color  |
        | Payment Gateway | red    |
        | Social Media    | yellow |
        | Cache Layer     | green  |
        | Backup Service  | green  |
      When I visit the lights page
      Then the color chips read:
        | color  | label | title         | screen reader   |
        | all    | All 4 |               |                 |
        | red    | 1     | 25% of lights | , 25% of lights |
        | yellow | 1     | 25% of lights | , 25% of lights |
        | green  | 2     | 50% of lights | , 50% of lights |

    Scenario: A distribution bar under the counts splits into each color's share of all lights
      Given the following lights exist:
        | Name            | Color |
        | Payment Gateway | red   |
        | Cache Layer     | green |
        | Backup Service  | green |
        | Audit Logging   | green |
      When I visit the lights page
      Then the distribution shows:
        | red   | 25 |
        | green | 75 |

    Scenario: The distribution bar keeps showing every light while the list is filtered
      Given the following lights exist:
        | Name            | Color |
        | Payment Gateway | red   |
        | Cache Layer     | green |
      When I visit the lights page
      And I filter the lights by green
      Then the distribution shows:
        | red   | 50 |
        | green | 50 |

    Scenario: The distribution bar takes each color's rounded-up share even when the shares exceed 100%
      Given the following lights exist:
        | Name            | Color  |
        | Payment Gateway | red    |
        | Search Index    | yellow |
        | Cache Layer     | green  |
      When I visit the lights page
      Then the distribution shows:
        | red    | 34 |
        | yellow | 34 |
        | green  | 34 |

    Scenario: Percentages round up so a single light is never reported as zero percent
      Given 200 green lights exist
      And a red light "Payment Gateway" exists
      When I visit the lights page
      Then the red percentage is 1

  Rule: The color counts filter the list to one color at a time

    Scenario: Filtering by a color lists only that color and keeps every count
      Given the following lights exist:
        | Name            | Color |
        | Payment Gateway | red   |
        | Cache Layer     | green |
        | Backup Service  | green |
      When I visit the lights page
      And I filter the lights by green
      Then the lights are listed in this order:
        | Backup Service |
        | Cache Layer    |
      And the green filter is active
      And the counts are:
        | red    | 1 |
        | yellow | 0 |
        | green  | 2 |

    Scenario Outline: A locked light is filtered by the color it is locked to
      Given a <other> light "checkout" exists
      And light "checkout" is locked to <color>
      And a <other> light "billing" exists
      When I visit the lights page
      And I filter the lights by <color>
      Then the lights are listed in this order:
        | checkout |

      Examples:
        | color | other |
        | red   | green |
        | green | red   |

    Scenario: Choosing the active filter again shows every light
      Given the following lights exist:
        | Name            | Color |
        | Payment Gateway | red   |
        | Cache Layer     | green |
      When I visit the lights page
      And I filter the lights by green
      And I filter the lights by green
      Then the lights are listed in this order:
        | Payment Gateway |
        | Cache Layer     |
      And no color filter is active

    Scenario: Showing all lights clears the filter
      Given the following lights exist:
        | Name            | Color |
        | Payment Gateway | red   |
        | Cache Layer     | green |
      When I visit the lights page
      And I select light "Cache Layer"
      And I filter the lights by red
      And I show all lights
      Then the lights are listed in this order:
        | Payment Gateway |
        | Cache Layer     |
      And no color filter is active
      And the detail pane shows light "Cache Layer"

    Scenario: Filtering before selecting a light shows the first light of that color
      Given the following lights exist:
        | Name            | Color |
        | Payment Gateway | red   |
        | Cache Layer     | green |
      When I visit the lights page
      And I filter the lights by green
      Then the detail pane shows light "Cache Layer"

    Scenario: Selecting a light keeps the filter
      Given the following lights exist:
        | Name            | Color |
        | Payment Gateway | red   |
        | Cache Layer     | green |
        | Backup Service  | green |
      When I visit the lights page
      And I filter the lights by green
      And I select light "Cache Layer"
      Then the detail pane shows light "Cache Layer"
      And the lights are listed in this order:
        | Backup Service |
        | Cache Layer    |

    Scenario: A selected light stays in the detail pane when the filter hides its row
      Given the following lights exist:
        | Name            | Color |
        | Payment Gateway | red   |
        | Cache Layer     | green |
      When I visit the lights page
      And I select light "Payment Gateway"
      And I filter the lights by green
      Then the lights are listed in this order:
        | Cache Layer |
      And the detail pane shows light "Payment Gateway"
      And no light is marked current

    Scenario: A filter that matches no light says so and offers to clear it
      Given the following lights exist:
        | Name            | Color |
        | Payment Gateway | red   |
        | Cache Layer     | green |
      When I visit the lights page
      And I select light "Cache Layer"
      And I filter the lights by yellow
      Then I see "No lights match"
      And no lights are listed
      When I clear the filters
      Then the lights are listed in this order:
        | Payment Gateway |
        | Cache Layer     |
      And no color filter is active
      And the detail pane shows light "Cache Layer"

  Rule: A selected light's detail shows its place in the list and a way back to it

    Scenario: The detail screen counts the light's place among the listed lights
      Given the following lights exist:
        | Name            | Color |
        | Payment Gateway | red   |
        | Cache Layer     | green |
        | Backup Service  | green |
      When I visit the lights page
      And I select light "Backup Service"
      Then the detail screen shows position "2 of 3"

    Scenario: The detail screen counts only the lights the filter lists
      Given the following lights exist:
        | Name            | Color |
        | Payment Gateway | red   |
        | Cache Layer     | green |
        | Backup Service  | green |
      When I visit the lights page
      And I filter the lights by green
      And I select light "Backup Service"
      Then the detail screen shows position "1 of 2"

    Scenario: A light the filter hides has no place to count
      Given the following lights exist:
        | Name            | Color |
        | Payment Gateway | red   |
        | Cache Layer     | green |
      When I visit the lights page
      And I select light "Payment Gateway"
      And I filter the lights by green
      Then the detail screen shows no position

    Scenario: Going back from the detail screen returns to the list
      Given the following lights exist:
        | Name            | Color |
        | Payment Gateway | red   |
        | Cache Layer     | green |
      When I visit the lights page
      And I select light "Cache Layer"
      And I go back to the lights
      Then I am on the list screen
      And no color filter is active

    Scenario: Going back from the detail screen keeps the filter
      Given the following lights exist:
        | Name            | Color |
        | Payment Gateway | red   |
        | Cache Layer     | green |
      When I visit the lights page
      And I select light "Payment Gateway"
      And I filter the lights by green
      And I go back to the lights
      Then I am on the list screen
      And the green filter is active
      And the lights are listed in this order:
        | Cache Layer |

  Rule: Each row says in a few words what the light is doing, when there is something to say

    Scenario: An unlocked green light's row has nothing to add
      Given a light "checkout" exists
      When I visit the lights page
      Then the row for light "checkout" has no note

    Scenario Outline: A locked light's row says which color it is pinned to
      Given a light "checkout" exists
      And light "checkout" is locked to <color>
      When I visit the lights page
      Then the row for light "checkout" reads "pinned <color>"

      Examples:
        | color |
        | green |
        | red   |

    Scenario: A red light's row counts down to its next retry
      Given a light "checkout" configured with:
        | Cool Off Time | 60 seconds |
      And light "checkout" has recorded:
        | Breached At | 5s ago |
      When I visit the lights page
      Then the row for light "checkout" reads "retry in 0m 55s"

    Scenario: A yellow light's row says how long it has been probing for recovery
      Given a light "checkout" configured with:
        | Cool Off Time | 60 seconds |
      And light "checkout" has recorded:
        | Breached At | 90s ago |
      When I visit the lights page
      Then the row for light "checkout" reads "probing for 30s"

  Rule: An empty panel explains itself rather than showing a blank page

    Scenario: No lights are registered
      Given no lights exist
      When I visit the lights page
      Then I see "No lights found"
      And I am told to check that the admin uses the same data store as the application
      And I see no color counts
      And I see no distribution

    # A system with no lights still renders - it is configured, just idle.
    Scenario: A configured system has no lights of its own
      Given a system "Analytics" is configured
      And no lights in system "Analytics" exist
      When I visit the lights page for system "Analytics"
      Then I see "No lights found"

  Rule: A card explains the light's state in words, not just color

    Scenario Outline: A light with no recorded error is described by its color
      Given a <color> light "checkout" exists
      When I visit the lights page
      Then the card for light "checkout" is titled "<title>"
      And its message is "<message>"
      And its comment is "<comment>"

      Examples:
        | color  | title   | message           | comment             |
        | green  | Healthy | No recent errors  | Operating normally  |

      Examples:
        | color  | title            | message          | comment                                 |
        | yellow | Testing Recovery | Not available    | Recovery started: awaiting test traffic |

    Scenario Outline: A locked light reports the override
      Given a light "checkout" exists
      And light "checkout" is locked to <color>
      When I visit the lights page
      Then the card for light "checkout" is titled "<title>"
      And its message is "<message>"
      And its comment is "<comment>"

      Examples:
        | color | title          | message                        | comment                                  |
        | green | Forced Healthy | Light manually locked to green | Override active - all requests processed |

      Examples:
        | color | title      | message                      | comment                                |
        | red   | Locked Red | Light manually locked to red | Override active - all requests blocked |

    Scenario: A red light shows its last error while it cools off
      Given a red light "checkout" exists
      And light "checkout" last failed with "Timed out"
      When I visit the lights page
      Then the card for light "checkout" is titled "Last Error"
      And its message is "RuntimeError: Timed out"
      And its comment is "Will attempt recovery after cooling period"

    Scenario: A red light that failed its recovery probe still shows a card instead of crashing
      Given a light "checkout" configured with:
        | Cool Off Time | 1 second |
      And light "checkout" enters yellow state
      And a request to light "checkout" fails
      When I visit the lights page
      Then the card for light "checkout" is titled "Last Error"
      And its message is "Not available"

    Scenario: A light locked to red keeps showing its last error
      Given a red light "checkout" exists
      And light "checkout" last failed with "Timed out"
      And light "checkout" is locked to red
      When I visit the lights page
      Then the card for light "checkout" is titled "Last Error"
      And its message is "RuntimeError: Timed out"
      And its comment is "Override active - all requests blocked"

    Scenario: A yellow light keeps showing its last error while awaiting test traffic
      Given a yellow light "checkout" exists
      And light "checkout" last failed with "Timed out"
      When I visit the lights page
      Then the card for light "checkout" is titled "Testing Recovery"
      And its message is "RuntimeError: Timed out"
      And its comment is "Recovery started: awaiting test traffic"

    Scenario: A yellow light reports its progress towards recovery
      Given a light "checkout" configured with:
        | Recovery Threshold | 2 |
      And light "checkout" enters yellow state
      And light "checkout" last failed with "Timed out"
      And 1 request is made to light "checkout"
      When I visit the lights page
      Then the card for light "checkout" is titled "Testing Recovery"
      And its message is "RuntimeError: Timed out"
      And its comment is "Allowing limited test traffic"

    Scenario: A locked light is labelled as locked
      Given a light "checkout" exists
      And light "checkout" is locked to green
      When I visit the lights page
      Then the card for light "checkout" shows "(Locked)"

  Rule: A third tile shows how the light is recovering, or whether it is locked

    Scenario: A red light counts down to its recovery probe
      Given a light "checkout" configured with:
        | Cool Off Time | 60 seconds |
      And light "checkout" has recorded:
        | Breached At | 5s ago |
      When I visit the lights page
      Then the card for light "checkout" shows recovery in "0m 55s"

    Scenario: A yellow light counts its successful probes towards turning green
      Given a light "checkout" configured with:
        | Recovery Threshold | 2 |
      And light "checkout" enters yellow state
      And 1 request is made to light "checkout"
      When I visit the lights page
      Then the card for light "checkout" reports 1 of 2 probes

    Scenario: An unlocked green light follows live traffic
      Given a light "checkout" exists
      When I visit the lights page
      Then the card for light "checkout" shows the lock as "off"

    Scenario Outline: A locked light shows that it is pinned
      Given a light "checkout" exists
      And light "checkout" is locked to <color>
      When I visit the lights page
      Then the card for light "checkout" shows the lock as "on"

      Examples:
        | color |
        | green |
        | red   |

  Rule: The traffic metric matches the light's traffic control strategy

    # Consecutive-errors lights have no request count, so there is no rate to report.
    Scenario: A light using consecutive errors reports a bare count
      Given a light "checkout" configured with:
        | Traffic Control | Consecutive Errors |
      And light "checkout" has recorded 3 consecutive errors
      When I visit the lights page
      Then the card for light "checkout" reports 3 consecutive failures

    Scenario: A light using error rate reports errors, requests and a percentage
      Given a light "checkout" configured with:
        | Traffic Control | Error Rate |
      And light "checkout" has recorded 4 errors out of 412 requests
      When I visit the lights page
      Then the card for light "checkout" reports an error rate of "1.0%" from 4 errors out of 412 requests

    Scenario: A light using error rate with no requests yet has no rate to report
      Given a light "checkout" configured with:
        | Traffic Control | Error Rate |
      When I visit the lights page
      Then the card for light "checkout" reports no error rate yet

    # Errors age out of the traffic window during cool-off, so a yellow light has nothing current to report.
    Scenario Outline: A yellow light does not measure its traffic while recovering
      Given a light "checkout" configured with:
        | Traffic Control | <traffic control> |
        | Cool Off Time   | 1 second          |
      And light "checkout" enters yellow state
      When I visit the lights page
      Then the card for light "checkout" reports its traffic as not measured while recovering

      Examples:
        | traffic control    |
        | Consecutive Errors |
        | Error Rate         |

  Rule: Last check is the most recent thing that happened to the light

    Scenario Outline: The most recent timestamp across all sources wins
      Given a light "checkout" exists
      And light "checkout" has recorded:
        | Last Error At            | <error>    |
        | Last Success At          | <success>  |
        | Recovery Last Success At | <recovery> |
        | Breached At              | <breached> |
      When I visit the lights page
      Then the card for light "checkout" shows a last check of "<shown>"

      Examples:
        | error   | success | recovery | breached | shown |
        | 2m ago  | 10m ago | -        | -        | 2m    |
        | 10m ago | 2m ago  | -        | -        | 2m    |
        | 10m ago | -       | 2m ago   | -        | 2m    |
        | 10m ago | -       | -        | 2m ago   | 2m    |
        | -       | -       | -        | 10m ago  | 10m   |

    Scenario: A light that has never been called says so
      Given a light "checkout" exists
      And light "checkout" has never been called
      When I visit the lights page
      Then the card for light "checkout" shows a last check of "never"

  Rule: Landing on the panel root takes you somewhere useful

    Scenario: The root redirects to the first configured system
      Given the following systems are configured:
        | Name      |
        | Core      |
        | Analytics |
      When I visit the admin root
      Then I am redirected to the lights page for system "Core"
