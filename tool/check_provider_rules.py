"""Provider lifecycle regression checks against a LOCAL Firestore emulator only.

Start the emulator with the accompanying firestore.rules, then run:
FIRESTORE_EMULATOR_HOST=127.0.0.1:8187 python3 tool/check_provider_rules.py
All fixtures live in demo-griyo-provider-v4. No production credentials are used.
"""
import base64
import json
import os
import time
import urllib.error
import urllib.request

HOST = os.environ.get("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8187")
if HOST.split(":")[0] not in ("127.0.0.1", "localhost"):
    raise SystemExit("This check only supports a local emulator.")
PROJECT = "demo-griyo-provider-v4"
DB = f"projects/{PROJECT}/databases/(default)"
BASE = f"http://{HOST}/v1/{DB}/documents"


def token(uid):
    def encode(value):
        return base64.urlsafe_b64encode(json.dumps(value).encode()).decode().rstrip("=")
    now = int(time.time())
    return encode({"alg": "none", "typ": "JWT"}) + "." + encode({
        "sub": uid, "user_id": uid, "aud": PROJECT,
        "iss": f"https://securetoken.google.com/{PROJECT}",
        "iat": now, "exp": now + 3600,
        "firebase": {"sign_in_provider": "custom", "identities": {}},
    }) + "."


def api(method, suffix, body=None, uid="owner", expected=200):
    auth = "owner" if uid == "__admin__" else token(uid)
    req = urllib.request.Request(
        BASE + suffix,
        data=None if body is None else json.dumps(body).encode(),
        method=method,
        headers={"Content-Type": "application/json", "Authorization": "Bearer " + auth},
    )
    try:
        with urllib.request.urlopen(req, timeout=20) as response:
            status, result = response.status, response.read()
    except urllib.error.HTTPError as error:
        status, result = error.code, error.read()
    if status != expected:
        raise AssertionError(f"{method} {suffix}: expected {expected}, got {status}: {result.decode()}")
    return json.loads(result) if result else {}


def value(item):
    if isinstance(item, bool):
        return {"booleanValue": item}
    if isinstance(item, dict):
        return {"mapValue": {"fields": fields(item)}}
    if isinstance(item, list):
        return {"arrayValue": {"values": [value(x) for x in item]}}
    if isinstance(item, int):
        return {"integerValue": str(item)}
    return {"stringValue": item}


def fields(data):
    return {k: value(v) for k, v in data.items()}


def write(path, data, timestamps=("updatedAt",)):
    return {
        "update": {"name": f"{DB}/documents/{path}", "fields": fields(data)},
        "updateMask": {"fieldPaths": list(data)},
        "updateTransforms": [{"fieldPath": key, "setToServerValue": "REQUEST_TIME"} for key in timestamps],
    }


def commit(writes, uid="owner", expected=200):
    return api("POST", ":commit", {"writes": writes}, uid, expected)


def seed(path, data):
    # Fixture-only admin writes; rules are enforced in every assertion below.
    return api("PATCH", "/" + path, {"fields": fields(data)}, uid="__admin__")


def account_write(enabled):
    return write("users/owner", {
        "roles": ["customer", "service_provider"],
        "providerModeEnabled": enabled,
        "activeMode": "service_provider" if enabled else "customer",
        "serviceProvider": {"enabled": enabled},
    }, timestamps=("updatedAt", "serviceProvider.updatedAt"))


def flag(path, key):
    return api("GET", "/" + path)["fields"][key]["booleanValue"]


def main():
    seed("users/owner", {
        "uid": "owner", "roles": ["customer", "service_provider"],
        "providerModeEnabled": True, "serviceProvider": {"enabled": True},
    })
    # An old profile intentionally lacks today's required editor fields.
    seed("provider_profiles/owner", {
        "providerId": "owner", "enabled": True,
        "providerName": "Saved provider", "identityVerified": False,
        "portfolio": ["kept-photo"],
    })
    seed("service_posts/service", {
        "providerId": "owner", "postId": "service", "status": "active",
    })

    commit([account_write(False), write("provider_profiles/owner", {"enabled": False}),
            write("service_posts/service", {"status": "paused"})])
    assert flag("users/owner", "providerModeEnabled") is False
    assert flag("provider_profiles/owner", "enabled") is False
    api("GET", "/provider_profiles/owner", uid="customer", expected=403)
    commit([write("service_posts/service", {"status": "active"})], expected=403)
    commit([write("provider_profiles/owner", {"enabled": True})], expected=403)
    print("PASS: atomic pause; public profile denied; paused role cannot publish or resume profile alone")

    commit([account_write(True), write("provider_profiles/owner", {"enabled": True})])
    restored = api("GET", "/provider_profiles/owner", uid="customer")["fields"]
    assert restored["providerName"] == value("Saved provider")
    assert restored["portfolio"] == value(["kept-photo"])
    assert api("GET", "/service_posts/service")["fields"]["status"] == value("paused")
    print("PASS: atomic resume supports old profiles and preserves portfolio; listings remain paused")

    commit([write("users/owner", {"activeMode": "customer"})])
    assert flag("users/owner", "providerModeEnabled") is True
    api("GET", "/provider_profiles/owner", uid="customer")
    print("PASS: customer workspace does not disable provider availability")

    commit([account_write(False), write("provider_profiles/owner", {
        "enabled": False, "identityVerified": True,
    })], expected=403)
    assert flag("users/owner", "providerModeEnabled") is True
    assert flag("provider_profiles/owner", "identityVerified") is False
    commit([write("provider_profiles/owner", {"enabled": False})], uid="stranger", expected=403)
    print("PASS: verification tampering rejected with whole batch rollback; cross-account update denied")

    seed("users/owner", {
        "uid": "owner", "roles": ["service_provider"],
        "serviceProvider": {"enabled": False},
    })
    commit([write("service_posts/service", {"status": "active"})], expected=403)
    print("PASS: legacy nested off overrides old provider role")

    def request_write(request_id):
        return write("service_requests/" + request_id, {
            "requestId": request_id, "requesterId": "customer", "providerId": "owner",
            "status": "pending", "quotation": {"status": "not_sent"},
            "financial": {"commissionStatus": "none"}, "payment": {"status": "unpaid"},
            "review": {"submitted": False},
        }, timestamps=("createdAt", "updatedAt", "statusUpdatedAt"))

    commit([request_write("paused-request")], uid="customer", expected=403)
    commit([account_write(True), write("provider_profiles/owner", {"enabled": True})])
    commit([request_write("active-request")], uid="customer")
    print("PASS: new requests denied while paused and accepted after resume")
    print("All provider lifecycle Firestore regression checks passed.")


if __name__ == "__main__":
    main()
