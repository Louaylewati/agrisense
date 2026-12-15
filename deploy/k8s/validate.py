"""Offline checks of the Kubernetes manifests (no cluster, no kubectl, nothing downloaded).

    apps/backend/venv/bin/python deploy/k8s/validate.py      # or: testing/run.sh k8s

Structure: every file parses, every kustomization entry exists and every manifest is listed.
Consistency: Service selectors match a pod template; every ConfigMap/Secret key, PVC and Service a
manifest refers to is defined; probe paths are real Django URLs; the dashboard's nginx proxies to
a Service that exists; every setting Django requires (config("X") with no default) is provided.
Good practice: resource requests and memory limits on every container, liveness and readiness
probes on long-running HTTP containers, non-root application pods, no ':latest' image tag.

It does not replace a schema check against the Kubernetes API (kubeconform or
`kubectl apply --dry-run=server`), listed as a follow-up once those tools are installed.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
K8S = ROOT / "deploy" / "k8s"
WORKLOADS = {"Deployment", "StatefulSet", "Job"}
# Containers allowed without HTTP probes, with the reason (printed in the report).
NO_PROBE = {
    "worker": "Prometheus metrics port only; a crash exits the container and Kubernetes restarts it",
    "migrate": "a Job, not a long-running service",
}
# Pods allowed to start as root, with the reason.
ROOT_ALLOWED = {
    "postgres": "the official image starts as root, then runs as the postgres user",
}

errors: list[str] = []
notes: list[str] = []


def error(message: str) -> None:
    errors.append(message)


def load_kustomization(folder: Path) -> list[dict]:
    """Returns the documents of a kustomization's resources (recursively), checking the lists."""
    kfile = folder / "kustomization.yaml"
    kust = yaml.safe_load(kfile.read_text())
    docs: list[dict] = []
    listed = set()
    for entry in kust.get("resources", []):
        target = (folder / entry).resolve()
        if target.is_dir():
            docs += load_kustomization(target)
            continue
        listed.add(target.name)
        if not target.exists():
            error(f"{kfile.relative_to(ROOT)}: lists {entry}, which does not exist")
            continue
        for doc in yaml.safe_load_all(target.read_text()):
            if doc:
                doc["__file"] = str(target.relative_to(ROOT))
                docs.append(doc)
    for manifest in folder.glob("*.yaml"):
        if manifest.name != "kustomization.yaml" and manifest.name not in listed:
            error(f"{manifest.relative_to(ROOT)} is not listed in {kfile.relative_to(ROOT)}")
    for generator in kust.get("secretGenerator", []):
        for env_file in generator.get("envs", []):
            example = folder / f"{env_file}.example"
            if not example.exists():
                error(f"{kfile.relative_to(ROOT)}: no {example.name} to document {env_file}")
            else:
                keys = [
                    line.split("=", 1)[0]
                    for line in example.read_text().splitlines()
                    if "=" in line and not line.lstrip().startswith("#")
                ]
                docs.append(
                    {
                        "kind": "Secret",
                        "metadata": {"name": generator["name"]},
                        "data": dict.fromkeys(keys, ""),
                        "__file": str(example.relative_to(ROOT)),
                    }
                )
    return docs


def pod_spec(doc: dict) -> dict:
    return doc["spec"]["template"]["spec"]


def pod_labels(doc: dict) -> dict:
    return doc["spec"]["template"]["metadata"].get("labels", {})


def django_paths() -> set[str]:
    paths = set()
    for urls in (ROOT / "apps" / "backend").glob("*/urls.py"):
        for match in re.finditer(r"""path\(\s*["']([^"']*)["']""", urls.read_text()):
            paths.add(match.group(1))
    return paths


def django_required_settings() -> set[str]:
    """Settings read with config("NAME") and no default: missing ones crash Django at start."""
    settings = (ROOT / "apps" / "backend" / "config" / "settings.py").read_text()
    return {m.group(1) for m in re.finditer(r"""config\(\s*["'](\w+)["']\s*\)""", settings)}


