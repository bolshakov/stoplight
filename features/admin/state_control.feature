Feature: Admin State Control
  As an operator during an incident
  I want to pin a light open or closed, release it, or forget it entirely
  So that I can override automatic behaviour when I know something the circuit breaker does not

  Background:
    Given an admin panel backed by a persistent data store
    And a light "checkout" exists

  Rule: A light can be pinned to a color

    Scenario: Locking a light green forces traffic through
      Given light "checkout" enters red state
      When I lock light "checkout" to green
      Then light "checkout" is in "locked_green" state
      And I am redirected to light "checkout"

    Scenario: Locking a light red stops traffic
      Given light "checkout" enters green state
      When I lock light "checkout" to red
      Then light "checkout" is in "locked_red" state
      And I am redirected to light "checkout"

    Scenario: Unlocking returns the light to automatic control
      Given light "checkout" is locked to red
      When I unlock light "checkout"
      Then light "checkout" is in "unlocked" state
      And I am redirected to light "checkout"

    # Yellow is a transitional state the breaker owns; it is not something an operator pins.
    Scenario: No other color can be pinned
      When I lock light "checkout" to yellow
      Then the request fails with status 400
      And light "checkout" is in "unlocked" state

    Scenario: Locking a light that does not exist
      When I lock light "does-not-exist" to green
      Then the request fails with status 404

    Scenario: Unlocking a light that does not exist
      When I unlock light "does-not-exist"
      Then the request fails with status 404

  Rule: The actions menu keeps every action in place

    Scenario: Unlock is disabled on an unlocked light
      When I open the actions for light "checkout"
      Then the "Unlock" control is disabled
      And it is marked as disabled to assistive technology
      And it is titled "Not locked"

    Scenario Outline: The lock a light already has is disabled
      Given light "checkout" is locked to <color>
      When I open the actions for light "checkout"
      Then the "<control>" control is disabled
      And it is marked as disabled to assistive technology
      And it is titled "<reason>"

      Examples:
        | color | control    | reason               |
        | green | Lock Green | Already locked green |
        | red   | Lock Red   | Already locked red   |

  Rule: The panel confirms each change it makes

    Scenario: Locking a light green is confirmed
      When I lock light "checkout" to green
      Then I see the toast "checkout locked green"

    Scenario: Locking a light red is confirmed
      When I lock light "checkout" to red
      Then I see the toast "checkout locked red"

    Scenario: Unlocking a light is confirmed
      Given light "checkout" is locked to red
      When I unlock light "checkout"
      Then I see the toast "checkout unlocked"

    Scenario: Removing a light is confirmed
      Given light "checkout" entered red state 2d ago
      When I remove light "checkout"
      Then I see the toast "Light removed"
      And I do not see light "checkout"

  Rule: Bulk recovery only ever opens traffic back up

    # Deliberately asymmetric: one click can rescue every broken dependency, but no click
    # can take the whole application down.
    Scenario: Locking all green rescues every broken light
      Given the following lights exist:
        | Name            | Color  |
        | Payment Gateway | red    |
        | Social Media    | yellow |
        | Cache Layer     | green  |
      When I lock all lights to green
      Then light "Payment Gateway" is in "locked_green" state
      And light "Social Media" is in "locked_green" state

    Scenario: Locking all green is confirmed
      Given the following lights exist:
        | Name            | Color  |
        | Payment Gateway | red    |
        | Social Media    | yellow |
        | Cache Layer     | green  |
      When I lock all lights to green
      Then I see the toast "Broken lights locked green"

    Scenario: Lights that are already green are left alone
      Given a green light "Cache Layer" exists
      When I lock all lights to green
      Then light "Cache Layer" is in "unlocked" state
      And I see the toast "No lights needed locking"

    Scenario: Lights an operator locked are left alone
      Given a red light "Payment Gateway" exists
      And light "checkout" is locked to red
      When I lock all lights to green
      Then light "Payment Gateway" is in "locked_green" state
      And light "checkout" is in "locked_red" state

    Scenario: There is no bulk lockout
      When I lock all lights to red
      Then the request fails with status 400
      And light "checkout" is unchanged

    Scenario: Bulk recovery is scoped to the current system
      Given the following systems are configured:
        | Name      |
        | Core      |
        | Analytics |
      And a red light "Payment Gateway" in system "Core" exists
      And a red light "Event Ingest" in system "Analytics" exists
      When I lock all lights in system "Core" to green
      Then light "Payment Gateway" in system "Core" is in "locked_green" state
      And light "Event Ingest" in system "Analytics" is in "unlocked" state
      And its color is still red

  Rule: A light can be forgotten

    Scenario: Removing a light discards its data and its registration
      Given light "checkout" entered red state 2d ago
      When I remove light "checkout"
      And I visit the lights page
      Then I do not see light "checkout"
      And its stored metrics and state are gone

    # The only destructive action, and the only one that asks first.
    Scenario: Removal asks for confirmation
      When I open the actions for light "checkout"
      Then the "Remove" control asks for confirmation
      And the "Lock Red" control does not ask for confirmation

    Scenario: Removing a light that does not exist
      When I remove light "does-not-exist"
      Then the request fails with status 404

    # The application still calls it, so removing it would only hide a working breaker.
    Scenario: Remove is disabled on a light that ran in the last day
      Given light "checkout" has recorded:
        | Last Success At | 3m ago |
      When I open the actions for light "checkout"
      Then the "Remove" control is disabled
      And it is titled "Ran 3m ago. Remove only lights your code no longer uses."

    Scenario: Removing a light that ran in the last day is refused
      Given light "checkout" has recorded:
        | Last Success At | 3m ago |
      When I remove light "checkout"
      Then the request fails with status 409
      And I am told "Ran 3m ago. Remove only lights your code no longer uses."
      When I visit the lights page
      Then I see light "checkout"

    Scenario: A browser is shown why a removal was refused
      Given light "checkout" has recorded:
        | Last Success At | 3m ago |
      And I use the panel from a browser
      When I remove light "checkout"
      Then I see the error toast "Ran 3m ago. Remove only lights your code no longer uses."
      And I see light "checkout"

    # Removing it would silently drop the lock an operator chose, so unlocking comes first.
    Scenario: Remove is disabled on a locked light
      Given light "checkout" is locked to red
      When I open the actions for light "checkout"
      Then the "Remove" control is disabled
      And it is titled "Locked lights can't be removed. Unlock it first."

    Scenario: Removing a locked light is refused
      Given light "checkout" is locked to green
      When I remove light "checkout"
      Then the request fails with status 409
      And I am told "Locked lights can't be removed. Unlock it first."
      And light "checkout" is in "locked_green" state

    Scenario: A locked light that ran in the last day is refused for its lock
      Given light "checkout" has recorded:
        | Last Success At | 3m ago |
      And light "checkout" is locked to red
      When I open the actions for light "checkout"
      Then the "Remove" control is disabled
      And it is titled "Locked lights can't be removed. Unlock it first."
      When I remove light "checkout"
      Then the request fails with status 409
      And I am told "Locked lights can't be removed. Unlock it first."

    # A long cool-off means no calls reach it for a while, so it can look idle while still in use.
    Scenario: A red light still cooling off cannot be removed
      Given a light "batch-export" configured with:
        | Cool Off Time | 262800 seconds |
      And light "batch-export" entered red state 2d ago
      When I remove light "batch-export"
      Then the request fails with status 409
      And I am told "Red for another 1d. Remove only lights your code no longer uses."
      When I visit the lights page
      Then I see light "batch-export"

    Scenario: A light idle for a day can be removed
      Given light "checkout" has recorded:
        | Last Success At | 1d ago |
      When I remove light "checkout"
      And I visit the lights page
      Then I do not see light "checkout"

    # It is a display, not a registry - the application owns which lights exist.
    Scenario: A removed light comes back when the application registers it again
      Given light "checkout" entered red state 2d ago
      And light "checkout" has been removed
      When the application restarts and registers light "checkout" again
      And I visit the lights page
      Then I see light "checkout"
      And its color is green
