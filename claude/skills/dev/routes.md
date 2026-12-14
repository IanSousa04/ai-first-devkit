# Routes

| type / condition | route |
|---|---|
| bug, size S, no db | repro>implement>review>pr |
| bug, size M/L or cause unclear | refine>plan>implement>test-plan>test-run>test-fix>review>review-fix>pr |
| feature, no ui_new | requirements>plan>implement>test-plan>test-run>test-fix>review>review-fix>pr |
| feature, ui_new | refine>requirements>prototype>plan>implement>test-plan>test-run>test-fix>review>review-fix>pr |
| refactor | plan>implement>test-run>test-fix>review>review-fix>pr |
| visual | prototype(optional)>implement>test-run>test-fix>review>pr |
| infra | plan>implement>test-run>test-fix>review>pr |

Size S feature: requirements may be merged into plan (one approval).

## Modifiers
- db: plan needs a migrations section (idempotent + rollback); review checks migrations; test-run may propose a load test (local/dev DB only, dev confirms).
- sensitive: review also runs /security-review.
- size L: always keep refine and requirements.
- legacy: insert study before the first of repro|refine|requirements|plan for areas whose card is missing/stale (skip study when all cards ok). plan adds characterization tests for legacy code without tests.

## Gates (step ends with `DK await <step>` + STOP)
repro, refine, requirements, prototype, plan, test-plan, review, pr.
- review gate = dev accepts final review state (after review-fix if any). Required before commit.
- pr gate = dev confirms branch, commit message and PR text. Required before push / PR.
