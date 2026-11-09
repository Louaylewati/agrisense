"""Two-stage hierarchical inference.

One photo goes through the pipeline in two steps:

1. the **scene** model decides whether it is a ``leaf``, ``soil`` or ``tree``;
2. the attribute models for that subject predict the condition/type.

The leaf branch is the original model, so ``src.infer.predict`` keeps working
exactly as before.  This module only adds the routing layer on top of it.
"""
from __future__ import annotations

from pathlib import Path
from typing import Mapping

from . import ARTIFACTS_DIR
from .infer import predict
from .taxonomy import (
    SUBJECT_DISPLAY,
    SUBJECTS,
    TaskSpec,
    task_spec,
    tasks_for_subject,
)

SCENE_TASK = task_spec("scene")


def _as_spec(task: str | TaskSpec) -> TaskSpec:
    return task_spec(task) if isinstance(task, str) else task


def _normalise_subject(subject: str) -> str:
    value = str(subject).strip().lower()
    aliases = {"leaves": "leaf", "plants": "leaf", "trees": "tree", "soils": "soil"}
    value = aliases.get(value, value)
    if value not in SUBJECTS:
        raise ValueError(f"unknown subject '{subject}'. Expected one of {SUBJECTS}")
    return value


def resolve_task_checkpoint(
    task: str | TaskSpec,
    artifacts_dir: Path | str | None = None,
    overrides: Mapping[str, Path | str] | None = None,
) -> Path:
    """Return the checkpoint path a task will use.

    ``overrides`` maps task names (``scene``, ``soil_moisture``, ...) to custom
    paths, which is what the CLI and tests use to point at a specific run.
    """
    spec = _as_spec(task)
    if overrides and spec.name in overrides and overrides[spec.name]:
        return Path(overrides[spec.name])
    base = Path(artifacts_dir) if artifacts_dir else ARTIFACTS_DIR
    return base / spec.artifact


def _attribute_entry(raw: dict, spec: TaskSpec) -> dict:
    return {
        "task": spec.name,
        "title": spec.title,
        "primary": spec.primary,
        "label": raw["predicted_class"],
        "confidence": raw["confidence"],
        "class_id": raw["class_id"],
        "scores": raw["scores"],
        "model_version": raw["model_version"],
        "arch": raw["arch"],
        "inference_ms": raw["inference_ms"],
    }


def predict_hierarchical(
    image,
    subject: str | None = None,
    checkpoints: Mapping[str, Path | str] | None = None,
    scene_checkpoint: Path | str | None = None,
    artifacts_dir: Path | str | None = None,
    device: str = "cpu",
) -> dict:
    """Classify a photo as leaf/soil/tree and then describe it.

    Args:
        image: anything accepted by :func:`src.infer.predict` (PIL image,
            bytes, path or numpy array).
        subject: optional shortcut. When given, the scene model is skipped and
            this subject's attribute models are used directly.
        checkpoints: optional ``{task_name: checkpoint_path}`` overrides.
        scene_checkpoint: optional convenience override for the scene model.
        artifacts_dir: directory holding the promoted checkpoints. Defaults to
            ``apps/ml/artifacts``.
        device: ``"cpu"``, ``"cuda"`` or ``"auto"``.

    Returns:
        A dictionary with the chosen subject, its primary condition, all
        attribute predictions, and the raw scene prediction.
    """
    overrides = dict(checkpoints or {})
    if scene_checkpoint:
        overrides["scene"] = scene_checkpoint

    scene_output: dict | None = None
    if subject is None:
        scene_path = resolve_task_checkpoint(SCENE_TASK, artifacts_dir, overrides)
        if not scene_path.exists():
            raise FileNotFoundError(
                f"no scene checkpoint at {scene_path}. Train it first:\n"
                "  python -m src.train --task scene --promote\n"
                "or pass subject='leaf'/'soil'/'tree' to skip scene routing."
            )
        scene_output = predict(image, checkpoint=str(scene_path), device=device)
        chosen = _normalise_subject(scene_output["predicted_class"])
    else:
        chosen = _normalise_subject(subject)

    attributes: dict[str, dict] = {}
    missing: list[str] = []
    for spec in tasks_for_subject(chosen):
        path = resolve_task_checkpoint(spec, artifacts_dir, overrides)
        if not path.exists():
            missing.append(spec.name)
            continue
        raw = predict(image, checkpoint=str(path), device=device)
        attributes[spec.name] = _attribute_entry(raw, spec)

    primary_name = next(
        (name for name, entry in attributes.items() if entry["primary"]),
        next(iter(attributes), None),
    )
    primary = attributes.get(primary_name) if primary_name else None

    versions = [entry["model_version"] for entry in attributes.values()]
    if scene_output is not None:
        versions.insert(0, scene_output["model_version"])

    total_ms = sum(entry["inference_ms"] for entry in attributes.values())
    if scene_output is not None:
        total_ms += scene_output["inference_ms"]

    result = {
        "subject": chosen,
        "subject_display": SUBJECT_DISPLAY[chosen],
        "condition": primary["label"] if primary else None,
        "condition_confidence": primary["confidence"] if primary else None,
        "condition_task": primary["task"] if primary else None,
        "attributes": attributes,
        "missing_tasks": missing,
        "model_version": "+".join(versions) if versions else None,
        "inference_ms": round(total_ms, 2),
    }
    if scene_output is not None:
        result["subject_confidence"] = scene_output["confidence"]
        result["subject_scores"] = scene_output["scores"]
        result["scene"] = scene_output
    return result


def describe_pipeline() -> list[dict]:
    """Machine-readable description of the hierarchy (used by docs and tests)."""
    order = [SCENE_TASK, *tasks_for_subject("leaf"), *tasks_for_subject("soil"), *tasks_for_subject("tree")]
    return [
        {
            "task": spec.name,
            "subject": spec.subject,
            "kind": spec.kind,
            "title": spec.title,
            "classes": list(spec.classes),
            "primary": spec.primary,
            "artifact": spec.artifact,
            "data_dir": spec.relative_data_dir or ".",
        }
        for spec in order
    ]


__all__ = [
    "SCENE_TASK",
    "describe_pipeline",
    "predict_hierarchical",
    "resolve_task_checkpoint",
]
