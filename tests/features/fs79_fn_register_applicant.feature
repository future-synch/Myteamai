Feature: fn_register_applicant — one flow, decided by the data
  As the orchestrator fn_register_applicant()
  I want to register, then let the data decide whether to match and draft
  So that a minimally-captured applicant and a fully-briefed applicant
    both run through the same orchestrator, with matching, brochure
    lookup and the normal welcome enabled only when the data supports them

  # =====================================================================
  # DRAFT, revised 18 December 2026. Not READY. Not signed off by Olesya.
  # =====================================================================
  # Source: Jira FS-79 (Sprint 5, epic FS-77, depends on FS-78) as updated
  # 18 Dec 2026 — one registration mode replaces the earlier two. Decision
  # record: Confluence page 104464386 (not yet signed off by Olesya).
  # The orchestrator's behaviour is now data-decided: when BOTH budget and
  # beds_required are supplied, it runs matching, brochure lookup and the
  # normal FS-55 welcome; when either is missing, it skips matching and
  # brochure and drafts a fixed 48-hour welcome (Olesya's Q25 minimum for
  # matching, page 51216392, 17 August). There is no `basic` kwarg, no
  # separate function, and no `registration_mode` field in the response.
  # Full-path orchestration continues to be covered by
  # tests/features/fs55_orchestration_brochure.feature and
  # tests/features/fs55_failure_isolation.feature — those pages still
  # apply when both criteria are supplied and are not edited by this
  # ticket.
  #
  # Settled by the revision (18 Dec 2026):
  #   - One flow, decided by the data. No `basic` kwarg, no separate function.
  #   - No `registration_mode` response field.
  #   - Matching skipped is stated in the response, not an empty match list.
  #   - Gmail draft only, never sent, no HubSpot email activity
  #     (existing decision, repeated here for emphasis).
  #   - `dispatch` gates only the draft step.
  #
  # Still OPEN (do not resolve here):
  #   - Fixed-welcome wording — ADR row C1. This file asserts only what the
  #     ticket states (first name, warm welcome to Curtis Sloane, 48-hour
  #     commitment, no placeholder text, no property content, no AI call).
  #     Anything more — agent name, phone, signature, sign-off — is OPEN: C1
  #     and is not asserted.
  #   - Shape of the differences field (shared OPEN with the unit file).
  #   - Tenant 149305651 vs the repo's DEV_PORTAL_ID (shared OPEN).
  #   - Feature-file binding guard — fails until FS-88 adds a step
  #     definition file that binds this feature.

  Background:
    Given the five delegates are replaced by recording spies
    And the fake HubSpot client is bound to the DEV_PORTAL_ID

  # =====================================================
  # SECTION 1: Flow selection by data
  # =====================================================
  # BOTH budget and beds_required supplied → matching, brochure lookup,
  # normal FS-55 welcome, create_draft. Either one missing → skip matching
  # and brochure, draft the fixed 48-hour welcome, create_draft.

  Scenario: Budget and beds both supplied — matching runs
    Given registration succeeds for an applicant with budget and beds_required supplied
    And matching returns 3 listings
    When fn_register_applicant runs with dispatch false
    Then register_applicant_in_hubspot was called once
    And matching was called
    And the brochure source was asked
    And the composed welcome is the normal FS-55 welcome, not the fixed template

  Scenario: Budget and beds supplied with nothing else — still matches
    Given registration succeeds for an applicant with only email, name, phone, budget and beds_required supplied
    And matching returns 3 listings
    When fn_register_applicant runs with dispatch false
    Then matching was called
    And the brochure source was asked
    And the composed welcome is the normal FS-55 welcome, not the fixed template

  Scenario: Budget missing — matching is skipped
    Given registration succeeds for an applicant with beds_required supplied and budget absent
    When fn_register_applicant runs with dispatch false
    Then matching was not called
    And the brochure source was not asked
    And the composed welcome is produced from the fixed 48-hour template

  Scenario: Beds missing — matching is skipped
    Given registration succeeds for an applicant with budget supplied and beds_required absent
    When fn_register_applicant runs with dispatch false
    Then matching was not called
    And the brochure source was not asked
    And the composed welcome is produced from the fixed 48-hour template

  Scenario: Neither supplied — matching is skipped
    Given registration succeeds for an applicant with budget and beds_required both absent
    When fn_register_applicant runs with dispatch false
    Then matching was not called
    And the brochure source was not asked
    And the composed welcome is produced from the fixed 48-hour template

  Scenario: Budget only — matching is skipped
    Given registration succeeds for an applicant with budget supplied and no other optional field supplied
    When fn_register_applicant runs with dispatch false
    Then matching was not called
    And the brochure source was not asked
    And the composed welcome is produced from the fixed 48-hour template

  Scenario: Beds only — matching is skipped
    Given registration succeeds for an applicant with beds_required supplied and no other optional field supplied
    When fn_register_applicant runs with dispatch false
    Then matching was not called
    And the brochure source was not asked
    And the composed welcome is produced from the fixed 48-hour template

  Scenario: Every field supplied — matching runs, regression
    Given registration succeeds for an applicant with every supported field populated
    And matching returns 3 listings
    When fn_register_applicant runs with dispatch false
    Then register_applicant_in_hubspot was called once
    And matching was called
    And the brochure source was asked
    And the composed welcome is the normal FS-55 welcome, not the fixed template

  # =====================================================
  # SECTION 2: Guards — AI, matching and brochure stay off when skipped
  # =====================================================

  Scenario: No request is made to the Claude API when matching is skipped
    Given registration succeeds for an applicant with budget absent
    When fn_register_applicant runs with dispatch false
    Then fn_generate_welcome was not called
    And no request is made to the Claude API
    And no tokens are recorded against the workspace budget

  Scenario: No listings are fetched from HubSpot when matching is skipped
    Given registration succeeds for an applicant with beds_required absent
    When fn_register_applicant runs with dispatch false
    Then no listings are fetched from HubSpot
    And no Google Drive client is constructed

  # =====================================================
  # SECTION 3: The fixed 48-hour welcome
  # =====================================================
  # Row C1 of FS-78 is OPEN. These assertions cover only what the ticket
  # states. Agent name, phone number, signature and sign-off are OPEN: C1
  # and are not asserted. The fixed welcome is composed when matching is
  # skipped — that is, whenever budget or beds_required is missing.

  Scenario: The fixed welcome addresses the applicant by first name
    Given registration succeeds for an applicant with full_name "Sarah Chen" and budget absent
    When fn_register_applicant runs with dispatch false
    Then the composed welcome names the applicant as "Sarah"
    And the composed welcome does not include the applicant's surname alone

  Scenario: The fixed welcome is a warm welcome to Curtis Sloane
    Given registration succeeds for an applicant with beds_required absent
    When fn_register_applicant runs with dispatch false
    Then the composed welcome states that the applicant is welcomed to Curtis Sloane
    And the tone is warm rather than transactional

  Scenario: The fixed welcome promises contact within 48 hours
    Given registration succeeds for an applicant with budget absent
    When fn_register_applicant runs with dispatch false
    Then the composed welcome states that the applicant will be contacted within 48 hours to discuss their requirements

  Scenario: The fixed welcome has no placeholder text left in it
    Given registration succeeds for an applicant with beds_required absent
    When fn_register_applicant runs with dispatch false
    Then the composed welcome contains no handlebar-style placeholders like "{{first_name}}"
    And the composed welcome contains no "TBD", "TODO", "lorem ipsum" or angle-bracket placeholders
    And every token the template declares is populated

  Scenario: The fixed welcome contains no property content
    Given registration succeeds for an applicant with budget absent
    When fn_register_applicant runs with dispatch false
    Then the composed welcome names no property address
    And the composed welcome names no property price
    And the composed welcome contains no brochure link or button

  Scenario: The fixed welcome is independent of the payload beyond the first name
    Given registration succeeds for two applicants with the same first name but different everything else, budget absent for both
    When fn_register_applicant runs with dispatch false for each applicant
    Then the composed welcome body is identical for both applicants, apart from the first name

  # =====================================================
  # SECTION 4: Response envelope
  # =====================================================
  # Matching-skipped is stated in the response, not as an empty match
  # list. There is no `registration_mode` field on the response.

  Scenario: The response states that matching was skipped when a criterion is missing
    Given registration succeeds for an applicant with budget absent
    When fn_register_applicant runs with dispatch false
    Then the response status is ok
    And the response states that matching was skipped
    And the response does not include an empty matches list that could be read as "no matches"

  Scenario: The response does not include a registration_mode field
    Given registration succeeds for an applicant with budget absent
    When fn_register_applicant runs with dispatch false
    Then the response status is ok
    And the response has no registration_mode field

  Scenario: The applicant id and the welcome draft are returned when matching is skipped
    Given registration succeeds for an applicant with budget absent
    When fn_register_applicant runs with dispatch false
    Then the applicant id is returned
    And the welcome draft is returned
    And no brochure link is returned

  Scenario: The match results are returned when both criteria are supplied
    Given registration succeeds for an applicant with budget and beds_required supplied
    And matching returns 3 listings
    When fn_register_applicant runs with dispatch false
    Then the response status is ok
    And the response reports that matching ran
    And the response contains the 3 match results

  # =====================================================
  # SECTION 5: Address passthrough
  # =====================================================
  # Address fields supplied to fn_register_applicant are passed to
  # register_applicant_in_hubspot unchanged — the orchestrator never
  # mutates them. Behaviour inside register_applicant_in_hubspot is
  # covered by the unit feature.

  Scenario: Address fields reach register_applicant_in_hubspot unchanged
    Given registration succeeds for an applicant with address "8 Portland Road", city "London" and country "United Kingdom"
    When fn_register_applicant runs with dispatch false
    Then register_applicant_in_hubspot was called with address "8 Portland Road"
    And register_applicant_in_hubspot was called with city "London"
    And register_applicant_in_hubspot was called with country "United Kingdom"
    And the orchestrator did not add, drop or mutate any address field

  # =====================================================
  # SECTION 6: Dispatch gating — Gmail draft only, never sent
  # =====================================================
  # Reuses FS-55 §"No draft is created when dispatch is false" wording.
  # dispatch gates ONLY the Gmail draft step; it never sends.

  Scenario: No draft is created when dispatch is false
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs with dispatch false
    Then the response status is ok
    And the welcome draft is returned
    And draft creation was not called
    And no draft reference is returned

  Scenario: A draft is created exactly once when dispatch is true
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs with dispatch true
    Then the response status is ok
    And draft creation was called once
    And a draft reference is returned

  Scenario: A Gmail draft is created, never sent
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs with dispatch true
    Then draft creation was called with transport "gmail"
    And no mail is sent by the orchestrator
    And no "sent" state is recorded against the draft

  Scenario: No HubSpot email activity is created
    Given registration succeeds for the submitted applicant
    When fn_register_applicant runs with dispatch true
    Then no email activity is written to HubSpot
    And no engagement record is created against the contact

  Scenario: A Gmail draft failure keeps the registration and the welcome text
    Given registration succeeds for the submitted applicant
    And draft creation raises an error
    When fn_register_applicant runs with dispatch true
    Then the response status is ok
    And the applicant id is returned
    And the welcome draft is returned
    And the first error starts with DRAFT_FAILED
    And no draft reference is returned

  # =====================================================
  # SECTION 7: Failure isolation
  # =====================================================

  Scenario: A validation failure calls no delegate beyond validation
    Given registration rejects the payload as invalid
    When fn_register_applicant runs with dispatch true
    Then the response status is error
    And the error code is VALIDATION_ERROR
    And no applicant id is returned
    And matching was not called
    And the brochure source was not asked
    And composition was not called
    And draft creation was not called

  Scenario: A registration failure stops the chain
    Given registration fails with an unexpected error
    When fn_register_applicant runs with dispatch true
    Then the response status is error
    And the error code is HUBSPOT_SYNC_FAIL
    And no applicant id is returned
    And matching was not called
    And composition was not called
    And draft creation was not called

  # =====================================================
  # SECTION 8: Suite hygiene
  # =====================================================

  Scenario: The orchestrator suite makes no live HubSpot, Gmail or Claude calls
    When the orchestrator suite is run
    Then every HubSpot interaction is served by the fake client
    And no request is made to any mail provider
    And no request is made to the Claude API
    And no outbound network request is made
