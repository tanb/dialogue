#!/usr/bin/env python3
"""Repository validation (Python port of validate-repository.rb).

Validates JSON schemas, governed document front matter, Markdown links,
conformance case files, and skill definitions, then runs the Python
conformance runner as the final gate.
"""

from __future__ import annotations

import glob
import json
import os
import re
import subprocess
import sys

import yaml

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SCHEMA_DIALECT = "https://json-schema.org/draft/2020-12/schema"
SCRIPTS = os.path.join(ROOT, "scripts")

FRONT_MATTER_RE = re.compile(r"\A---\s*\n(.*?)\n---\s*\n", re.DOTALL)
MARKDOWN_LINK_RE = re.compile(r"\[[^\]]+\]\(([^)]+)\)")


class ValidationError(Exception):
    pass


def _walk_refs(value):
    if isinstance(value, dict):
        for key, child in value.items():
            if key == "$ref":
                yield child
            yield from _walk_refs(child)
    elif isinstance(value, list):
        for child in value:
            yield from _walk_refs(child)


def validate_schemas():
    paths = sorted(glob.glob(os.path.join(ROOT, "schemas", "*.json")))
    if not paths:
        raise ValidationError("no schemas found")

    for path in paths:
        try:
            with open(path, encoding="utf-8") as handle:
                schema = json.load(handle)
        except json.JSONDecodeError as error:
            raise ValidationError(f"{path}: invalid JSON: {error}") from error

        if schema.get("$schema") != SCHEMA_DIALECT:
            raise ValidationError(f"{path}: unexpected schema dialect")

        for ref in _walk_refs(schema):
            if ref.startswith("#") or ref.startswith("https://"):
                continue
            relative_path = ref.split("#", 1)[0]
            target = os.path.abspath(
                os.path.join(os.path.dirname(path), relative_path)
            )
            if not os.path.isfile(target):
                raise ValidationError(f"{path}: broken schema ref {ref}")

    print(f"{len(paths)} JSON schemas parsed; local refs resolved")


def _front_matter(path):
    with open(path, encoding="utf-8") as handle:
        text = handle.read()
    match = FRONT_MATTER_RE.match(text)
    if not match:
        return None
    try:
        return yaml.safe_load(match.group(1))
    except yaml.YAMLError as error:
        raise ValidationError(f"{path}: invalid front matter: {error}") from error


def validate_documents():
    ids = {}
    paths = sorted(
        glob.glob(os.path.join(ROOT, "protocol", "*.md"))
        + [
            p
            for sub in ("docs", "proposals", "changes", "governance")
            for p in glob.glob(
                os.path.join(ROOT, "dogfooding", sub, "*.md")
            )
        ]
    )

    for path in paths:
        metadata = _front_matter(path)
        if not metadata:
            raise ValidationError(f"{path}: missing front matter")
        for key in ("id", "type", "title", "status", "created_at", "updated_at"):
            if key not in metadata:
                raise ValidationError(f"{path}: missing {key}")
        doc_id = metadata["id"]
        if doc_id in ids:
            raise ValidationError(f"duplicate document id {doc_id}")
        ids[doc_id] = path

    for path in paths:
        metadata = _front_matter(path)
        for related_id in metadata.get("related", []):
            if related_id not in ids:
                raise ValidationError(f"{path}: unresolved related id {related_id}")

    print(f"{len(paths)} documents validated; ids and related refs resolved")


def validate_markdown_links():
    paths = sorted(glob.glob(os.path.join(ROOT, "**", "*.md"), recursive=True))

    for path in paths:
        with open(path, encoding="utf-8") as handle:
            text = handle.read()
        for link in MARKDOWN_LINK_RE.findall(text):
            if re.match(r"(?:https?://|#)", link):
                continue
            target_path = link.split("#", 1)[0]
            target = os.path.abspath(os.path.join(os.path.dirname(path), target_path))
            if not os.path.exists(target):
                raise ValidationError(f"{path}: broken markdown link {link}")

    print(f"{len(paths)} Markdown files checked; local links resolved")


