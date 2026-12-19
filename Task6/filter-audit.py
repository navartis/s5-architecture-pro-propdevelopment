#!/usr/bin/env python3
import json
import sys
from pathlib import Path

STAGE_PRIORITY = {
    "RequestReceived": 1,
    "ResponseStarted": 2,
    "ResponseComplete": 3,
}


def parse_event(line):
    text = line.strip()
    if not text:
        return None
    candidates = [text]
    if not text.startswith("{"):
        pos = text.find("{")
        if pos != -1:
            candidates.append(text[pos:])
    for candidate in candidates:
        try:
            event = json.loads(candidate)
        except json.JSONDecodeError:
            continue
        if (
            isinstance(event, dict)
            and event.get("apiVersion") == "audit.k8s.io/v1"
            and event.get("kind") == "Event"
        ):
            return event
    return None


def user_name(event, field):
    value = event.get(field) or {}
    return value.get("username")


def classify(event):
    ref = event.get("objectRef") or {}
    verb = event.get("verb")
    resource = ref.get("resource")
    subresource = ref.get("subresource") or ""
    request = event.get("requestObject") or {}
    user = user_name(event, "user")
    impersonated = user_name(event, "impersonatedUser")

    if resource == "secrets" and verb in ("get", "list", "watch"):
        if (
            user == "system:serviceaccount:secure-ops:monitoring"
            or impersonated == "system:serviceaccount:secure-ops:monitoring"
        ):
            return "secrets-access"

    if resource == "pods" and verb == "create":
        spec = request.get("spec") or {}
        containers = (spec.get("containers") or []) + (spec.get("initContainers") or [])
        for container in containers:
            security = container.get("securityContext") or {}
            if security.get("privileged") is True:
                return "privileged-pod"

    if subresource == "exec" and verb in ("get", "create"):
        return "exec"

    if verb == "create" and resource == "rolebindings":
        role_ref = request.get("roleRef") or {}
        if role_ref.get("name") == "cluster-admin":
            return "cluster-admin-binding"
        if ref.get("namespace") == "secure-ops":
            return "rolebinding-create"

    request_uri = event.get("requestURI") or ""
    ref_text = json.dumps(ref, ensure_ascii=False)
    request_text = json.dumps(request, ensure_ascii=False)
    if (
        "audit-policy" in request_uri
        or "audit-policy" in ref_text
        or "audit-policy" in request_text
    ):
        return "audit-policy"

    return None


def main():
    log_path = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("Task6/audit.log")
    events = {}
    for line in log_path.read_text(encoding="utf-8", errors="replace").splitlines():
        event = parse_event(line)
        if not event:
            continue
        audit_id = event.get("auditID")
        if not audit_id:
            continue
        priority = STAGE_PRIORITY.get(event.get("stage"), 0)
        if audit_id not in events or priority > events[audit_id][0]:
            events[audit_id] = (priority, event)

    found = []
    for _, event in events.values():
        category = classify(event)
        if not category:
            continue
        ref = event.get("objectRef") or {}
        status = event.get("responseStatus") or {}
        found.append(
            {
                "auditID": event.get("auditID"),
                "stageTimestamp": event.get("stageTimestamp"),
                "user": user_name(event, "user"),
                "impersonatedUser": user_name(event, "impersonatedUser"),
                "verb": event.get("verb"),
                "resource": ref.get("resource"),
                "subresource": ref.get("subresource"),
                "namespace": ref.get("namespace"),
                "name": ref.get("name"),
                "responseCode": status.get("code"),
                "category": category,
            }
        )
    json.dump(found, sys.stdout, ensure_ascii=False, indent=2)
    sys.stdout.write("\n")


if __name__ == "__main__":
    main()
