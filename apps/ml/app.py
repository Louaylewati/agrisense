"""AgriSense - scene-aware demo interface.

A small Streamlit app that wraps the hierarchy in ``src.hierarchy``:

1. the **scene** model routes a photo to leaf / soil / tree;
2. that subject's attribute models describe the condition (and type/species).

Nothing is simulated: every number comes from a promoted checkpoint in
``artifacts/``. The original leaf model is still reachable by choosing
**Leaf** in the sidebar, and its details are shown in the sidebar panel.

Launch (from apps/ml)::

    .\\venv\\Scripts\\python.exe -m streamlit run app.py
"""
from __future__ import annotations

import io
import sys
from html import escape
from pathlib import Path

import streamlit as st
from PIL import Image, ImageOps, UnidentifiedImageError

ROOT = Path(__file__).resolve().parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from src import ARTIFACTS_DIR  # noqa: E402
from src.hierarchy import describe_pipeline, predict_hierarchical, resolve_task_checkpoint  # noqa: E402
from src.infer import load_model  # noqa: E402 - model details panel
from src.taxonomy import SUBJECT_DISPLAY  # noqa: E402

CHECKPOINT = ARTIFACTS_DIR / "best_model.pt"
SUPPORTED_TYPES = ["jpg", "jpeg", "png", "bmp", "webp"]
SUBJECT_CHOICES = {"Auto-detect": None, "Leaf": "leaf", "Soil": "soil", "Tree": "tree"}
SUBJECT_ICON = {"leaf": "🍃", "soil": "🌱", "tree": "🌳"}

st.set_page_config(
    page_title="AgriSense · Leaf / Soil / Tree",
    page_icon="🌿",
    layout="wide",
)

_CSS = """
<style>
.stApp { background: #ffffff; }
#MainMenu, footer { visibility: hidden; }
.block-container { padding-top: 1.6rem; max-width: 1150px; }

.ag-header {
    background: linear-gradient(90deg, #1b5e20 0%, #2e7d32 55%, #66bb6a 100%);
    color: #ffffff; padding: 1.5rem 1.9rem; border-radius: 16px;
    margin-bottom: 1.4rem; box-shadow: 0 8px 22px rgba(46, 125, 50, 0.20);
}
.ag-header h1 { margin: 0; font-size: 1.95rem; letter-spacing: .2px; }
.ag-header p { margin: .4rem 0 0; opacity: .93; font-size: 1rem; }

.ag-card {
    border: 1px solid #e3eee3; border-radius: 16px; padding: 1.25rem 1.5rem;
    background: #ffffff; box-shadow: 0 4px 14px rgba(0, 0, 0, 0.04); height: 100%;
}
.result-label { text-transform: uppercase; letter-spacing: .14em; font-size: .72rem;
    font-weight: 700; color: #6b8f6b; }
.result-class { font-size: 2.5rem; font-weight: 800; color: #1b5e20; margin: .15rem 0 .35rem; }
.result-hint { color: #5f6b5f; font-size: .95rem; margin-bottom: .9rem; }
.pill { display: inline-block; background: #e8f5e9; color: #2e7d32; border-radius: 999px;
    padding: .18rem .65rem; font-size: .78rem; font-weight: 600; margin-right: .4rem; }
.pill.warn { background: #fff3e0; color: #e65100; }

.score-row { display: flex; align-items: center; gap: .75rem; margin: .5rem 0; }
.score-name { width: 110px; font-weight: 600; color: #33413a; }
.score-bar { flex: 1; height: 12px; background: #eef4ee; border-radius: 999px; overflow: hidden; }
.score-fill { height: 100%; background: #66bb6a; border-radius: 999px; }
.score-fill.top { background: #2e7d32; }
.score-val { width: 62px; text-align: right; color: #33413a; font-variant-numeric: tabular-nums; }

div.stButton > button[kind="primary"] {
    background: #2e7d32; color: #ffffff; border: none;
    border-radius: 10px; padding: .55rem 1.2rem; font-weight: 600;
}
div.stButton > button[kind="primary"]:hover { background: #1b5e20; color: #ffffff; }
[data-testid="stFileUploaderDropzone"] {
    border: 2px dashed #a5d6a7; background: #f7fbf7; border-radius: 14px;
}
.ag-empty {
    border: 1px dashed #cfe6cf; border-radius: 16px; padding: 2.2rem 1.5rem;
    text-align: center; color: #7d8f7d; background: #fbfefb;
}
.ag-empty .big { font-size: 2.4rem; }
</style>
"""
st.markdown(_CSS, unsafe_allow_html=True)


