"""Label taxonomy and task registry for the scene-aware AgriSense model.

The project answers two questions for one photo:

1. **Subject** - is this a leaf, soil, or tree?  (the ``scene`` task)
2. **Attributes** - what is the condition/type of that subject?

Keeping the taxonomy in one module means training, checkpoints, the CLI and
inference all agree on class names and their order (which is the label id).
Nothing here imports torch, so it is cheap and safe to import anywhere.
"""
from __future__ import annotations

from dataclasses import dataclass

# --- stage 1: what is in the photo? -----------------------------------------
SUBJECTS: tuple[str, ...] = ("leaf", "soil", "tree")
SUBJECT_LABEL_TO_IDX: dict[str, int] = {name: i for i, name in enumerate(SUBJECTS)}
SUBJECT_DISPLAY: dict[str, str] = {"leaf": "Leaf", "soil": "Soil", "tree": "Tree"}

# --- stage 2: per-subject attributes ----------------------------------------
LEAF_CLASSES: tuple[str, ...] = ("Healthy", "Powdery", "Rust")
SOIL_MOISTURE_CLASSES: tuple[str, ...] = ("Dry", "Moderate", "Wet")
SOIL_TYPE_CLASSES: tuple[str, ...] = ("Alluvial", "Black", "Clay", "Red")
TREE_HEALTH_CLASSES: tuple[str, ...] = ("Healthy", "Damaged")
TREE_SPECIES_CLASSES: tuple[str, ...] = ("Mango", "Kikar", "Sufaida")


@dataclass(frozen=True)
class TaskSpec:
    """One trainable classifier in the hierarchy.

    Attributes:
        name: stable id, also used in output dictionaries.
        subject: which subject this task belongs to (``scene`` for stage 1).
        kind: ``subject``, ``condition`` or ``attribute``.
        classes: ordered class names; the index is the label id.
        relative_data_dir: folder under ``apps/ml/data`` (empty for the leaf
            dataset, which keeps the original ``data/{split}/{class}`` layout).
        artifact: default checkpoint filename under ``artifacts/``.
        title: human-readable name for UIs and reports.
        primary: if True, its prediction is surfaced as ``condition``.
    """

    name: str
    subject: str
    kind: str
    classes: tuple[str, ...]
    relative_data_dir: str
    artifact: str
    title: str
    primary: bool = False

    @property
    def data_parts(self) -> tuple[str, ...]:
        return tuple(part for part in self.relative_data_dir.split("/") if part)


SCENE = TaskSpec(
    name="scene",
    subject="scene",
    kind="subject",
    classes=SUBJECTS,
    relative_data_dir="scene",
    artifact="scene_best.pt",
    title="Photo subject (leaf / soil / tree)",
)

LEAF_CONDITION = TaskSpec(
    name="leaf_condition",
    subject="leaf",
    kind="condition",
    classes=LEAF_CLASSES,
    relative_data_dir="",
    artifact="best_model.pt",
    title="Leaf condition",
    primary=True,
)

SOIL_MOISTURE = TaskSpec(
    name="soil_moisture",
    subject="soil",
    kind="condition",
    classes=SOIL_MOISTURE_CLASSES,
    relative_data_dir="soil/moisture",
    artifact="soil_moisture_best.pt",
    title="Soil moisture",
    primary=True,
)

SOIL_TYPE = TaskSpec(
    name="soil_type",
    subject="soil",
    kind="attribute",
    classes=SOIL_TYPE_CLASSES,
    relative_data_dir="soil/type",
    artifact="soil_type_best.pt",
    title="Soil type",
)

TREE_HEALTH = TaskSpec(
    name="tree_health",
    subject="tree",
    kind="condition",
    classes=TREE_HEALTH_CLASSES,
    relative_data_dir="tree/health",
    artifact="tree_health_best.pt",
    title="Tree health",
    primary=True,
)

TREE_SPECIES = TaskSpec(
    name="tree_species",
    subject="tree",
    kind="attribute",
    classes=TREE_SPECIES_CLASSES,
    relative_data_dir="tree/species",
    artifact="tree_species_best.pt",
    title="Tree species",
)

TASKS: dict[str, TaskSpec] = {
    spec.name: spec
    for spec in (
        SCENE,
        LEAF_CONDITION,
        SOIL_MOISTURE,
        SOIL_TYPE,
        TREE_HEALTH,
        TREE_SPECIES,
    )
}


def task_spec(name: str) -> TaskSpec:
    """Look up a task by name with a helpful error message."""
    try:
        return TASKS[name]
    except KeyError:
        raise KeyError(f"unknown task '{name}'. Available: {sorted(TASKS)}") from None


def tasks_for_subject(subject: str) -> tuple[TaskSpec, ...]:
    """Attribute tasks for a subject, primary (condition) first."""
    subject = subject.lower()
    if subject not in SUBJECTS:
        raise ValueError(f"unknown subject '{subject}'. Expected one of {SUBJECTS}")
    found = [spec for spec in TASKS.values() if spec.subject == subject]
    return tuple(sorted(found, key=lambda spec: (not spec.primary, spec.name)))