def validate_cases():
    paths = sorted(
        glob.glob(
            os.path.join(
                ROOT, "tests", "conformance", "cases", "*.yml"
            )
        )
    )
    if not paths:
        raise ValidationError("no conformance cases found")

    ids = {}
    for path in paths:
        try:
            with open(path, encoding="utf-8") as handle:
                test_case = yaml.safe_load(handle.read())
        except yaml.YAMLError as error:
            raise ValidationError(f"{path}: invalid YAML: {error}") from error
        for key in (
            "id",
            "required",
            "operation",
            "actor_ref",
            "authorities",
            "items",
            "request",
            "expected",
        ):
            if key not in test_case:
                raise ValidationError(f"{path}: missing {key}")
        for key in ("outcome", "mutation_count", "escalation_required"):
            if key not in test_case["expected"]:
                raise ValidationError(f"{path}: missing expected.{key}")
        case_id = test_case["id"]
        if case_id in ids:
            raise ValidationError(f"duplicate conformance case id {case_id}")
        ids[case_id] = path

    print(f"{len(paths)} conformance case files validated")


def validate_skills():
    paths = sorted(glob.glob(os.path.join(ROOT, "skills", "*", "SKILL.md")))
    allowed = {"name", "description", "license", "allowed-tools", "metadata"}

    for path in paths:
        metadata = _front_matter(path)
        if not metadata:
            raise ValidationError(f"{path}: missing skill front matter")

        unexpected = set(metadata.keys()) - allowed
        if unexpected:
            raise ValidationError(f"{path}: unexpected keys {', '.join(sorted(unexpected))}")

        name = metadata.get("name")
        description = metadata.get("description")
        if not (
            isinstance(name, str)
            and re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", name)
            and len(name) <= 64
        ):
            raise ValidationError(f"{path}: invalid skill name")
        if not (
            isinstance(description, str)
            and len(description) <= 1024
            and not re.search(r"[<>]", description)
        ):
            raise ValidationError(f"{path}: invalid skill description")

        openai_path = os.path.join(os.path.dirname(path), "agents", "openai.yaml")
        if not os.path.isfile(openai_path):
            raise ValidationError(f"{path}: missing agents/openai.yaml")
        with open(openai_path, encoding="utf-8") as handle:
            openai = yaml.safe_load(handle.read())
        interface = openai["interface"]
        short_description = interface["short_description"]
        if not (isinstance(short_description, str) and 25 <= len(short_description) <= 64):
            raise ValidationError(
                f"{openai_path}: short_description must be 25-64 characters"
            )
        if f"${name}" not in interface["default_prompt"]:
            raise ValidationError(
                f"{openai_path}: default_prompt must mention ${name}"
            )

    print(f"{len(paths)} skills validated")


def validate_authority():
    """Dogfood the shipped Authority gap checker against our own Knowledge root.

    Uses the same product artifact users run (skills/.../check-authority) so
    Dialogue's own registry is held to the invariant it ships.
    """
    checker = os.path.join(
        ROOT, "skills", "dialogue-knowledge", "scripts", "check-authority"
    )
    document_root = os.path.join(ROOT, "dogfooding")
    result = subprocess.run(
        [sys.executable, checker, "--document-root", document_root],
        check=False,
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        raise ValidationError(
            "authority gap detected (C3/C4 approved by unregistered Human Authority):\n"
            + (result.stdout or result.stderr)
        )
    data = json.loads(result.stdout or "{}")
    soft = data.get("soft_gaps", [])
    print(
        f"authority registry reconciled; {data.get('active_authorities', 0)} "
        f"active authorities, {len(soft)} soft gap(s)"
    )
    for gap in soft:
        print(f"  soft gap: {gap['actor_ref']} (first seen {gap['first_seen']})")


def main():
    try:
        validate_schemas()
        validate_documents()
        validate_markdown_links()
        validate_cases()
        validate_skills()
        validate_authority()
    except ValidationError as error:
        print(str(error), file=sys.stderr)
        return 1

    sys.stdout.flush()
    runner = os.path.join(SCRIPTS, "check_conformance.py")
    if subprocess.run([sys.executable, runner], check=False).returncode != 0:
        return 1

    print("repository validation passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
