"""Tests for server/apns.py — C6 push payload, JWT, log-only mode, simulate-buyer regression."""

import json
import time

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives import serialization
from starlette.testclient import TestClient

from server.apns import apns_payload, sign_apns_jwt, build_apns_request, send_or_log
from server.main import app, reset_state

# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------

@pytest.fixture(autouse=True)
def fresh_state():
    reset_state()
    yield


@pytest.fixture
def client():
    return TestClient(app)


@pytest.fixture
def ec_keypair():
    """Generate a throwaway P-256 key pair for JWT tests."""
    private_key = ec.generate_private_key(ec.SECP256R1())
    private_pem = private_key.private_bytes(
        encoding=serialization.Encoding.PEM,
        format=serialization.PrivateFormat.PKCS8,
        encryption_algorithm=serialization.NoEncryption(),
    ).decode()
    public_pem = private_key.public_key().public_bytes(
        encoding=serialization.Encoding.PEM,
        format=serialization.PublicFormat.SubjectPublicKeyInfo,
    ).decode()
    return private_pem, public_pem


# ---------------------------------------------------------------------------
# C6 payload — field-for-field
# ---------------------------------------------------------------------------

def test_apns_payload_matches_c6_verbatim():
    assert apns_payload("ord_demo_001") == {
        "aps": {
            "alert": {
                "title": "Buyer ready",
                "body": "Your ticket has a committed buyer — authorize the transfer.",
            },
            "sound": "default",
        },
        "type": "buyer_committed",
        "orderId": "ord_demo_001",
        "deepLink": "resaledemo://order/ord_demo_001/transfer",
    }


def test_apns_payload_uses_given_order_id():
    p = apns_payload("ord_custom_999")
    assert p["orderId"] == "ord_custom_999"
    assert p["deepLink"] == "resaledemo://order/ord_custom_999/transfer"


# ---------------------------------------------------------------------------
# JWT — real ES256 sign + verify
# ---------------------------------------------------------------------------

def test_sign_apns_jwt_is_real_es256(ec_keypair):
    private_pem, public_pem = ec_keypair
    iat = int(time.time())
    token = sign_apns_jwt(private_pem, "KEY123", "TEAM456", iat=iat)

    # Decode + verify with the matching public key
    decoded = jwt.decode(
        token,
        public_pem,
        algorithms=["ES256"],
        options={"verify_aud": False},
    )
    header = jwt.get_unverified_header(token)

    assert header["alg"] == "ES256"
    assert header["kid"] == "KEY123"
    assert decoded["iss"] == "TEAM456"
    assert decoded["iat"] == iat


# ---------------------------------------------------------------------------
# Log-only mode — no real JWT fabricated, body == C6, URL targets /3/device/
# ---------------------------------------------------------------------------

def test_send_or_log_log_only_no_fabricated_jwt(monkeypatch, tmp_path):
    # Ensure no env vars and no key file — guaranteed log-only
    for var in ("APNS_KEY_ID", "APNS_TEAM_ID", "APNS_DEVICE_TOKEN", "APNS_TOPIC"):
        monkeypatch.delenv(var, raising=False)

    # Point _KEY_PATH at a path that doesn't exist
    import server.apns as apns_mod
    from pathlib import Path
    monkeypatch.setattr(apns_mod, "_KEY_PATH", tmp_path / "no_such.p8")

    result = send_or_log("ord_demo_001")

    assert result["mode"] == "log"
    assert "/3/device/" in result["url"]
    # Body must equal the C6 payload
    assert result["body"] == apns_payload("ord_demo_001")
    # Authorization must NOT be a real JWT — it's either absent or a clearly-marked placeholder
    auth = result.get("headers", {}).get("authorization", "")
    assert "Bearer <" in auth or auth == ""


# ---------------------------------------------------------------------------
# simulate-buyer regression — 200 + state transition
# ---------------------------------------------------------------------------

def test_simulate_buyer_returns_200_and_buyer_committed(client):
    client.post("/listings", json={}, headers={"Authorization": "Bearer demo-mock-token"})
    r = client.post("/admin/simulate-buyer")
    assert r.status_code == 200
    assert r.json()["state"] == "buyerCommitted"


def test_simulate_buyer_idempotency_409_on_second_call(client):
    client.post("/listings", json={}, headers={"Authorization": "Bearer demo-mock-token"})
    client.post("/admin/simulate-buyer")
    assert client.post("/admin/simulate-buyer").status_code == 409
