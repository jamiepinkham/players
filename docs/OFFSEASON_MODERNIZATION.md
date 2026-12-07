# BMPL offseason modernization

Baseline: production stack references `ghcr.io/jamiepinkham/players:main`.
The published main image was built from commit `ca34686976eaebd5208699b4d60352b3b98f1072`
(GitHub Actions run 26617336298). The live Portainer container revision could not
be independently verified. Development occurs on `offseason-modernization`;
do not deploy it to production during development.

## First vertical slice: owner decisions

- An offseason explicitly connects adjacent linked seasons and controls a
  submission window independently of the current season.
- Commissioner creates a draft, approves action options tied to existing
  contract records, and publishes or closes the checklist.
- Owners use the existing JWT-authenticated React site at `/offseason`.
  They can save drafts, submit an empty checklist, select approved actions,
  provide feedback, and resubmit.
- Every save appends a version. The latest submitted version (not a later
  draft) is authoritative. Identical retries are deduplicated; mismatched
  expected versions fail rather than overwriting a newer checklist.
- Owner identity and team are determined from the authenticated user, not a
  client-supplied team ID. Selected options must belong to that team and
  offseason. Conflicting actions for the same contract are rejected.
- Contract snapshots are stored for historical review. Changed or missing
  contracts require commissioner intervention before a new submission.
- Commissioner uses the native dashboard's Offseason tab to see current
  submissions and earlier versions. Generic RailsAdmin CRUD is excluded for
  checklist records to avoid bypassing the workflow.
- No existing contract, budget, season, bid, or roster is changed by a
  submission. No production data migration or email notification is performed
  by this first slice.

### Explicit provisional decisions

The supplied 2026–27 operations summary confirms the categories and execution
outcomes, but not the entire eligibility matrix. Commissioner authorization
of individual contract/action pairs is an interim safe default, **not** a
final replacement for a rule-derived candidate list. Confirm structural and
rule-specific eligibility before automating it. Options are immutable after
publication in this first slice; exception handling and controlled revisions
to eligibility need design before a production rollout.

The schema snapshot accompanies the migration and was written to match it.
Regenerate it from PostgreSQL when validating the migration. The migration
only adds tables and constraints; deployment uses the existing database
migration mechanism. No new services or secrets are required.

## Follow-on milestones

1. **Eligibility and confirmation:** obtain current rulebook and checklist
   roster fixtures, automate candidate discovery and MLB debut verification,
   support commissioner exceptions, add email receipts and reminders.
2. **Contract execution:** validate and approve submitted actions, calculate
   exact effects before execution, reconcile resubmissions against previously
   executed actions. Implement promotion, renewal, franchise, buyout, and
   drop as transactional operations with durable before/after audit records.
   Preserve trade history; do not blindly delete historical records.
3. **Finances:** implement tiered wins revenue, playoff bonuses, profile
   bonus, savings, manual adjustments, and 70% remaining-value buyout costs
   with decimal arithmetic and immutable season-specific entries. Compare
   all 24 team results with the actual Finance sheet before applying budgets.
4. **Season lifecycle:** refactor existing season preview/switch rake tasks
   into shared services and finish the existing placeholder commissioner
   rollover UI. Validate linked seasons, contracts, FA periods, bids, budgets
   and rosters before/after activation. Keep free agency activation separate.
5. **Player data:** use the existing stats microservice where it supports the
   needed data; distinguish provider failure from absent stats. Add confirmed
   MLB/minor identity mappings, import previews, duplicate merge with
   association preservation, primary position audit, and summer draft import.
6. **League operations:** awards, ballots, draft and historical records.
   Keep Ghost for editorial content.

## Verification

```sh
cd rails
bundle exec rails db:migrate
RAILS_ENV=test bundle exec rails test test/services/offseason_checklist_test.rb
npm run build
npm run build:css
```

The targeted GitHub Actions workflow exercises schema loading, migration
rollback/reapply, and checklist tests against an isolated PostgreSQL 16
database. Existing production and deployment settings are unchanged.