def _available_checkpoints() -> dict[str, bool]:
    return {
        row["task"]: resolve_task_checkpoint(row["task"]).exists()
        for row in describe_pipeline()
    }


def _render_leaf_model_details() -> None:
    """Sidebar panel from the original leaf-only demo (now the Leaf branch)."""
    try:
        _model, meta, _device = load_model(str(CHECKPOINT), "cpu")
    except FileNotFoundError:
        st.error(
            "No trained model found at `artifacts/best_model.pt`.\n\n"
            "Train one first:\n\n`python -m src.train --promote`"
        )
        return
    except Exception as exc:  # pragma: no cover - defensive
        st.error(f"Could not load the model: {exc}")
        return

    st.write(f"**Architecture:** {meta['arch']}")
    st.write(f"**Classes:** {', '.join(meta['class_names'])}")
    st.write(f"**Input size:** {meta['image_size']} px")
    if meta.get("val_accuracy") is not None:
        st.write(f"**Validation accuracy:** {meta['val_accuracy'] * 100:.1f}%")
    st.caption(f"Checkpoint: `artifacts/{CHECKPOINT.name}`")
    st.caption(f"Model version: `{meta['version']}`")


def _score_bars(scores: dict, chosen: str) -> str:
    bars = ""
    for name, value in sorted(scores.items(), key=lambda kv: kv[1], reverse=True):
        pct = value * 100
        top = " top" if name == chosen else ""
        bars += (
            '<div class="score-row">'
            f'<div class="score-name">{escape(str(name))}</div>'
            f'<div class="score-bar"><div class="score-fill{top}" style="width:{pct:.1f}%"></div></div>'
            f'<div class="score-val">{pct:.1f}%</div>'
            "</div>"
        )
    return bars


def _render_result(result: dict) -> None:
    subject = result["subject"]
    condition = result.get("condition") or "Unknown"
    confidence = (result.get("condition_confidence") or 0.0) * 100
    icon = SUBJECT_ICON.get(subject, "🌿")

    pills = []
    if result.get("subject_confidence") is not None:
        pills.append(f'<span class="pill">Scene {result["subject_confidence"] * 100:.1f}%</span>')
    pills.append(f'<span class="pill">Confidence {confidence:.1f}%</span>')
    pills.append(f'<span class="pill">{result["inference_ms"]:.0f} ms</span>')
    for name in result.get("missing_tasks", []):
        pills.append(f'<span class="pill warn">missing {escape(name)}</span>')

    st.markdown(
        '<div class="ag-card">'
        '<div class="result-label">Detected subject</div>'
        f'<div class="result-class">{icon} {escape(result["subject_display"])}</div>'
        '<div class="result-label">Primary condition</div>'
        f'<div class="result-class">{escape(condition)}</div>'
        f'{"".join(pills)}'
        "</div>",
        unsafe_allow_html=True,
    )

    if result.get("subject_scores"):
        with st.expander("Stage 1 · leaf / soil / tree scores"):
            st.markdown(
                _score_bars(result["subject_scores"], subject), unsafe_allow_html=True
            )

    for entry in result["attributes"].values():
        st.markdown(
            f'<div class="result-label" style="margin-top:1.1rem">'
            f'{escape(entry["title"])} · {escape(entry["arch"])}</div>',
            unsafe_allow_html=True,
        )
        st.markdown(
            f'<div style="font-size:1.4rem;font-weight:700;color:#1b5e20">'
            f'{escape(entry["label"])}</div>'
            + _score_bars(entry["scores"], entry["label"]),
            unsafe_allow_html=True,
        )


