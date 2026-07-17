# Agent Guide

## Project purpose

In this repository, we design and build Knowledge Governance, the Knowledge Management Protocol, and the Agent Skills that execute them.

## Read first

When starting work, review the following in order.

1. `README.md`
2. The `AGENTS.md` of the Knowledge Repository resolved from `.dialogue.yml`
3. The Knowledge Repository's `docs/project-charter.md`, `docs/glossary.md`, and `docs/failure-model.md`
4. `protocol/knowledge-governance.md`
5. `protocol/knowledge-management-protocol.md`
6. The local document closest to the work at hand
7. Related Proposals and Change Records (within the Knowledge Repository)

Read `protocol/trusted-approval.md` in addition only when changing Trusted Approval.

## Local skill activation

- When a persistent project-level decision is finalized in a conversation, read `skills/dialogue-knowledge/SKILL.md` in full and use the Decision Capture procedure, even if the user has not named the Skill.
- Treat a clear choice, approval, or an instruction to act on an identifiable proposal as a finalized decision. Do not treat proposals under discussion, expressions of interest, questions, or vague agreement as finalized.
- Resolve `.dialogue.yml` and read from and write to a dedicated checkout of the configured Git ref and its document root as the canonical record of the Knowledge.
- Dialogue uses the top level of `main` in the separate Private Knowledge Repository `https://github.com/tanb/dialogue-dogfooding.git` as the Knowledge root (pointed to by `.dialogue.yml`). The product repository does not include the internal governance instance.
- Do not create a placeholder URL or an unreachable `.dialogue.yml`.

## Working principles

- Do not turn document-service-specific concerns into mandatory requirements of the protocol.
- Separate documents that represent current state from documents that represent change history.
- Do not treat Git commit history as the canonical record of why knowledge changed.
- When multiple valid statements conflict and the truth cannot be determined from the evidence, stop updating and ask a human to make the decision.
- Archiving is not deletion. Archived material is outside normal discovery, but it remains referable in an explicit investigation.
- Treat duplication, contradiction, broken references, and staleness as ongoing maintenance targets.
- Treat RAG and search indexes as derived artifacts, not the canonical record of knowledge.
- Place Product v1's primary path on `.dialogue.yml` and Git Knowledge Repository discovery.
- Do not make Actor Identity and Trusted Approval mandatory for a Knowledge Repository that has not declared their adoption.

## Change discipline

- When changing a specification or protocol, keep the before, after, rationale, impact, and deciding party traceable.
- Do not infer or fabricate human decisions.
- Do not describe a proposal that has not yet been approved as currently valid knowledge.
- New skills follow the Skill Creator conventions, iterating through initialization, validation, and real use.

## Validation

When you change the Protocol, a Schema, or a Conformance Test, run the following.

```sh
uv run python scripts/validate_repository.py
uv run pytest
```

`uv run pytest` validates the Conformance runner, `.dialogue.yml` resolution, the Skill activation policy, and the Git E2E.
