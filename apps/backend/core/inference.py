import logging
import sys
from functools import lru_cache
from threading import Lock

from django.conf import settings

logger = logging.getLogger(__name__)
_ml_import_lock = Lock()


class InferenceUnavailable(Exception):
    """The ML runtime or promoted model checkpoint is not available."""


@lru_cache(maxsize=1)
def _load_predictor():
    ml_root = settings.BASE_DIR.parent / "ml"
    if not (ml_root / "predict_api.py").is_file():
        raise InferenceUnavailable("The AgriSense ML package is missing.")

    with _ml_import_lock:
        ml_path = str(ml_root)
        if ml_path not in sys.path:
            sys.path.insert(0, ml_path)
        try:
            from predict_api import predict
        except (ImportError, OSError) as error:
            logger.exception("Unable to load the AgriSense ML runtime.")
            raise InferenceUnavailable(
                "ML dependencies are unavailable. Install the backend dependencies "
                "using the CPU PyTorch instructions in the README."
            ) from error
    return predict


def predict_leaf_image(image_bytes: bytes) -> dict:
    predict = _load_predictor()
    try:
        return predict(image_bytes)
    except FileNotFoundError as error:
        logger.exception("The promoted AgriSense model checkpoint is missing.")
        raise InferenceUnavailable(
            "No trained model checkpoint is available. Train the model and promote "
            "it to apps/ml/artifacts/best_model.pt."
        ) from error
    except (ImportError, OSError) as error:
        logger.exception("Unable to run the AgriSense model.")
        raise InferenceUnavailable(
            "The trained model could not be loaded. Check the ML installation and checkpoint."
        ) from error
