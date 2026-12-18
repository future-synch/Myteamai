Feature: Register an applicant in HubSpot — one registration mode
  As the registration half of fn_register_applicant()
  I want to accept any payload that has email, a name and a phone number
  So that an applicant can be captured with the minimum we know, with
    whatever else is known, under one set of rules

  # =====================================================================
  # DRAFT, revised 18 December 2026. Not READY. Not signed off by Olesya.
  # =====================================================================
  # Source: Jira FS-79 (Sprint 5, epic FS-77, depends on FS-78) as updated
  # 18 Dec 2026 — one registration mode replaces the earlier two. Decision
  # record: Confluence page 104464386 (not yet signed off by Olesya).
  # Also draws on Confluence A-6 (page 101023745, DRAFT) and FS-78 (ADR,
  # PROPOSED). The existing FS-50 unit page (50003970) and FS-55 page
  # (36470787 section 11) are updated where they require more than email,
  # name and phone; the rest of both pages stands. The existing
  # tests/features/m3_register_applicant_unit.feature is NOT edited in
  # this ticket: the required-field and enum rows there that need to
  # change are listed in the comment block at the bottom of this file so
  # that FS-87 can apply them in one place.
  #
  # Settled by the revision (18 Dec 2026):
  #   - One registration mode. No `basic` kwarg, no separate function.
  #   - `source` is an ordinary optional field, written as supplied.
  #   - `type_of_customer` is set to "applicant" by the system on every create.
  #
  # Proposed names (John to confirm):
  #   - mobile_phone                 input payload alias for the mobile number
  #   - mobilephone                  native HubSpot contact property the alias is written to
  #   - address, city, state, zip,   standard HubSpot contact properties written through
  #     country                      unchanged when supplied
  #   - type_of_customer             contact property; written as "applicant" by the system
  #   - differences                  response field; shape OPEN (see below)
  #
  # Still OPEN:
  #   - Shape of the differences field. Code today returns
  #     diff = {field: {"submitted": ..., "existing": ...}}. A-6 proposes
  #     a list [{field, stored, supplied}]. This file asserts "the
  #     difference is reported to the caller" without picking a shape.
  #   - The ticket names "application development tenant 149305651" for
  #     @integration. No existing code or env var points there; the current
  #     DEV_PORTAL_ID resolves to 148226118 in FutureSynch dev. This file
  #     uses 149305651 verbatim per the ticket and OPEN-flags it below.
  #   - Feature-file binding guard (tests/test_every_feature_file_is_bound.py)
  #     fails until FS-87 adds a step-definition file that binds this
  #     feature — expected and called out in the ticket.

  Background:
    Given a fake HubSpot client with no network access
    And the fake client is bound to the DEV_PORTAL_ID
    And the canonical enum constants module is loaded
    And a valid applicant payload with email, a name, and a phone number

  # =====================================================
  # SECTION 1: Required fields — email, a name, phone and/or mobile_phone
  # =====================================================
  # Only email, a name, and at least one of {phone, mobile_phone} are
  # required. Everything else is optional. Missing required fields are
  # reported together, before any HubSpot call.

  Scenario: A valid payload creates the contact
    When the applicant is registered
    Then the registration succeeds
    And the contact is created
    And no listings are fetched from HubSpot

  Scenario Outline: A missing required field is rejected before any HubSpot call
    When the applicant is registered with "<field>" absent
    Then the registration is rejected
    And the error names the field "<field>"
    And no contact is created in HubSpot
    And no HubSpot API call is made at all

    Examples:
      | field     |
      | full_name |
      | email     |

  Scenario: phone absent is accepted when mobile_phone is supplied
    When the applicant is registered with phone absent and mobile_phone supplied
    Then the registration succeeds
    And the mobilephone property on the contact holds the supplied value
    And the phone property on the contact holds no value

  Scenario: mobile_phone absent is accepted when phone is supplied
    When the applicant is registered with mobile_phone absent and phone supplied
    Then the registration succeeds
    And the phone property on the contact holds the supplied value
    And the mobilephone property on the contact holds no value

  Scenario: phone and mobile_phone both absent is rejected
    When the applicant is registered with phone and mobile_phone both absent
    Then the registration is rejected
    And the error names both "phone" and "mobile_phone" as the pair that cannot both be missing
    And no contact is created in HubSpot

  Scenario: Both phone and mobile_phone are written through when supplied
    When the applicant is registered with phone and mobile_phone both supplied
    Then the registration succeeds
    And the phone property on the contact holds the supplied phone
    And the mobilephone property on the contact holds the supplied mobile_phone

  Scenario: All required-field errors are reported together, not one at a time
    When the applicant is registered with full_name, email, phone and mobile_phone all absent
    Then the registration is rejected
    And the error names every missing field together
    And the agent is not required to resubmit three times

  # =====================================================
  # SECTION 2: Everything else is optional
  # =====================================================
  # Per the 18 Dec revision, no field outside {email, name, phone/mobile}
  # is required. Each former-required field now has a scenario showing
  # the registration succeeds without it. Any combination of optional
  # fields is accepted — no field becomes required because of what any
  # other field holds.

  Scenario Outline: Registration succeeds with "<field>" absent
    When the applicant is registered with "<field>" absent and only email, name and phone supplied
    Then the registration succeeds
    And the contact is created
    And the "<field>" property on the contact holds no value

    Examples:
      | field             |
      | budget            |
      | beds_required     |
      | property_types    |
      | financing_status  |
      | preferred_channel |
      | source            |

  Scenario: An optional field left empty is not an error and is not written
    When the applicant is registered with an empty budget and only email, name and phone otherwise supplied
    Then the registration succeeds
    And the contact is created
    And the budget property on the contact holds no value

  Scenario: Budget only — with every other optional field absent — is accepted
    When the applicant is registered with budget supplied and no other optional field supplied
    Then the registration succeeds
    And the budget property on the contact holds the supplied value
    And no other optional property is set on the contact

  Scenario: Beds only — with every other optional field absent — is accepted
    When the applicant is registered with beds_required supplied and no other optional field supplied
    Then the registration succeeds
    And the beds_required property on the contact holds the supplied value
    And no other optional property is set on the contact

  Scenario: Budget and beds with nothing else is accepted
    When the applicant is registered with budget and beds_required supplied and no other optional field supplied
    Then the registration succeeds
    And the budget property on the contact holds the supplied budget
    And the beds_required property on the contact holds the supplied beds
    And no other optional property is set on the contact

  Scenario: An arbitrary combination of optional fields is accepted
    When the applicant is registered with property_types and financing_status supplied and every other optional field absent
    Then the registration succeeds
    And the property_types property on the contact holds the supplied value
    And the financing_status property on the contact holds the supplied value
    And no other optional property is set on the contact

  # =====================================================
  # SECTION 3: Invalid optional values are still rejected
  # =====================================================
  # An optional field that is supplied is still validated against its
  # configured option set. Rejection names the offending field. An empty
  # value is treated as "not supplied" (SECTION 2), not as a bad value.

  Scenario Outline: An invalid value in an optional field is rejected with the field named
    When the applicant is registered with a "<field>" value not in the configured set
    Then the registration is rejected
    And the error names the field "<field>"
    And the error lists the permitted values
    And no contact is created in HubSpot

    Examples:
      | field             |
      | budget            |
      | beds_required     |
      | property_types    |
      | financing_status  |
      | preferred_channel |
      | source            |

  Scenario: Enum comparison is exact, not case-insensitive
    Given the configured option set for "property_types" contains "apartment"
    When the applicant is registered with property_types "Apartment"
    Then the registration is rejected
    And no contact is created in HubSpot

  # Per the FS-79 revision, source values are:
  # rightmove, zoopla, onthemarket, website, board, phone_call, walk_in,
  # referral, other. "direct" is rejected (gaps-in-contacts page 97484802,
  # row 9.1). OPEN: the constants module currently lists a shorter set
  # including "direct" — FS-87 (or a precursor constants ticket) must
  # align the module before this scenario can pass unchanged.
  Scenario Outline: A supported source value is accepted and written through
    When the applicant is registered with source "<value>"
    Then the registration succeeds
    And the source property on the contact holds "<value>"

    Examples:
      | value       |
      | rightmove   |
      | zoopla      |
      | onthemarket |
      | website     |
      | board       |
      | phone_call  |
      | walk_in     |
      | referral    |
      | other       |

  Scenario: source "direct" is rejected
    When the applicant is registered with source "direct"
    Then the registration is rejected
    And the error names the field "source"
    And no contact is created in HubSpot

  # =====================================================
  # SECTION 4: What is written to HubSpot
  # =====================================================
  # firstname and lastname follow the FS-50 §5 splitting rules.
  # email stored unchanged. type_of_customer set to "applicant" by the
  # system. registration_date set by the system. No status field written.
  # Every supplied optional field reaches its matching HubSpot property.

  Scenario: full_name is split across firstname and lastname per FS-50 §5
    When the applicant is registered with full_name "Sarah Chen"
    Then the firstname property holds "Sarah"
    And the lastname property holds "Chen"

  Scenario: A single-word name populates lastname and leaves firstname empty
    When the applicant is registered with full_name "Cher"
    Then the lastname property holds "Cher"
    And the firstname property is empty

  Scenario: A multi-part surname is preserved
    When the applicant is registered with full_name "Maria del Carmen Rodriguez"
    Then the firstname property holds "Maria"
    And the lastname property holds "del Carmen Rodriguez"

  Scenario: email is written unchanged — not lower-cased or trimmed
    When the applicant is registered with email "Sarah.Chen@Example.com"
    Then the registration succeeds
    And the email property on the contact holds exactly "Sarah.Chen@Example.com"
    And the address is not lower-cased, trimmed or otherwise altered

  Scenario: type_of_customer is set to "applicant" by the system
    When the applicant is registered
    Then the type_of_customer property on the contact holds "applicant"
    And a type_of_customer value supplied in the payload is ignored

  Scenario: registration_date is set by the system, not by the caller
    When the applicant is registered
    Then the registration_date property is set to the current date
    And a registration_date supplied in the payload is ignored

  Scenario: No status field is written
    When the applicant is registered
    Then no status-like property is included in the HubSpot create payload
    And the contact has no lead-status, lifecycle-stage or workflow-stage value written

  Scenario: Every supplied optional field reaches its HubSpot property
    When the applicant is registered with every supported field populated
    Then every supplied field appears in the HubSpot create payload
    And no supplied field is silently discarded

  # =====================================================
  # SECTION 5: Address — optional, written through
  # =====================================================
  # Optional address fields map to the standard HubSpot contact properties.
  # None supplied: nothing written. Partial address accepted. Each field
  # is independently optional. Values go through unchanged.

  Scenario Outline: Each address field maps to the matching HubSpot contact property
    When the applicant is registered with only "<field>" supplied as "<value>"
    Then the registration succeeds
    And the "<field>" property on the contact holds "<value>"
    And no other address property is set on the contact

    Examples:
      | field   | value                 |
      | address | 8 Portland Road       |
      | city    | London                |
      | state   | Greater London        |
      | zip     | W11 4LA               |
      | country | United Kingdom        |

  Scenario: No address fields supplied means no address properties written
    When the applicant is registered with no address fields supplied
    Then the registration succeeds
    And no address property appears in the HubSpot create payload
    And the address, city, state, zip and country properties on the contact hold no value

  Scenario: A partial address is accepted and written through
    When the applicant is registered with address and zip supplied but city, state and country absent
    Then the registration succeeds
    And the address property on the contact holds the supplied value
    And the zip property on the contact holds the supplied value
    And the city, state and country properties on the contact hold no value

  Scenario: Address values are written byte-for-byte
    When the applicant is registered with address "  8 Portland Road  "
    Then the registration succeeds
    And the address property on the contact holds exactly "  8 Portland Road  "
    And no casing change, trimming or substitution is applied

  # =====================================================
  # SECTION 6: Duplicates — dedupe on email, case-insensitive
  # =====================================================
  # Existing contact reused, never overwritten. Same name allowed on a
  # different email. Differences between submission and stored contact
  # reported to the caller.

  Scenario: Registering an existing email address does not create a duplicate
    Given a contact already exists with email "sarah.chen@example.com"
    When the applicant is registered with that email address
    Then no duplicate contact is created
    And the existing contact ID is returned

  Scenario: Email dedupe is case-insensitive
    Given a contact already exists with email "sarah.chen@example.com"
    When the applicant is registered with email "Sarah.Chen@Example.com"
    Then no duplicate contact is created
    And the existing contact ID is returned
    And the stored email on the contact is unchanged

  Scenario: Same name on a different email creates a new contact
    Given a contact already exists with full_name "Sarah Chen" and email "sarah.chen@example.com"
    When the applicant is registered with full_name "Sarah Chen" and email "sarah.chen+work@example.com"
    Then the registration succeeds
    And a new contact is created
    And the two contacts have different IDs

  Scenario: The caller is told the existing contact was reused
    Given a contact already exists with email "sarah.chen@example.com"
    When the applicant is registered with that email address
    Then the return value indicates the contact was pre-existing
    And the agent can be told, rather than being shown a silent success

  Scenario: Registering an existing applicant does not overwrite their stored fields
    Given a contact already exists with email "sarah.chen@example.com" and a phone number already recorded
    When the applicant is registered with a different phone number
    Then the existing phone number is not overwritten
    And the difference is reported to the caller

  # OPEN: shape of the differences field (code uses diff = {field: {submitted, existing}};
  # A-6 proposes a list [{field, stored, supplied}]). The scenarios above assert
  # "the difference is reported to the caller" without picking a shape.

  # =====================================================
  # SECTION 7: Existing contact with a different address
  # =====================================================

  Scenario: An existing contact's address is not overwritten
    Given a contact already exists with email "sarah.chen@example.com" and address "1 Old Road"
    When the applicant is registered with that email and address "2 New Road"
    Then the existing address is not overwritten
    And the address difference is reported to the caller

  Scenario: A partial address overlay against an existing contact reports each diff separately
    Given a contact already exists with email "sarah.chen@example.com" and address "1 Old Road" and city "London"
    When the applicant is registered with that email and city "Oxford" and zip "OX1 1AA"
    Then the existing city is not overwritten
    And the city difference is reported to the caller
    And the zip difference is reported to the caller
    And the stored address is unchanged

  # =====================================================
  # SECTION 8: Tenant safety
  # =====================================================
  # Reuses FS-50 §8 wording. One mode, so one set of guards.

  Scenario: The portal is verified before any write
    When the applicant is registered
    Then the portal ID is verified before the create call is made
    And the create call is not made if verification fails

  Scenario: A write to the production portal is refused
    Given the client is bound to portal 143653372
    When the applicant is registered
    Then the registration is refused
    And no create call is made
    And the error states that writes to the production tenant are prohibited

  Scenario: A write to an unrecognised portal is refused
    Given the client is bound to a portal that is neither the DEV_PORTAL_ID nor 143653372
    When the applicant is registered
    Then the registration is refused
    And no create call is made

  Scenario: The unit suite makes no live HubSpot calls
    When the untagged suite is run
    Then every HubSpot interaction is served by the fake client
    And no outbound network request is made

  # =====================================================
  # SECTION 9: Test data hygiene
  # =====================================================

  Scenario: Records created by the suite are identifiable
    When the suite creates an applicant against the dev tenant
    Then the record carries the TEST- prefix convention
    And the record can be found and removed by that prefix

  # =====================================================
  # SECTION 10: Regression — a fully populated payload still behaves as today
  # =====================================================
  # The 18 Dec revision softens the requirements; it does not change what
  # happens when everything is supplied. A payload with every field
  # filled in must behave exactly as the existing FS-50 full-payload
  # scenarios do today.

  Scenario: A payload with every field populated behaves as today
    When the applicant is registered with every supported field populated
    Then the registration succeeds
    And the contact is created
    And every supplied field appears in the HubSpot create payload
    And no supplied field is silently discarded

  # =====================================================
  # SECTION 11: Live dev tenant integration    [@integration]
  # =====================================================
  # Runs only against application development tenant 149305651 per the
  # FS-79 ticket. OPEN: this tenant ID does not match the existing
  # DEV_PORTAL_ID env var (148226118 in FutureSynch dev). John to confirm
  # whether 149305651 is a new application-dev tenant to provision or
  # whether this is a typo. Never run against production (143653372) or
  # the demo tenant (149441587).

  @integration
  Scenario: The suite skips cleanly when no application-dev token is present
    Given the environment variable HS_DEV_TOKEN is not set
    When the integration suite is run
    Then every integration scenario is skipped
    And the skip reason names the missing variable
    And the run does not report failure

  @integration
  Scenario: The application-dev tenant is verified before the first write
    Given HS_DEV_TOKEN is set
    When the integration suite starts
    Then the portal ID is fetched from the account information endpoint
    And the run continues only if it is 149305651
    And the verified portal ID is printed in the run output

  @integration
  Scenario: The suite refuses to run against Curtis Sloane production
    Given the supplied token belongs to portal 143653372
    When the integration suite starts
    Then the run aborts before any write
    And the failure states that writes to the production tenant are prohibited
    And no contact is created

  @integration
  Scenario: The suite refuses to run against the demo tenant
    Given the supplied token belongs to portal 149441587
    When the integration suite starts
    Then the run aborts before any write
    And no contact is created

  @integration
  Scenario: The suite refuses to run against any other unrecognised portal
    Given the supplied token belongs to a portal that is not 149305651
    When the integration suite starts
    Then the run aborts before any write

  @integration
  Scenario: A real applicant is created in the application-dev tenant
    When a valid applicant is registered against the live application-dev tenant
    Then HubSpot returns a contact ID
    And fetching that ID returns a contact record
    And the record is visible in tenant 149305651
    And the record carries type_of_customer "applicant"

  @integration
  Scenario: Every property the code writes exists on the live tenant
    Given the canonical constants module lists every property the registration path writes
    When the property definitions are fetched from the live application-dev tenant
    Then every property the registration path writes exists on the Contacts object
    And any missing property is reported by name

  @integration
  Scenario: Address properties written are returned byte-for-byte
    When an applicant is registered against the live application-dev tenant with every address field populated
    And the created contact is fetched back from HubSpot
    Then every supplied address value is returned exactly as it was sent
    And no address value has been case-changed, trimmed or substituted

  @integration
  Scenario: Every record created by a scenario is removed afterwards
    When an integration scenario completes
    Then the contact it created is deleted from the application-dev tenant
    And no TEST- prefixed contact remains from that scenario

  @integration
  Scenario: The suite touches nothing outside its own records
    Given the application-dev tenant contains contacts without the TEST- prefix
    When the integration suite runs and completes its cleanup
    Then those contacts are unchanged
    And no non-prefixed record has been created, modified or deleted

  # =====================================================================
  # CHANGES TO THE FS-50 FEATURE (for FS-87 to apply)
  # =====================================================================
  # tests/features/m3_register_applicant_unit.feature is NOT edited in
  # this ticket. The revised one-mode rules make the rows below obsolete.
  # FS-87, which implements the rules specified above, must apply the
  # following changes to m3_register_applicant_unit.feature in the same
  # commit series that lands the implementation.
  #
  # Section 2 — "A missing required field is rejected before any HubSpot
  # call" (Scenario Outline, lines 47–64). Remove every Examples row
  # that names an optional field. The outline then keeps only the
  # required-field rows:
  #     Keep:  | full_name |
  #     Keep:  | email     |
  #     Remove: | phone             |   (now covered by the phone/mobile_phone
  #                                      pair scenarios in SECTION 1 of this file)
  #     Remove: | budget            |   (now optional — SECTION 2 above)
  #     Remove: | beds_required     |   (now optional — SECTION 2 above)
  #     Remove: | property_types    |   (now optional — SECTION 2 above)
  #     Remove: | financing_status  |   (now optional — SECTION 2 above)
  #     Remove: | preferred_channel |   (now optional — SECTION 2 above)
  #     Remove: | source            |   (now optional — SECTION 2 above)
  #
  # Section 2 — "An empty required field is rejected the same as an
  # absent one" (Scenario Outline, lines 66–76). Remove the `phone` row;
  # keep `full_name` and `email`. phone-empty is covered here instead,
  # because phone absence is only an error when mobile_phone is also
  # absent.
  #
  # Section 2 — "All validation errors are reported together, not one at
  # a time" (scenario at lines 78–82). The wording "full_name, email and
  # phone all absent" is retained but the step must now ALSO omit
  # mobile_phone; the "error names all three fields" assertion becomes
  # "error names every missing field together" (full_name, email, phone,
  # mobile_phone) to match SECTION 1 of this file.
  #
  # Section 4 — "A value outside the configured set is rejected"
  # (Scenario Outline, lines 122–137): no row changes. The behaviour is
  # the same: a supplied value outside the set is rejected. The only
  # change is that the field is now optional — but the scenario supplies
  # a value, so it still applies.
  #
  # Section 4 — "A value inside the configured set is written through
  # unchanged" (Scenario Outline, lines 139–153): no row changes.
  #
  # Section 5 — "Every supplied applicant criterion reaches a HubSpot
  # property" (lines 202–205): no change. The "every supported field
  # populated" step still applies — the fields are now optional rather
  # than required, but when supplied they still reach HubSpot.
  #
  # No other section of m3_register_applicant_unit.feature changes. The
  # Section 1, 3 (email/phone validation for valid emails), 5 (mapping),
  # 6 (duplicates), 7 (HubSpot failures), 8 (tenant safety) and 9 (test
  # hygiene) scenarios continue to pass unchanged.
