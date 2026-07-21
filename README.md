# Dialogue

Dialogue is a project that builds a Protocol and Agent Skill enabling AI Agents to discover, reference, and edit a shared Knowledge Repository—independent of any project repository—in a consistent way.

## Initial scope

Place a `.dialogue.yml` at the root of the project repository.

```yaml
version: 1
source:
  type: git
  url: git@github.com:example/project-knowledge.git
  ref: main
  path: .
```

The Agent uses the `dialogue-knowledge` Skill to read the configuration and references and edits the specified Git repository as the store for shared knowledge.

The core of the initial scope is as follows.

- Knowledge Repository discovery via `.dialogue.yml`
- Access to and synchronization with the Git repository
- Reference to current plans, designs, decisions, tasks, and progress
- Creation and editing of documents
- Semantic Change Records that are independent of Git history
- Human Escalation for duplication, conflicts, and unresolved truth

Actor Identity and signed Approvals are important security extensions, but they are not required in the MVP path.

## Install

Install as a Claude Code plugin (subscribe to a managed bundle):

```sh
/plugin marketplace add tanb/dialogue
/plugin install dialogue@dialogue
```

Or install by copy via skills.sh:

```sh
npx skills add tanb/dialogue
```

## Repository layout

- [skills/](skills/): the distributed Agent Skills (`dialogue-knowledge` for the current-state plane, `dialogue-history` for Change Record Merge and Pack)
- [protocol/](protocol/): the specifications for Knowledge Governance and the Knowledge Management Protocol
- [schemas/](schemas/): the JSON Schema for `.dialogue.yml` and managed documents
- [templates/](templates/): the `.dialogue.yml` template for adoption and the Authority Registry template
- [scripts/](scripts/) / [tests/](tests/): validation scripts and pytest

The distribution boundary is declared by `.claude-plugin/` (the plugin manifest). `skills/` `protocol/` `schemas/` `templates/` are deliverables, while `scripts/` `tests/` are internal assets.

Dialogue's own Knowledge (design knowledge, Proposals, Change Records, Authority Registry) is not included in the product repository; it lives in a separate Knowledge Repository, [epitedeuma/dialogue-dogfooding](https://github.com/epitedeuma/dialogue-dogfooding), which `.dialogue.yml` points to. This keeps the internal governance instance out of the deliverables and dogfoods Dialogue's primary use case (an independent Knowledge Repository) itself. Maintainers validate that Knowledge with `python3 skills/dialogue-knowledge/scripts/check-authority --document-root <checkout>` (Authority gaps) and `python3 skills/dialogue-knowledge/scripts/check-maintenance --document-root <checkout>` (continuous maintenance: conflicts, duplicates, broken references, missing Change Records, staleness, derived drift).

## Product entry points

- [.dialogue.yml Schema](schemas/knowledge.schema.json)
- [.dialogue.yml Template](templates/.dialogue.yml)
- [Dialogue Knowledge Skill](skills/dialogue-knowledge/SKILL.md)
- [Dialogue History Skill](skills/dialogue-history/SKILL.md)
- [Knowledge Management Protocol](protocol/knowledge-management-protocol.md)

## Development validation

```sh
uv run python scripts/validate_repository.py
uv run pytest
```
