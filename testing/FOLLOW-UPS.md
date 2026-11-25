# Testing: open follow-ups (working notes, not part of the report)

The report is [`README.md`](README.md) and only contains completed work. This file keeps what is
still open, so work can be picked up later. Update it after each work session.

## Needs a person (cannot be done by the assistant)

- [ ] Install the WebKit system libraries (sudo), then run the E2E suite on all three browsers:
      `cd testing/e2e && sudo env PATH=$PATH npx playwright install-deps webkit`, then
      `npm run test:e2e` (the default runs Chromium, Firefox and WebKit).
- [ ] User-acceptance session (ISO 6.4): a real person runs the farmer and agronomist
      scenarios; write the sheet (scenario, user, observations, verdict).
- [ ] Install-guide check (ISO 6.8): someone else follows the root `README.md` on another machine.
- [ ] Decide whether to commit `Cahier des Charges Projet ISO25010.pdf` (still untracked).
- [ ] Android SDK licences, if the APK build should be shown.
- [ ] Kubernetes downloads, when ready: `kubectl`, a local cluster (kind, minikube or k3d) and
      ingress-nginx; then `deploy/k8s/deploy.sh` (see `deploy/k8s/README.md`).

- [ ] **Firebase, remaining steps.** Project `agrisense-262ea` is set up for Android: app
      registered, debug SHA-1/SHA-256 added, Email/Password and Google enabled, Firestore created
      and rules deployed, `FIREBASE_PROJECT_ID` set; Firebase sign-in → backend checked end to end
      on 2026-11-11 with a throwaway account (deleted). Push key in `secrets/` (mounted via the
      git-ignored `docker-compose.override.yml`); FCM accepted it (dry run). Still to do, on a phone: email and Google sign-in, a push for each
      event (received, diagnosis ready, reviewed, new message) in foreground, background and
      closed, and that tapping one opens the right screen. A release build needs its own
      signing key's SHA-1 added in Firebase.
- [ ] iOS: add the Google `REVERSED_CLIENT_ID` URL scheme and the push capability (APNs key in
      Firebase) if the app is ever built for iPhone.

## Started, not finished

- [ ] **Fresh-clone portability script** (`testing/portability/fresh_clone.sh`,
      `testing/run.sh portability`). The first run failed before reaching the app: the snap
      Docker has a private `/tmp` and cannot see a clone made there. Fixed: the clone now goes
      to the git-ignored `testing/portability/.work/`. A second run was interrupted by the user:
      the fresh-clone stack had built and the backend was healthy, but the 5 checks never ran.
      Next: run `testing/run.sh portability` to completion. The failed run is in `RUNS.md`.
- [ ] **Rebuild the Docker images after the requirements split.** `requirements.txt` changed, so
      the next build downloads the runtime Python packages once (PyTorch is cached separately).
      The split was verified by removing the dev packages from the existing image (13/13
      container checks), not by a fresh build.

## Observations to look into

- [ ] One intermittent E2E failure in three runs (2026-11-11): right after the worker's first
      inference (7.5 s), the agronomist's sign-in stayed on "Signing in…" past the 15 s timeout.
      Two re-runs passed 28/28. Cause not confirmed; likely CPU contention between PyTorch and
      Argon2 on the same machine. Possible mitigation: limit PyTorch threads in the worker
      (`OMP_NUM_THREADS` / `torch.set_num_threads`), which would also matter under Kubernetes
      CPU limits.
- [ ] drf-spectacular warnings (from `check --deploy`): the two JWT authentication classes have no
      OpenAPI extension (44 warnings), and 19 views have no request/response schema. API
      documentation quality, not security.

## Optional

- [ ] DAST with OWASP ZAP (not run, by choice; the ZAP image is ~1.5 GB).
- [ ] ESLint (security and complexity rules) on the dashboard.
- [ ] SonarQube (duplication, debt).
- [ ] A CI run link for the Docker image build.
- [ ] Update the Scrum report (`report_agrisense/Chapitre6.tex`, `Chapitre7.tex`, conclusion):
      it still describes the removed offline mode and has `\todo` placeholders.
- [ ] Kubernetes improvements listed in `deploy/k8s/README.md` ("Not done yet").
