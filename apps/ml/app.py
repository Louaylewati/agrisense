"""AgriSense - leaf disease demo interface.

A small Streamlit app that wraps the existing inference pipeline
(`src.infer.predict` + `artifacts/best_model.pt`). It does not touch the model
or training code.

Launch (from apps/ml):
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
from src.infer import load_model, predict  # noqa: E402

CHECKPOINT = ARTIFACTS_DIR / "best_model.pt"
SUPPORTED_TYPES = ["jpg", "jpeg", "png", "bmp", "webp"]

CLASS_ICON = {"Healthy": "🌿", "Powdery": "❄️", "Rust": "🍂"}
CLASS_HINT = {
    "Healthy": "No disease detected on the leaf.",
    "Powdery": "Signs of powdery mildew detected.",
    "Rust": "Signs of leaf rust detected.",
}

st.set_page_config(
    page_title="AgriSense · Leaf Disease Classifier",
    page_icon="🍃",
    layout="wide",
)

_CSS = """
<style>
.stApp { background: #ffffff; }
#MainMenu, footer { visibility: hidden; }
.block-container { padding-top: 1.6rem; max-width: 1150px; }

.ag-header {
    background: linear-gradient(90deg, #1b5e20 0%, #2e7d32 55%, #66bb6a 100%);
    color: #ffffff;
    padding: 1.5rem 1.9rem;
    border-radius: 16px;
    margin-bottom: 1.4rem;
    box-shadow: 0 8px 22px rgba(46, 125, 50, 0.20);
}
.ag-header h1 { margin: 0; font-size: 1.95rem; letter-spacing: .2px; }
.ag-header p { margin: .4rem 0 0; opacity: .93; font-size: 1rem; }

.ag-card {
    border: 1px solid #e3eee3;
    border-radius: 16px;
    padding: 1.25rem 1.5rem;
    background: #ffffff;
    box-shadow: 0 4px 14px rgba(0, 0, 0, 0.04);
    height: 100%;
}
.result-label {
    text-transform: uppercase;
    letter-spacing: .14em;
    font-size: .72rem;
    font-weight: 700;
    color: #6b8f6b;
}
.result-class { font-size: 2.5rem; font-weight: 800; color: #1b5e20; margin: .15rem 0 .35rem; }
.result-hint { color: #5f6b5f; font-size: .95rem; margin-bottom: .9rem; }
.pill {
    display: inline-block;
    background: #e8f5e9;
    color: #2e7d32;
    border-radius: 999px;
    padding: .18rem .65rem;
    font-size: .78rem;
    font-weight: 600;
    margin-right: .4rem;
}

.score-row { display: flex; align-items: center; gap: .75rem; margin: .5rem 0; }
.score-name { width: 96px; font-weight: 600; color: #33413a; }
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


@st.cache_resource(show_spinner=False)
def _load(checkpoint: str):
    """Load the model once per process using the real inference loader."""
    return load_model(checkpoint, "cpu")


def _render_result(result: dict) -> None:
    predicted = result["predicted_class"]
    confidence = result["confidence"] * 100
    scores = result.get("scores", {})

    bars = ""
    if scores:
        ranked = sorted(scores.items(), key=lambda kv: kv[1], reverse=True)
        for name, value in ranked:
            pct = value * 100
            top = " top" if name == predicted else ""
            bars += (
                '<div class="score-row">'
                f'<div class="score-name">{escape(name)}</div>'
                f'<div class="score-bar"><div class="score-fill{top}" style="width:{pct:.1f}%"></div></div>'
                f'<div class="score-val">{pct:.1f}%</div>'
                "</div>"
            )
        bars = '<div class="result-label" style="margin-top:1.1rem">Class scores</div>' + bars

    html = (
        '<div class="ag-card">'
        '<div class="result-label">Predicted class</div>'
        f'<div class="result-class">{CLASS_ICON.get(predicted, "🍃")} {escape(predicted)}</div>'
        f'<div class="result-hint">{CLASS_HINT.get(predicted, "")}</div>'
        f'<span class="pill">Confidence {confidence:.1f}%</span>'
        f'<span class="pill">Inference {result["inference_ms"]:.1f} ms</span>'
        f'<span class="pill">{escape(result["arch"])}</span>'
        f"{bars}"
        "</div>"
    )
    st.markdown(html, unsafe_allow_html=True)



def main() -> None:
    st.markdown(
        '<div class="ag-header">'
        "<h1>🍃 AgriSense</h1>"
        "<p>Leaf disease classifier — Healthy · Powdery · Rust</p>"
        "</div>",
        unsafe_allow_html=True,
    )

    with st.sidebar:
        st.markdown("### Model")
        try:
            _model, meta, _device = _load(str(CHECKPOINT))
        except FileNotFoundError:
            st.error(
                "No trained model found at `artifacts/best_model.pt`.\n\n"
                "Train one first:\n\n"
                "`python -m src.train --promote`"
            )
            st.stop()
        except Exception as exc:  # pragma: no cover - defensive
            st.error(f"Could not load the model: {exc}")
            st.stop()

        st.write(f"**Architecture:** {meta['arch']}")
        st.write(f"**Classes:** {', '.join(meta['class_names'])}")
        st.write(f"**Input size:** {meta['image_size']} px")
        if meta.get("val_accuracy") is not None:
            st.write(f"**Validation accuracy:** {meta['val_accuracy'] * 100:.1f}%")
        st.caption(f"Checkpoint: `artifacts/{CHECKPOINT.name}`")
        st.caption(f"Model version: `{meta['version']}`")

    uploaded = st.file_uploader(
        "Upload a leaf image",
        type=SUPPORTED_TYPES,
        help="JPG, JPEG, PNG, BMP or WEBP. The image is sent to the model as-is.",
    )

    if uploaded is None:
        st.markdown(
            '<div class="ag-empty">'
            '<div class="big">📤</div>'
            "<p>Upload a leaf image, then click <b>Predict</b> to see the model's result.</p>"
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
        st.error("This file could not be read as an image. Please upload a valid JPG/PNG leaf photo.")
        return

    image = ImageOps.exif_transpose(image)

    col_image, col_result = st.columns([1, 1.15], gap="large")

    with col_image:
        st.image(image, caption=uploaded.name, width="stretch")

    with col_result:
        predict_clicked = st.button("🔍 Predict", type="primary", width="stretch")

        file_id = f"{uploaded.name}:{uploaded.size}"
        if predict_clicked:
            with st.spinner("Running the model…"):
                try:
                    result = predict(raw, checkpoint=str(CHECKPOINT))
                except Exception as exc:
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
                '<div class="big">🍃</div>'
                "<p>Click <b>Predict</b> to classify this leaf.</p>"
                "</div>",
                unsafe_allow_html=True,
            )

    st.caption(
        "Demo interface for the AgriSense ML pipeline. "
        "Predictions come from the trained checkpoint — nothing is simulated."
    )


main()
