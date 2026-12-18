Feature: Register an applicant in HubSpot — basic mode and address
  As the registration half of fn_register_applicant()
  I want to let an applicant be created from the minimum fields alone
  So that an agent can capture a new lead at the first contact without
    forcing every criterion that the full path demands

  # =====================================================================
  # DRAFT for John's review. Not READY. Not signed off by Olesya.
  # =====================================================================
  # Source: Jira FS-79 (Sprint 5, epic FS-77, depends on FS-78).
  # Also draws on Confluence A-6 (page 101023745, DRAFT) and FS-78 (ADR,
  # PROPOSED). Existing FS-50 unit page (50003970) and FS-55 orchestration
  # page (36470787) are NOT touched: this file adds the basic mode in
  # parallel. Full path regression lives in fs79_fn_register_applicant_basic.feature.
  #
  # Proposed names (John to confirm — the ticket says "name set here"
  # and leaves the option of splitting into a separate function open):
  #   - basic                        bool kwarg on register_applicant_in_hubspot(),
  #                                  default false — current full behaviour is preserved
  #   - mobile_phone                 input payload alias for the mobile number
  #   - mobilephone                  native HubSpot contact property the alias is written to
  #   - address, city, state, zip,   standard HubSpot contact properties written through
  #     country                      unchanged when supplied
  #   - type_of_customer             contact property; written as "applicant" in basic mode
  #   - registration_mode            response field; "basic" or "full"
  #   - reused_existing_contact      response field; boolean
  #   - matching                     response field; "skipped_basic_registration" or "run"
  #   - differences                  response field; shape OPEN (see below)
  #
  # OPEN ADR rows (FS-78 PROPOSED, nine rows unanswered: B3, B5, B6, B7,
  # B8, C1, C2, D2, D5). Where a scenario depends on one of these, the
  # ticket wording is taken as the default and the row is named in a
  # comment on that scenario.
  #
  # OPEN (ticket vs. A-6 vs. code):
  #   - Response shape for the diff/differences field. Code today returns
  #     diff = {field: {"submitted": ..., "existing": ...}}. A-6 proposes
  #     a list [{field, stored, supplied}]. This file asserts "the
  #     differences are reported to the caller" and does not pick the shape.
  #   - The ticket lists source among the "Written" fields for basic mode
  #     ("Source as supplied") but also lists criteria as "all or nothing"
  #     with "financing, channel and so on" — source overlaps both.
  #     Defaulted to: source is allowed in basic mode (it is attribution,
  #     not a criterion) and written through when supplied; absent is fine.
  #     OPEN: John to rule.
  #   - The ticket names "application development tenant 149305651" for
  #     @integration. No existing code or env var points there; the current
  #     dev tenant is DEV_PORTAL_ID (148226118 in FutureSynch dev). This
  #     file uses 149305651 verbatim per the ticket and OPEN-flags it.

  Background:
    Given a fake HubSpot client with no network access
    And the fake client is bound to the DEV_PORTAL_ID
    And the canonical enum constants module is loaded
    And a valid basic applicant payload with email, a name, and a phone number

  # =====================================================
  # SECTION 1: Basic mode — required fields
  # =====================================================
  # Required in basic mode: email, a name, and phone and/or mobile_phone.
  # Everything else optional. Any missing required field is rejected
  # before any HubSpot call, and every error is reported together.

  Scenario: A valid basic payload creates the contact
    When the applicant is registered in basic mode
    Then the registration succeeds
    And the contact is created
    And no listings are fetched from HubSpot

  Scenario Outline: A missing required field in basic mode is rejected before any HubSpot call
    When the applicant is registered in basic mode with "<field>" absent
    Then the registration is rejected
    And the error names the field "<field>"
    And no contact is created in HubSpot
    And no HubSpot API call is made at all

    Examples:
      | field     |
      | full_name |
      | email     |

  Scenario: An absent phone with an absent mobile_phone is rejected
    When the applicant is registered in basic mode with phone and mobile_phone both absent
    Then the registration is rejected
    And the error names both "phone" and "mobile_phone" as the pair that cannot both be missing
    And no contact is created in HubSpot

  Scenario: phone alone is enough
    When the applicant is registered in basic mode with phone supplied and mobile_phone absent
    Then the registration succeeds
    And the phone property on the contact holds the supplied value
    And the mobilephone property on the contact holds no value

  Scenario: mobile_phone alone is enough
    When the applicant is registered in basic mode with mobile_phone supplied and phone absent
    Then the registration succeeds
    And the mobilephone property on the contact holds the supplied value
    And the phone property on the contact holds no value

  Scenario: Both phone and mobile_phone are written through when supplied
    When the applicant is registered in basic mode with phone and mobile_phone both supplied
    Then the registration succeeds
    And the phone property on the contact holds the supplied phone
    And the mobilephone property on the contact holds the supplied mobile_phone

  Scenario: All basic-mode validation errors are reported together, not one at a time
    When the applicant is registered in basic mode with full_name, email, phone and mobile_phone all absent
    Then the registration is rejected
    And the error names every missing field together
    And the agent is not required to resubmit three times

  # =====================================================
  # SECTION 2: Basic mode — criteria are all or nothing
  # =====================================================
  # Criteria mean the full path. Basic mode with any criterion present is
  # rejected with the offending field named. Source is NOT treated as a
  # criterion (see OPEN above).

  Scenario Outline: A criterion present in basic mode is rejected with the field named
    When the applicant is registered in basic mode with "<field>" also supplied
    Then the registration is rejected
    And the error names the field "<field>"
    And the error states that criteria belong to the full path
    And no contact is created in HubSpot

    Examples:
      | field             |
      | budget            |
      | beds_required     |
      | property_types    |
      | financing_status  |
      | preferred_channel |

  Scenario: A basic payload with every criterion present is rejected with every criterion field named
    When the applicant is registered in basic mode with budget, beds_required, property_types, financing_status and preferred_channel all supplied
    Then the registration is rejected
    And the error names every supplied criterion together
    And no contact is created in HubSpot

  # OPEN: John to rule on whether source is a criterion in basic mode.
  # Defaulted here to attribution (allowed, written through).
  Scenario: A source supplied in basic mode is written through, not rejected
    When the applicant is registered in basic mode with source supplied
    Then the registration succeeds
    And the source property on the contact holds the supplied value

  # =====================================================
  # SECTION 3: Basic mode — what is written to HubSpot
  # =====================================================
  # firstname and lastname follow the FS-50 §5 splitting rules. email is
  # stored unchanged. type_of_customer is set to "applicant".
  # registration_date is set by the system. No status field is written.

  Scenario: full_name is split across firstname and lastname per FS-50 §5
    When the applicant is registered in basic mode with full_name "Sarah Chen"
    Then the firstname property holds "Sarah"
    And the lastname property holds "Chen"

  Scenario: A single-word name populates lastname and leaves firstname empty
    When the applicant is registered in basic mode with full_name "Cher"
    Then the lastname property holds "Cher"
    And the firstname property is empty

  Scenario: A multi-part surname is preserved
    When the applicant is registered in basic mode with full_name "Maria del Carmen Rodriguez"
    Then the firstname property holds "Maria"
    And the lastname property holds "del Carmen Rodriguez"

  Scenario: email is written unchanged — not lower-cased or trimmed
    When the applicant is registered in basic mode with email "Sarah.Chen@Example.com"
    Then the registration succeeds
    And the email property on the contact holds exactly "Sarah.Chen@Example.com"
    And the address is not lower-cased, trimmed or otherwise altered

  Scenario: type_of_customer is set to "applicant" by the system
    When the applicant is registered in basic mode
    Then the type_of_customer property on the contact holds "applicant"
    And a type_of_customer value supplied in the payload is ignored

  Scenario: registration_date is set by the system, not by the caller
    When the applicant is registered in basic mode
    Then the registration_date property is set to the current date
    And a registration_date supplied in the payload is ignored

  Scenario: No status field is written in basic mode
    When the applicant is registered in basic mode
    Then no status-like property is included in the HubSpot create payload
    And the contact has no lead-status, lifecycle-stage or workflow-stage value written by basic mode

  # =====================================================
  # SECTION 4: Address — both modes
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
    When the applicant is registered in basic mode with no address fields supplied
    Then the registration succeeds
    And no address property appears in the HubSpot create payload
    And the address, city, state, zip and country properties on the contact hold no value

  Scenario: A partial address is accepted and written through
    When the applicant is registered with address and zip supplied but city, state and country absent
    Then the registration succeeds
    And the address property on the contact holds the supplied value
    And the zip property on the contact holds the supplied value
    And the city, state and country properties on the contact hold no value

  Scenario: Address fields work the same way in full mode
    When the applicant is registered in full mode with address and city supplied
    Then the registration succeeds
    And the address property on the contact holds the supplied address
    And the city property on the contact holds the supplied city

  Scenario: Address values are written byte-for-byte
    When the applicant is registered in basic mode with address "  8 Portland Road  "
    Then the registration succeeds
    And the address property on the contact holds exactly "  8 Portland Road  "
    And no casing change, trimming or substitution is applied

  # =====================================================
  # SECTION 5: Duplicates — dedupe on email, case-insensitive
  # =====================================================
  # Existing contact reused, never overwritten. Same name allowed.
  # Differences between submission and stored contact reported to caller.

  Scenario: Registering an existing email address in basic mode does not create a duplicate
    Given a contact already exists with email "sarah.chen@example.com"
    When the applicant is registered in basic mode with that email address
    Then no duplicate contact is created
    And the existing contact ID is returned

  Scenario: Email dedupe is case-insensitive
    Given a contact already exists with email "sarah.chen@example.com"
    When the applicant is registered in basic mode with email "Sarah.Chen@Example.com"
    Then no duplicate contact is created
    And the existing contact ID is returned
    And the stored email on the contact is unchanged

  Scenario: Same name on a different email creates a new contact
    Given a contact already exists with full_name "Sarah Chen" and email "sarah.chen@example.com"
    When the applicant is registered in basic mode with full_name "Sarah Chen" and email "sarah.chen+work@example.com"
    Then the registration succeeds
    And a new contact is created
    And the two contacts have different IDs

  Scenario: The caller is told the existing contact was reused
    Given a contact already exists with email "sarah.chen@example.com"
    When the applicant is registered in basic mode with that email address
    Then the return value indicates the contact was pre-existing
    And the agent can be told, rather than being shown a silent success

  Scenario: Registering an existing applicant in basic mode does not overwrite their stored fields
    Given a contact already exists with email "sarah.chen@example.com" and a phone number already recorded
    When the applicant is registered in basic mode with a different phone number
    Then the existing phone number is not overwritten
    And the difference is reported to the caller

  # OPEN: shape of the differences field (code uses diff = {field: {submitted, existing}};
  # A-6 proposes a list [{field, stored, supplied}]). The scenarios above assert
  # "the difference is reported to the caller" without picking a shape.

  # =====================================================
  # SECTION 6: Existing contact with a different address — both modes
  # =====================================================

  Scenario: An existing contact's address is not overwritten in basic mode
    Given a contact already exists with email "sarah.chen@example.com" and address "1 Old Road"
    When the applicant is registered in basic mode with that email and address "2 New Road"
    Then the existing address is not overwritten
    And the address difference is reported to the caller

  Scenario: An existing contact's address is not overwritten in full mode
    Given a contact already exists with email "sarah.chen@example.com" and address "1 Old Road"
    When the applicant is registered in full mode with that email and address "2 New Road"
    Then the existing address is not overwritten
    And the address difference is reported to the caller

  Scenario: A partial address overlay against an existing contact reports each diff separately
    Given a contact already exists with email "sarah.chen@example.com" and address "1 Old Road" and city "London"
    When the applicant is registered in basic mode with that email and city "Oxford" and zip "OX1 1AA"
    Then the existing city is not overwritten
    And the city difference is reported to the caller
    And the zip difference is reported to the caller
    And the stored address is unchanged

  # =====================================================
  # SECTION 7: Response envelope — basic mode
  # =====================================================
  # Shape names are proposals from A-6; OPEN until John rules.

  Scenario: The response names the mode and the reuse state
    When the applicant is registered in basic mode
    Then the response includes registration_mode "basic"
    And the response includes reused_existing_contact set to false

  Scenario: An existing contact's reuse is flagged in the response
    Given a contact already exists with email "sarah.chen@example.com"
    When the applicant is registered in basic mode with that email address
    Then the response includes reused_existing_contact set to true
    And the response reports the differences field for the caller to display

  Scenario: Matching is not reported as an empty match list in the response
    When the applicant is registered in basic mode
    Then the response includes matching set to "skipped_basic_registration"
    And the response does not include an empty matches list that could be read as "no matches"

  # =====================================================
  # SECTION 8: Tenant safety — basic mode
  # =====================================================
  # Reuses FS-50 §8 wording. The guard must fire in basic mode too.

  Scenario: The portal is verified before any write in basic mode
    When the applicant is registered in basic mode
    Then the portal ID is verified before the create call is made
    And the create call is not made if verification fails

  Scenario: A basic-mode write to the production portal is refused
    Given the client is bound to portal 143653372
    When the applicant is registered in basic mode
    Then the registration is refused
    And no create call is made
    And the error states that writes to the production tenant are prohibited

  Scenario: A basic-mode write to an unrecognised portal is refused
    Given the client is bound to a portal that is neither the DEV_PORTAL_ID nor 143653372
    When the applicant is registered in basic mode
    Then the registration is refused
    And no create call is made

  Scenario: The unit suite makes no live HubSpot calls
    When the untagged suite is run
    Then every HubSpot interaction is served by the fake client
    And no outbound network request is made

  # =====================================================
  # SECTION 9: Test data hygiene — basic mode
  # =====================================================

  Scenario: Basic records created by the suite are identifiable
    When the suite creates a basic applicant against the dev tenant
    Then the record carries the TEST- prefix convention
    And the record can be found and removed by that prefix

  # =====================================================
  # SECTION 10: Live dev tenant integration — basic mode    [@integration]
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
  Scenario: A real basic contact is created in the application-dev tenant
    When a valid basic applicant is registered against the live application-dev tenant
    Then HubSpot returns a contact ID
    And fetching that ID returns a contact record
    And the record is visible in tenant 149305651
    And the record carries type_of_customer "applicant"

  @integration
  Scenario: Every basic-mode property the code writes exists on the live tenant
    Given the canonical constants module lists every property the basic path writes
    When the property definitions are fetched from the live application-dev tenant
    Then every property the basic path writes exists on the Contacts object
    And any missing property is reported by name

  @integration
  Scenario: Address properties written in basic mode are returned byte-for-byte
    When a basic applicant is registered against the live application-dev tenant with every address field populated
    And the created contact is fetched back from HubSpot
    Then every supplied address value is returned exactly as it was sent
    And no address value has been case-changed, trimmed or substituted

  @integration
  Scenario: Every basic record created by a scenario is removed afterwards
    When an integration scenario completes
    Then the contact it created is deleted from the application-dev tenant
    And no TEST- prefixed contact remains from that scenario

  @integration
  Scenario: The suite touches nothing outside its own records
    Given the application-dev tenant contains contacts without the TEST- prefix
    When the integration suite runs and completes its cleanup
    Then those contacts are unchanged
    And no non-prefixed record has been created, modified or deleted
