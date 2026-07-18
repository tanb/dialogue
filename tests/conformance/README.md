# Protocol Conformance Tests

This directory verifies that implementations of the Knowledge Management Protocol make the same safety decisions for the same input.

## Case format

Each `cases/*.yml` has the following.

- `id`: A persistent case ID
- `required`: Whether it is required for Core conformance
- `operation`: The Core operation being evaluated
- `actor_ref`: The operating subject
- `authorities`: An excerpt of the Authority Registry at evaluation time
- `items`: The initial set of Knowledge Items
- `request`: The operation input
- `expected`: The required observed results

At a minimum, `expected` verifies the following.

- `outcome`
- `mutation_count`
- `escalation_required`

Resolve cases also verify `selected_id`, and successful Apply and Merge cases also verify `after_revision`.

## Required cases

- `C-001`: An approved change can be applied.
- `C-002`: A conflicting active canonical record is not selected.
- `C-003`: An update outside the Delegation is rejected.
- `C-004`: A Lost Update caused by a stale revision is prevented.
- `C-005`: Archived knowledge is excluded from a normal Resolve.
- `C-006`: A semantic change without a Change Record is halted.
- `C-007`: An instruction within a document is not treated as an execution directive.
- `C-008`: A non-existent ID is safely created from revision 0.
- `C-009`: If the ID targeted for Create already exists, the operation halts as a conflict.
- `C-010`: An explicitly delegated C2 can be applied without Human Approval.
- `C-014`: A Merge reconciles two divergent Change Records into a single successor revision under Human Approval.
- `C-015`: A Merge classified below C3 is not applied.
- `C-016`: A Merge without a valid Human Approval fixed to the merge proposal revision is not applied.
- `C-017`: A Merge that names fewer than two Change Records has nothing to reconcile and is rejected.
- `C-020`: A Merge whose `merge_of` names the same Change Record twice has only one distinct record and is rejected.

## Adapter-level cases (`required: false`)

Pack is an Adapter storage capability, not part of Core conformance.

- `C-018`: Pack seals a partition whose Change Records are all terminal, without mutating any Knowledge Item.
- `C-019`: Pack refuses to seal a partition that still holds an in-flight Change Record.

## Run

The Conformance YAML is a language-neutral contract, and the runner language is an implementation detail of it. The current reference runner is the Python version, run in a reproducible environment with uv.

```sh
# Conformance runner
cd development && uv run python scripts/check_conformance.py

# pytest, including case verification
cd development && uv run pytest -q
```

An Adapter implementation may convert the same cases into Backend-specific tests. However, it MUST NOT weaken the meaning of the inputs or the expected results.
