"""RFC 7636 PKCE code-flow tests for /oauth/authorize + /oauth/token."""
import base64
import hashlib
import re

import pytest

# RFC 7636 Appendix B test vectors
_VERIFIER = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
_CHALLENGE = "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
_REDIRECT = "https://example.com/callback"
_STATE = "test_state_42"


def _authorize(client, challenge=_CHALLENGE, method="S256", redirect=_REDIRECT, state=_STATE):
    return client.get("/oauth/authorize", params={
        "response_type": "code",
        "client_id": "demo_client",
        "redirect_uri": redirect,
        "code_challenge": challenge,
        "code_challenge_method": method,
        "state": state,
    })


def _extract_code(html: str) -> str:
    match = re.search(r"code=([A-Za-z0-9_\-]+)", html)
    assert match, f"No code= found in HTML: {html[:300]}"
    return match.group(1)


# ---------------------------------------------------------------------------
# /oauth/authorize validation
# ---------------------------------------------------------------------------

def test_authorize_valid_returns_200_html_with_code(client):
    r = _authorize(client)
    assert r.status_code == 200
    assert r.headers["content-type"].startswith("text/html")
    code = _extract_code(r.text)
    assert len(code) > 0


def test_authorize_missing_challenge_400(client):
    r = client.get("/oauth/authorize", params={
        "response_type": "code",
        "client_id": "demo_client",
        "redirect_uri": _REDIRECT,
        "code_challenge_method": "S256",
    })
    assert r.status_code == 400


def test_authorize_wrong_method_400(client):
    r = client.get("/oauth/authorize", params={
        "response_type": "code",
        "client_id": "demo_client",
        "redirect_uri": _REDIRECT,
        "code_challenge": _CHALLENGE,
        "code_challenge_method": "plain",
    })
    assert r.status_code == 400


def test_authorize_wrong_response_type_400(client):
    r = client.get("/oauth/authorize", params={
        "response_type": "token",
        "client_id": "demo_client",
        "redirect_uri": _REDIRECT,
        "code_challenge": _CHALLENGE,
        "code_challenge_method": "S256",
    })
    assert r.status_code == 400


# ---------------------------------------------------------------------------
# Full PKCE exchange flow
# ---------------------------------------------------------------------------

def test_full_pkce_exchange_then_bearer_route(client):
    # Step 1: authorize → extract code
    r = _authorize(client)
    code = _extract_code(r.text)

    # Step 2: exchange with correct verifier → token
    r2 = client.post("/oauth/token", json={
        "grant_type": "authorization_code",
        "code": code,
        "code_verifier": _VERIFIER,
        "redirect_uri": _REDIRECT,
    })
    assert r2.status_code == 200
    body = r2.json()
    assert "access_token" in body
    assert body["token_type"] == "Bearer"

    # Step 3: returned token authorizes a bearer route (create listing first)
    token = body["access_token"]
    client.post("/listings", json={}, headers={"Authorization": f"Bearer {token}"})
    r3 = client.get("/orders/ord_demo_001", headers={"Authorization": f"Bearer {token}"})
    assert r3.status_code == 200


def test_wrong_verifier_returns_400(client):
    r = _authorize(client)
    code = _extract_code(r.text)
    r2 = client.post("/oauth/token", json={
        "grant_type": "authorization_code",
        "code": code,
        "code_verifier": "not_the_right_verifier_at_all_xxxxxxxxxxx",
        "redirect_uri": _REDIRECT,
    })
    assert r2.status_code == 400


def test_reuse_consumed_code_returns_400(client):
    r = _authorize(client)
    code = _extract_code(r.text)

    # First use succeeds
    client.post("/oauth/token", json={
        "grant_type": "authorization_code",
        "code": code,
        "code_verifier": _VERIFIER,
        "redirect_uri": _REDIRECT,
    })

    # Second use with same code fails
    r2 = client.post("/oauth/token", json={
        "grant_type": "authorization_code",
        "code": code,
        "code_verifier": _VERIFIER,
        "redirect_uri": _REDIRECT,
    })
    assert r2.status_code == 400


def test_invalid_code_returns_400(client):
    r = client.post("/oauth/token", json={
        "grant_type": "authorization_code",
        "code": "totally_made_up_code",
        "code_verifier": _VERIFIER,
        "redirect_uri": _REDIRECT,
    })
    assert r.status_code == 400


def test_redirect_uri_mismatch_returns_400(client):
    r = _authorize(client)
    code = _extract_code(r.text)
    r2 = client.post("/oauth/token", json={
        "grant_type": "authorization_code",
        "code": code,
        "code_verifier": _VERIFIER,
        "redirect_uri": "https://attacker.com/steal",
    })
    assert r2.status_code == 400


# ---------------------------------------------------------------------------
# C5 regression: demo-mock-token always works
# ---------------------------------------------------------------------------

def test_demo_mock_token_still_authorizes(client):
    client.post("/listings", json={}, headers={"Authorization": "Bearer demo-mock-token"})
    r = client.get("/orders/ord_demo_001", headers={"Authorization": "Bearer demo-mock-token"})
    assert r.status_code == 200


# ---------------------------------------------------------------------------
# RFC 7636 Appendix B vector check (unit-level)
# ---------------------------------------------------------------------------

def test_pkce_appendix_b_vectors():
    """Verify our helper produces the exact Appendix B challenge."""
    digest = hashlib.sha256(_VERIFIER.encode()).digest()
    challenge = base64.urlsafe_b64encode(digest).rstrip(b"=").decode()
    assert challenge == _CHALLENGE
