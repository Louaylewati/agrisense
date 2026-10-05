# AgriSense – Machine Learning Pipeline

A production-ready, CPU-first leaf disease classifier for AgriSense. It classifies leaf images into three disease states: **Healthy**, **Powdery mildew**, and **Rust**. The pipeline is designed to run entirely on local hardware, work out-of-the-box with synthetic data, and transition to the real Kaggle dataset with zero code changes.

The ML module is self-contained and exposes a single inference function (`predict()`) for the Django backend to consume—no image preprocessing or ML logic is expected on the backend side.

---

## 1. Project Summary

- **Problem:** Automated detection of common leaf diseases from RGB images.
- **Classes (fixed & stable):** `Healthy` (0), `Powdery` (1), `Rust` (2). These IDs are contract-stable and must never be re-ordered.
- **Dataset (target):** [`rashikrahmanpritom/plant-disease-recognition-dataset`](https://www.kaggle.com/datasets/rashikrahmanpritom/plant-disease-recognition-dataset) (3 classes). This project does **not** use PlantVillage (38 classes) by design.
- **Approach:** Transfer learning with ImageNet-pretrained backbones (MobileNetV2, EfficientNet-B0, ResNet34), trained with cross-entropy on logits, evaluated with class-balanced metrics.
- **Deployment model:** Python package/module consumed by `apps/backend` (Django). No AWS services, no Docker, no cloud deployment code in this module.
- **Status:** End-to-end verified with synthetic data. 23 unit/integration tests pass.

---
