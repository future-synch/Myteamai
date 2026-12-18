Feature: fn_register_applicant — basic path
  As the orchestrator fn_register_applicant()
  I want the basic path to register, skip matching, compose a fixed welcome and create a Gmail draft
  So that a minimally-captured applicant is onboarded end-to-end without
    forcing property matching, brochure lookup or any AI call

  # =====================================================================
  # DRAFT for John's review. Not READY. Not signed off by Olesya.
  # =====================================================================
  # Source: Jira FS-79 (Sprint 5, epic FS-77, depends on FS-78).
  # Also draws on Confluence A-6 (page 101023745, DRAFT) and FS-78 (ADR,
  # PROPOSED). Full-path orchestration continues to be covered by
  # tests/features/fs55_orchestration_brochure.feature and
  # tests/features/fs55_failure_isolation.feature — this file adds the
  # basic path alongside and asserts regression of the full path.
  #
  # Proposed names (John to confirm):
  #   - basic                                   bool kwarg to fn_register_applicant(),
  #                                             default false — preserves current full behaviour
  #   - "skipped_basic_registration"            value of the response "matching" field on the basic path
  #   - registration_mode                       response field; "basic" or "full"
  #   - fixed basic welcome                     static welcome text — no AI call, no property content
  #
  # OPEN ADR rows (FS-78 PROPOSED, nine rows unanswered: B3, B5, B6, B7,
  # B8, C1, C2, D2, D5). Row C1 governs the welcome wording — this file
  # asserts only what the FS-79 ticket states (first name, welcome to
  # Curtis Sloane, contact within 48 hours, no placeholder text, no
  # property content, no AI call). Anything more — agent name, phone
  # number, signature, sign-off — is not asserted; those are OPEN: C1.

  Background:
    Given the five delegates are replaced by recording spies
    And the fake HubSpot client is bound to the DEV_PORTAL_ID

  # =====================================================
  # SECTION 1: Basic path — step order and what is skipped
  # =====================================================

  Scenario: Basic path calls register_applicant_in_hubspot with basic true
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs in basic mode with dispatch false
    Then register_applicant_in_hubspot was called once
    And register_applicant_in_hubspot was called with basic true

  Scenario: Basic path never asks HubSpot for matching listings
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs in basic mode with dispatch false
    Then no listings are fetched from HubSpot
    And matching was not called

  Scenario: Basic path never asks the brochure source
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs in basic mode with dispatch false
    Then the brochure source was not asked
    And no Google Drive client is constructed

  Scenario: Basic path composes the welcome from a fixed template, without an AI call
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs in basic mode with dispatch false
    Then fn_generate_welcome was not called
    And no request is made to the Claude API
    And no tokens are recorded against the workspace budget
    And the welcome text is produced from the fixed basic template

  Scenario: Basic path produces the fixed welcome before create_draft is called
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs in basic mode with dispatch true
    Then the fixed welcome is composed before create_draft is called

  # =====================================================
  # SECTION 2: The fixed basic welcome
  # =====================================================
  # Row C1 of FS-78 is OPEN. These assertions cover only what the ticket
  # states. Agent name, phone number, signature and sign-off are OPEN: C1
  # and are not asserted.

  Scenario: The welcome addresses the applicant by first name
    Given registration succeeds for an applicant with full_name "Sarah Chen"
    When fn_register_applicant runs in basic mode with dispatch false
    Then the composed welcome names the applicant as "Sarah"
    And the composed welcome does not include the applicant's surname alone

  Scenario: The welcome is a warm welcome to Curtis Sloane
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs in basic mode with dispatch false
    Then the composed welcome states that the applicant is welcomed to Curtis Sloane
    And the tone is warm rather than transactional

  Scenario: The welcome promises contact within 48 hours
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs in basic mode with dispatch false
    Then the composed welcome states that the applicant will be contacted within 48 hours to discuss their requirements

  Scenario: The welcome has no placeholder text left in it
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs in basic mode with dispatch false
    Then the composed welcome contains no handlebar-style placeholders like "{{first_name}}"
    And the composed welcome contains no "TBD", "TODO", "lorem ipsum" or angle-bracket placeholders
    And every token the template declares is populated

  Scenario: The welcome contains no property content
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs in basic mode with dispatch false
    Then the composed welcome names no property address
    And the composed welcome names no property price
    And the composed welcome contains no brochure link or button

  Scenario: The fixed welcome is independent of the payload beyond the first name
    Given registration succeeds for two applicants with the same first name but different everything else
    When fn_register_applicant runs in basic mode with dispatch false for each applicant
    Then the composed welcome body is identical for both applicants, apart from the first name

  # =====================================================
  # SECTION 3: Response envelope — basic path
  # =====================================================
  # Matching is stated in the response as skipped, not as an empty list.

  Scenario: The response names the mode and the skipped matching step
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs in basic mode with dispatch false
    Then the response status is ok
    And the response includes registration_mode "basic"
    And the response includes matching set to "skipped_basic_registration"
    And the response does not include an empty matches list that could be read as "no matches"

  Scenario: The applicant id and the welcome draft are returned on the basic path
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs in basic mode with dispatch false
    Then the applicant id is returned
    And the welcome draft is returned
    And no brochure link is returned

  # =====================================================
  # SECTION 4: Dispatch gating — Gmail draft only, never sent
  # =====================================================
  # Reuses FS-55 §"No draft is created when dispatch is false" wording.
  # dispatch gates ONLY the Gmail draft step; it never sends.

  Scenario: No draft is created when dispatch is false on the basic path
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs in basic mode with dispatch false
    Then the response status is ok
    And the welcome draft is returned
    And draft creation was not called
    And no draft reference is returned

  Scenario: A draft is created exactly once when dispatch is true on the basic path
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs in basic mode with dispatch true
    Then the response status is ok
    And draft creation was called once
    And a draft reference is returned

  Scenario: A Gmail draft is created, never sent, on the basic path
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs in basic mode with dispatch true
    Then draft creation was called with transport "gmail"
    And no mail is sent by the orchestrator
    And no "sent" state is recorded against the draft

  Scenario: No HubSpot email activity is created on the basic path
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs in basic mode with dispatch true
    Then no email activity is written to HubSpot
    And no engagement record is created against the contact

  Scenario: A Gmail draft failure on the basic path keeps the registration and the welcome text
    Given registration succeeds for the submitted applicant
    And draft creation raises an error
    When fn_register_applicant runs in basic mode with dispatch true
    Then the response status is ok
    And the applicant id is returned
    And the welcome draft is returned
    And the first error starts with DRAFT_FAILED
    And no draft reference is returned

  # =====================================================
  # SECTION 5: Failure isolation on the basic path
  # =====================================================

  Scenario: A validation failure on the basic path calls no delegate beyond validation
    Given registration rejects the payload as invalid in basic mode
    When fn_register_applicant runs in basic mode with dispatch true
    Then the response status is error
    And the error code is VALIDATION_ERROR
    And no applicant id is returned
    And matching was not called
    And the brochure source was not asked
    And composition was not called
    And draft creation was not called

  Scenario: A registration failure on the basic path stops the chain
    Given registration fails with an unexpected error in basic mode
    When fn_register_applicant runs in basic mode with dispatch true
    Then the response status is error
    And the error code is HUBSPOT_SYNC_FAIL
    And no applicant id is returned
    And matching was not called
    And composition was not called
    And draft creation was not called

  # =====================================================
  # SECTION 6: Regression — existing FS-50 and FS-55 paths are unchanged
  # =====================================================
  # The basic flag is a kwarg with default false. The existing scenarios
  # on tests/features/m3_register_applicant_unit.feature and
  # tests/features/fs55_*.feature must still pass as they stand, and the
  # full path must continue to call every delegate that the full path has
  # always called.

  Scenario: fn_register_applicant called with no basic flag runs the full path
    Given registration succeeds for the submitted applicant
    And matching returns 3 listings
    When fn_register_applicant runs with dispatch false and no basic flag supplied
    Then register_applicant_in_hubspot was called with basic false
    And matching was called
    And the composed welcome is the full welcome, not the fixed basic template
    And the response includes registration_mode "full"

  Scenario: fn_register_applicant called with basic false runs the full path
    Given registration succeeds for the submitted applicant
    And matching returns 3 listings
    When fn_register_applicant runs with basic false and dispatch false
    Then register_applicant_in_hubspot was called with basic false
    And matching was called
    And the brochure source was asked
    And composition was called
    And the response includes registration_mode "full"

  Scenario: The existing FS-50 full-path unit scenarios continue to pass unchanged
    Given the FS-50 unit scenarios on tests/features/m3_register_applicant_unit.feature are loaded
    When the FS-50 unit suite is run
    Then every scenario passes
    And no scenario references the basic flag or any basic-mode field

  Scenario: The existing FS-55 orchestration scenarios continue to pass unchanged
    Given the FS-55 scenarios on tests/features/fs55_orchestration_brochure.feature and tests/features/fs55_failure_isolation.feature are loaded
    When the FS-55 suites are run
    Then every scenario passes
    And no scenario references the basic flag or any basic-mode field

  # =====================================================
  # SECTION 7: Suite hygiene on the basic path
  # =====================================================

  Scenario: The basic-path suite makes no live HubSpot, Gmail or Claude calls
    When the basic-path suite is run
    Then every HubSpot interaction is served by the fake client
    And no request is made to any mail provider
    And no request is made to the Claude API
    And no outbound network request is made
