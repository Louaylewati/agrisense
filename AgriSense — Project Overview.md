# AgriSense — Project Overview

Oct 14, 2026 · @lewyyy

## Summary

AgriSense lets a farmer photograph a crop leaf on a phone and get a disease diagnosis from a deep learning model, with agronomists verifying the results on a web dashboard.

It is a final-year Computer Science Engineering project built by two people on one shared repository ([github.com/Louaylewati/agrisense](https://github.com/Louaylewati/agrisense)). Four parts make up the system: a Django REST API, an Angular dashboard, a Flutter app for farmers, and an image classification model. Ionic was dropped from the scope and will be a separate project.

## Goals and scope

The goal is a working end-to-end diagnosis loop within the 10-week plan: photo in, prediction out, human review, measurable model accuracy.

**In scope**

- Farmer app: photo capture, crop and location tagging, offline queue with sync on reconnect, result screen, submission history.
- Deep learning: transfer-learning leaf classifier on PlantVillage, evaluated with accuracy, F1 and a confusion matrix.
- Django REST API: authentication, role-based access, submissions, diagnoses, corrections, audit log.
- Angular dashboard: submission review queue, agronomist corrections, trend charts and filters.
- Security and quality checks mapped to the ISO/IEC 25010 table in the course brief.

**Out of scope**

- Ionic dashboard (becomes its own project) and AWS hosting.
- Video or multi-image diagnosis, language-model advice, marketplace features.

## Roles and workflow

Three roles with different rights meet the brief's minimum, and every submission moves through four statuses.

| Role | Can do | Cannot do |
| --- | --- | --- |
| Farmer | Submit photos, see own diagnoses and history | See other farmers' data, correct diagnoses |
| Agronomist | See all submissions, confirm or correct diagnoses, view trends | Manage users, read the audit log |
| Admin | Everything an agronomist can, plus user management and the audit log | Nothing is blocked |

Proposed status workflow, with the rule that each step needs the right role:

1. Submitted: the farmer uploads a photo with crop and location.
2. Diagnosed: the model returns a class, a confidence score and advice text.
3. Reviewed: an agronomist confirms or corrects the diagnosis.
4. Closed: the case is archived and its verified label joins the retraining set.

## Domain model and business rules

Six entities carry the data, and six explicit rules, each testable with pytest, keep it consistent.

| Entity | Holds | Linked to |
| --- | --- | --- |
| User | Username, email, role | Farmer or agronomist profile of the same table |
| Crop | Name, category | Many submissions |
| Region | Name, country | Many submissions |
| Submission | Image, latitude, longitude, status, timestamp | One farmer, one crop, one region, one diagnosis |
| Diagnosis | Predicted class, confidence, advice text | One submission, at most one correction |
| Correction | Corrected class, notes, timestamp | One diagnosis, one agronomist |

Business rules:

1. A farmer can only read and list their own submissions.
2. Only an agronomist or admin can create a correction.
3. A submission has at most one diagnosis, and a diagnosis at most one correction.
4. Status only advances in order (submitted, diagnosed, reviewed, closed); skipping or going back is rejected.
5. Uploads are images only and at most 5 MB.
6. Five failed logins lock the account for one hour.
7. Reference data (crop, region, disease) still used by a submission, diagnosis or correction cannot be deleted.
8. A farmer can edit or delete their own submission only while it is still waiting for the model (status submitted).

Open question: the brief asks for at least one many-to-many relation. Every link above is one-to-many, so adding a Disease entity linked many-to-many to Crop would cover it.

## Security and quality

Security is layered in the API, and each ISO/IEC 25010 characteristic has one measurable requirement and a tool that checks it.

**Security measures already configured**

- JWT in httpOnly cookies, 10-minute access tokens, rotating refresh tokens with a blacklist, and a CSRF check on every cookie-authenticated request.
- Argon2 password hashing and a 12-character minimum password.
- Login lockout after 5 failures (django-axes) and request throttles of 30 per minute anonymous, 120 per minute signed in.
- Audit log of changes to submissions, diagnoses and corrections (django-auditlog).
- CSP, nosniff and frame-deny headers, plus HTTPS redirect and HSTS when DEBUG is off.

**Verification plan**

| ISO 25010 characteristic | Requirement | Tool |
| --- | --- | --- |
| Functional suitability | Every feature in scope works and is exact | pytest, Cypress or Playwright |
| Performance efficiency | Responses under 500 ms at 20 simultaneous users | Locust |
| Compatibility | Dashboard works in 2 or more browsers | Manual multi-browser checks |
| Usability | The farmer journey is validated by real users | User acceptance session |
| Reliability | No submission lost offline; sync retries on reconnect | pytest reliability scenarios |
| Security | No known OWASP Top 10 flaws | Bandit, pip-audit, npm audit, OWASP ZAP |
| Maintainability | Layered code, test coverage at 80% or more | Ruff, pytest-cov, SonarQube |
| Portability | Install reproduces on another machine | Docker Compose |

## Team and next steps

The split is clean: Louay owns the backend and dashboard, and the teammate owns the model and the mobile app, so the API contract is the first thing to agree.

| Owner | Folder | Work |
| --- | --- | --- |
| Louay | `apps/backend` | Django REST API, security, audit log |
| Louay | `apps/dashboard` | Angular review dashboard and trend charts |
| Teammate | `apps/mobile` | Flutter farmer app with offline queue |
| Teammate | `apps/ml` | Leaf classifier, evaluation, inference function |

Next steps:

1. Write the `core` models (Crop, Region, Submission, Diagnosis, Correction) and run the first migrations.
2. Add `config/urls.py` with `/api/` routes and cookie login, refresh and logout endpoints.
3. Agree the inference contract with the teammate: image in, `{predicted_class, confidence}` out.
4. Recreate the Angular app in `apps/dashboard` now that Ionic is removed.
5. Teammate sets up Flutter and trains the first baseline model.

After the base version, the same architecture can grow into outbreak prediction from weather data, severity estimation, active learning on low-confidence cases, and periodic retraining on agronomist-verified labels.