def check(overlay: str) -> None:
    docs = load_kustomization(K8S / "overlays" / overlay)
    by_kind: dict[str, dict[str, dict]] = {}
    for doc in docs:
        for field in ("apiVersion", "kind", "metadata") if doc["kind"] != "Secret" else ():
            if field not in doc:
                error(f"{doc['__file']}: a document has no {field}")
        by_kind.setdefault(doc["kind"], {})[doc["metadata"]["name"]] = doc

    configmaps = by_kind.get("ConfigMap", {})
    secrets = by_kind.get("Secret", {})
    pvcs = set(by_kind.get("PersistentVolumeClaim", {}))
    services = by_kind.get("Service", {})
    workloads = [d for kind in WORKLOADS for d in by_kind.get(kind, {}).values()]
    urls = django_paths()

    # Services select at least one pod template, and target a named port it declares.
    for name, svc in services.items():
        selector = svc["spec"].get("selector", {})
        matches = [w for w in workloads if selector.items() <= pod_labels(w).items()]
        if not matches:
            error(f"Service {name}: selector {selector} matches no pod template")
        for port in svc["spec"]["ports"]:
            target = port.get("targetPort")
            declared = {
                p.get("name")
                for w in matches
                for c in pod_spec(w)["containers"]
                for p in c.get("ports", [])
            }
            if isinstance(target, str) and matches and target not in declared:
                error(f"Service {name}: targetPort '{target}' is not a named container port")

    for workload in workloads:
        name = workload["metadata"]["name"]
        spec = pod_spec(workload)
        selector = workload["spec"].get("selector", {}).get("matchLabels")
        if selector and not selector.items() <= pod_labels(workload).items():
            error(f"{workload['kind']} {name}: selector does not match its pod labels")

        # Volumes refer to existing PVCs; mounts refer to declared volumes.
        volumes = {v["name"]: v for v in spec.get("volumes", [])}
        for template in workload["spec"].get("volumeClaimTemplates", []):  # StatefulSet
            volumes[template["metadata"]["name"]] = {"name": template["metadata"]["name"]}
        for volume in volumes.values():
            claim = volume.get("persistentVolumeClaim", {}).get("claimName")
            if claim and claim not in pvcs:
                error(f"{name}: volume {volume['name']} uses PVC {claim}, which is not defined")

        pod_security = spec.get("securityContext", {})
        all_containers = spec.get("initContainers", []) + spec["containers"]
        for container in all_containers:
            where = f"{name}/{container['name']}"
            image = container["image"]
            if image.endswith(":latest"):
                error(f"{where}: image {image} uses ':latest'")
            resources = container.get("resources", {})
            if not resources.get("requests"):
                error(f"{where}: no resource requests")
            if "memory" not in resources.get("limits", {}):
                error(f"{where}: no memory limit")
            for mount in container.get("volumeMounts", []):
                if mount["name"] not in volumes:
                    error(f"{where}: mounts {mount['name']}, which is not a volume of the pod")
            # ConfigMap / Secret references resolve.
            for source in container.get("envFrom", []):
                ref = source.get("configMapRef") or source.get("secretRef")
                pool = configmaps if "configMapRef" in source else secrets
                if ref["name"] not in pool:
                    error(f"{where}: envFrom {ref['name']} is not defined")
            for env in container.get("env", []):
                ref = env.get("valueFrom", {})
                for kind_key, pool in (("configMapKeyRef", configmaps), ("secretKeyRef", secrets)):
                    if kind_key in ref:
                        target, key = ref[kind_key]["name"], ref[kind_key]["key"]
                        if target not in pool or key not in pool[target].get("data", {}):
                            error(f"{where}: {kind_key} {target}.{key} is not defined")
            # Django gets every setting it cannot start without.
            if image.startswith("agrisense-backend") and container.get("envFrom"):
                provided = set()
                for source in container["envFrom"]:
                    ref = source.get("configMapRef") or source.get("secretRef")
                    pool = configmaps if "configMapRef" in source else secrets
                    provided |= set(pool.get(ref["name"], {}).get("data", {}))
                missing = django_required_settings() - provided
                if missing:
                    error(f"{where}: Django requires {sorted(missing)}, not provided")
            if not (
                container.get("securityContext", {}).get("runAsNonRoot")
                or pod_security.get("runAsNonRoot")
            ) and name not in ROOT_ALLOWED:
                error(f"{where}: may run as root (no runAsNonRoot)")

        for container in spec["containers"]:
            where = f"{name}/{container['name']}"
            probes = {p: container.get(p) for p in ("livenessProbe", "readinessProbe")}
            if workload["kind"] != "Job" and not all(probes.values()):
                if container["name"] in NO_PROBE:
                    notes.append(f"{where}: no HTTP probes ({NO_PROBE[container['name']]})")
                else:
                    error(f"{where}: needs both a liveness and a readiness probe")
            for probe in filter(None, [*probes.values(), container.get("startupProbe")]):
                path = probe.get("httpGet", {}).get("path")
                # Only Django containers must expose Django URL paths; nginx/static containers may use /healthz etc.
                if image.startswith("agrisense-backend") and path and path != "/" and path.lstrip("/") not in urls:
                    error(f"{where}: probe path {path} is not a Django URL")

    for name in ROOT_ALLOWED:
        notes.append(f"{name}: allowed to start as root ({ROOT_ALLOWED[name]})")

    # The dashboard's nginx proxies to Services that exist, on the right port.
    nginx = (ROOT / "apps" / "dashboard" / "docker" / "nginx.conf").read_text()
    for host, port in set(re.findall(r"proxy_pass http://([\w-]+):(\d+)", nginx)):
        ports = [p["port"] for p in services.get(host, {}).get("spec", {}).get("ports", [])]
        if int(port) not in ports:
            error(f"nginx.conf proxies to {host}:{port}, but no Service {host} has port {port}")

    # Ingress backends exist.
    for ingress in by_kind.get("Ingress", {}).values():
        for rule in ingress["spec"]["rules"]:
            for path in rule["http"]["paths"]:
                target = path["backend"]["service"]["name"]
                if target not in services:
                    error(f"Ingress {ingress['metadata']['name']}: Service {target} is not defined")

    print(
        f"overlay '{overlay}': {len(docs)} objects "
        f"({', '.join(f'{len(v)} {k}' for k, v in sorted(by_kind.items()))})"
    )


if __name__ == "__main__":
    for overlay_dir in sorted((K8S / "overlays").iterdir()):
        check(overlay_dir.name)
    for note in notes:
        print(f"  note: {note}")
    for message in errors:
        print(f"  ERROR: {message}")
    print(f"{len(errors)} error(s)")
    sys.exit(1 if errors else 0)
