"""Minimal HTTP inference API for AgriSense.

Wraps ``src.infer.predict`` so the Flutter app (or any client) can request a
real diagnosis over HTTP instead of importing Python.

Run from ``apps/ml``::

    python -m uvicorn serve:app --host 0.0.0.0 --port 8000

Then point the mobile app at it:

* Android emulator : ``http://10.0.2.2:8000``
* iOS simulator    : ``http://127.0.0.1:8000``
* physical phone   : ``http://<your-lan-ip>:8000``

The checkpoint defaults to ``artifacts/best_model.pt``; override it with the
``AGRISENSE_CHECKPOINT`` environment variable.
"""
from __future__ import annotations

import os

from fastapi import FastAPI, File, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware

from src.infer import predict, warmup

MAX_UPLOAD_BYTES = 15 * 1024 * 1024
CHECKPOINT = os.environ.get("AGRISENSE_CHECKPOINT")

app = FastAPI(title="AgriSense Inference API", version="1.0.0")

# The demo runs on-device / on a LAN, so allow any origin during development.
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.get("/health")
def health() -> dict:
    """Report the loaded model and a warm inference timing."""
    try:
        return {"status": "ok", **warmup(CHECKPOINT)}
    except FileNotFoundError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc
    except Exception as exc:  # pragma: no cover - defensive
        raise HTTPException(status_code=500, detail=str(exc)) from exc


@app.post("/predict")
async def predict_endpoint(file: UploadFile = File(...)) -> dict:
    """Classify one leaf image and return the prediction contract."""
    if not file.content_type or not file.content_type.startswith("image/"):
        raise HTTPException(status_code=415, detail="upload an image file")

    raw = await file.read()
    if not raw:
        raise HTTPException(status_code=400, detail="empty file")
    if len(raw) > MAX_UPLOAD_BYTES:
        raise HTTPException(status_code=413, detail="file too large (max 15 MB)")

    try:
        return predict(raw, checkpoint=CHECKPOINT)
    except FileNotFoundError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(status_code=422, detail=f"could not process image: {exc}") from exc


if __name__ == "__main__":
    import uvicorn

    uvicorn.run("serve:app", host="0.0.0.0", port=int(os.environ.get("PORT", "8000")))