def main() -> None:
    st.markdown(
        '<div class="ag-header">'
        "<h1>🌿 AgriSense</h1>"
        "<p>One photo → leaf / soil / tree → condition, moisture, type, health and species</p>"
        "</div>",
        unsafe_allow_html=True,
    )

    available = _available_checkpoints()
    with st.sidebar:
        st.markdown("### Models")
        for row in describe_pipeline():
            ready = available[row["task"]]
            st.write(f"{'✅' if ready else '⬜'} **{row['task']}** — {row['title']}")
        st.caption("Train any missing model with `python -m src.train --task <name> --promote`.")

        st.markdown("### Routing")
        subject_label = st.radio(
            "Subject",
            list(SUBJECT_CHOICES),
            help="Auto-detect uses the scene model. Pick a subject to skip stage 1.",
        )
        subject = SUBJECT_CHOICES[subject_label]

        if subject is None and not available["scene"]:
            st.warning("Scene checkpoint missing — choose a subject manually.")
        if subject and not any(
            available[row["task"]]
            for row in describe_pipeline()
            if row["subject"] == subject
        ):
            st.error(f"No {subject} attribute checkpoints found.")

        with st.expander("Leaf model details (best_model.pt)"):
            _render_leaf_model_details()

    uploaded = st.file_uploader(
        "Upload a photo",
        type=SUPPORTED_TYPES,
        help="JPG, JPEG, PNG, BMP or WEBP. Leaf close-ups, soil and whole trees all work.",
    )

    if uploaded is None:
        st.markdown(
            '<div class="ag-empty">'
            '<div class="big">📤</div>'
            "<p>Upload a photo, then click <b>Predict</b>.</p>"
            "</div>",
            unsafe_allow_html=True,
        )
        return

    if uploaded.size > 15 * 1024 * 1024:
        st.error("That file is larger than 15 MB. Please upload a smaller image.")
        return

    raw = uploaded.getvalue()
    try:
        image = Image.open(io.BytesIO(raw))
        image.load()
    except (UnidentifiedImageError, OSError, ValueError):
        st.error("This file could not be read as an image. Please upload a valid JPG/PNG photo.")
        return
    image = ImageOps.exif_transpose(image)

    col_image, col_result = st.columns([1, 1.15], gap="large")

    with col_image:
        st.image(image, caption=uploaded.name, width="stretch")

    with col_result:
        predict_clicked = st.button("🔍 Predict", type="primary", width="stretch")
        file_id = f"{uploaded.name}:{uploaded.size}:{subject_label}"
        if predict_clicked:
            with st.spinner("Running the hierarchy…"):
                try:
                    result = predict_hierarchical(image, subject=subject)
                except Exception as exc:  # pragma: no cover - demo guard
                    st.session_state.pop("result", None)
                    st.error(f"Prediction failed: {exc}")
                else:
                    st.session_state["result"] = result
                    st.session_state["result_file"] = file_id

        stored = st.session_state.get("result")
        if stored is not None and st.session_state.get("result_file") == file_id:
            _render_result(stored)
        elif not predict_clicked:
            st.markdown(
                '<div class="ag-empty">'
                '<div class="big">🌿</div>'
                "<p>Click <b>Predict</b> to classify this photo.</p>"
                "</div>",
                unsafe_allow_html=True,
            )

    st.caption(
        "Predictions come from the trained checkpoints — nothing is simulated. "
        "Choose a subject in the sidebar to bypass the scene model."
    )


main()
