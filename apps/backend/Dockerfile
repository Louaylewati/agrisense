# Build context: apps/ (the backend imports the ML package from ../ml).
FROM python:3.14-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /app/backend

# CPU-only PyTorch first, otherwise pip pulls the multi-GB CUDA build.
RUN pip install torch==2.14.1 torchvision==0.29.1 --index-url https://download.pytorch.org/whl/cpu

COPY backend/requirements.txt /app/backend/requirements.txt
COPY ml/requirements-lock.txt /app/ml/requirements-lock.txt
RUN pip install -r requirements.txt \
    && pip install albumentations -c /app/ml/requirements-lock.txt

COPY ml/predict_api.py /app/ml/predict_api.py
COPY ml/src /app/ml/src
COPY backend /app/backend

RUN useradd --create-home --uid 1000 agrisense \
    && mkdir -p /app/backend/media /app/backend/staticfiles /app/ml/artifacts \
    && chown -R agrisense /app/backend/media /app/backend/staticfiles
USER agrisense

EXPOSE 8000
ENTRYPOINT ["/app/backend/docker/entrypoint.sh"]
CMD ["web"]
