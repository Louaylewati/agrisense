# Prediction API contract — AgriSense ML → Django backend

**Owner:** ML workstream (`apps/ml`)
**Consumer:** Django backend (`apps/backend`) — teammate
**Status:** agreed shape, pending teammate confirmation

The backend never touches pixels or tensors. It calls one function.

---

## 1. The call

```python
import sys
sys.path.insert(0, "apps/ml")          # or however the backend adds it to the path

from src.infer import predict

result = predict(image_bytes)
```

`predict()` accepts any of:

| input | notes |
|---|---|
| `bytes` / `bytearray` | **preferred** — raw body of a multipart upload |
| `str` / `pathlib.Path` | filesystem path, for scripts and tests |
| `PIL.Image.Image` | any mode; converted to RGB internally |
| `numpy.ndarray` | HWC `uint8` |

The model is loaded **once per process** and cached (`functools.lru_cache`), so
per-request cost is a single forward pass (~15–60 ms on CPU, measured).

---

## 2. The response

```json
{
  "predicted_class": "Rust",
  "confidence": 0.8724,
  "class_id": 2,
  "scores": { "Healthy": 0.0462, "Powdery": 0.0814, "Rust": 0.8724 },
  "model_version": "effnet_b0_laststage-20261005",
  "arch": "efficientnet_b0",
  "inference_ms": 15.71
}
```

| field | type | guarantee |
|---|---|---|
| `predicted_class` | string | one of `CLASSES` in `src/config.py` |
| `confidence` | float `0..1` | softmax of the winning logit, rounded to 4 dp |
| `class_id` | int | index into `CLASSES`; `0=Healthy, 1=Powdery, 2=Rust` |
| `scores` | object | full probability per class, sums to `1.0` (±0.01) |
| `model_version` | string | **change this whenever the weights change** |
| `arch` | string | backbone used |
| `inference_ms` | float | server-side timing, useful for monitoring |

Errors:

| situation | raise |
|---|---|
| undecodable image | `TypeError` / PIL `UnidentifiedImageError` → backend returns **422** |
| checkpoint missing | `FileNotFoundError` → backend returns **500** (deployment error, not user error) |

---

## 3. Decisions the backend can rely on

1. **Preprocessing is the ML side's job.** Send any JPEG/PNG at any resolution;
   resize, RGB conversion, EXIF rotation and ImageNet normalisation all happen
   inside `predict()`. The backend must not resize or normalise.
2. **No "unknown" class.** The model always returns one of the three real
   classes. Deciding what to do with a low-confidence prediction is the app's
   job, not the model's.
3. **Softmax is applied exactly once**, inside `predict()`. The model returns
   logits.
4. **`model_version` must be stored** with every prediction, so results logged
   before a retrain can be interpreted correctly. This is what makes the
   human-in-the-loop correction data trustworthy later.
5. **Class ids are stable** and come from `src/config.py`. They will not be
   renumbered without a version bump.

---

## 4. Suggested REST shape (backend-owned)

```
POST /api/diagnoses
  Content-Type: multipart/form-data
  file=<image>
  crop_type=<string>          # optional metadata
  latitude=<float>            # optional
  longitude=<float>           # optional

201 Created
{
  "id": 42,
  "predicted_class": "Rust",
  "confidence": 0.8724,
  "scores": { ... },
  "model_version": "effnet_b0_laststage-20261005",
  "created_at": "..."
}
```

## 5. Confidence threshold (app-owned)

Recommended starting point, to be tuned once real field data exists:

| confidence | app behaviour |
|---|---|
| `>= 0.70` | show diagnosis + advisory |
| `0.45 – 0.70` | show tentative diagnosis, prompt for another photo |
| `< 0.45` | advise re-capture, offer manual category choice |

The ML side should not hard-code this.

## 6. Prediction logging (stretch goal)

When the human-in-the-loop workflow is built, the backend should append one row
per prediction:

```
timestamp, image_hash, model_version, predicted_class, confidence,
scores_json, crop_type, latitude, longitude, corrected_label
```

`corrected_label` is the human correction — it is the asset that lets the model
improve later. Log it locally under `data/` or `logs/`; do not commit it.

---

## 7. Handoff checklist

- [ ] Teammate confirms the response field names
- [ ] Weights shared via drive link, **not** committed to git
- [ ] `MODEL_CARD.md` filled in with the final metrics
- [ ] Teammate runs `python scripts/smoke_contract.py` against a shared drive image
- [ ] Flutter thresholds agreed (section 5)