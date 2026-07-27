"""C2 contract tests — one test per API row."""
import base64
import hashlib
import re

AUTH = {"Authorization": "Bearer demo-mock-token"}
_RESALE_STATES = {"owned", "planning", "listed", "buyerCommitted", "transferPending", "transferred", "settled"}

# RFC 7636 Appendix B test vectors
_VERIFIER = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
_CHALLENGE = "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"


def _authorize_params(redirect_uri="https://example.com/cb", state="xyz"):
    return {
        "response_type": "code",
        "client_id": "demo_client",
        "redirect_uri": redirect_uri,
        "code_challenge": _CHALLENGE,
        "code_challenge_method": "S256",
        "state": state,
    }


def test_oauth_authorize_no_auth(client):
    # Bearer-exempt: valid PKCE params → 200 HTML (no Authorization header needed)
    r = client.get("/oauth/authorize", params=_authorize_params())
    assert r.status_code == 200
    assert r.headers["content-type"].startswith("text/html")


def test_oauth_token_no_auth(client):
    # Legacy stub path: no body → mints a token (P1 compat)
    r = client.post("/oauth/token")
    assert r.status_code == 200
    body = r.json()
    assert "access_token" in body
    assert body["token_type"] == "Bearer"


def test_link_with_token(client):
    r = client.post("/link", headers=AUTH)
    assert r.status_code == 200
    assert r.json()["linked"] is True


def test_link_no_auth_401(client):
    assert client.post("/link").status_code == 401


def test_comps_with_token(client):
    r = client.get("/comps?event=Coldplay", headers=AUTH)
    assert r.status_code == 200
    body = r.json()
    assert 5 <= len(body["comps"]) <= 8
    for comp in body["comps"]:
        assert "price" in comp
        assert "soldAt" in comp


def test_comps_no_auth_401(client):
    assert client.get("/comps?event=Coldplay").status_code == 401


def test_listings_with_token(client):
    payload = {"ticketId": "tkt_demo_001", "platform": "stubhub", "price": 145.0, "listingCopy": "Great seats"}
    r = client.post("/listings", json=payload, headers=AUTH)
    assert r.status_code == 201
    body = r.json()
    assert "listingId" in body
    assert "orderId" in body
    assert body["state"] == "listed"


def test_listings_no_auth_401(client):
    assert client.post("/listings", json={}).status_code == 401


def test_get_order_with_token(client):
    # Fresh state: 404 until listing created; then full order shape.
    assert client.get("/orders/ord_demo_001", headers=AUTH).status_code == 404
    client.post("/listings", json={"ticketId": "tkt_demo_001", "platform": "stubhub", "price": 145.0}, headers=AUTH)
    r = client.get("/orders/ord_demo_001", headers=AUTH)
    assert r.status_code == 200
    body = r.json()
    for field in ("orderId", "listingId", "ticketId", "state", "platform", "price", "updatedAt"):
        assert field in body
    assert body["state"] in _RESALE_STATES


def test_get_order_unknown_404(client):
    assert client.get("/orders/ord_nope", headers=AUTH).status_code == 404


def test_fresh_state_order_is_404(client):
    # Fresh state = no order until POST /listings creates it.
    assert client.get("/orders/ord_demo_001", headers=AUTH).status_code == 404


def test_get_order_no_auth_401(client):
    assert client.get("/orders/ord_demo_001").status_code == 401


def test_transfer_with_token(client):
    # Arrange: create listing, then simulate-buyer to reach buyerCommitted
    client.post("/listings", json={}, headers=AUTH)
    client.post("/admin/simulate-buyer")
    r = client.post("/orders/ord_demo_001/transfer", headers=AUTH)
    assert r.status_code == 200
    assert r.json()["state"] == "transferred"


def test_transfer_no_auth_401(client):
    assert client.post("/orders/ord_demo_001/transfer").status_code == 401


def test_simulate_buyer_open(client):
    client.post("/listings", json={}, headers=AUTH)
    r = client.post("/admin/simulate-buyer")
    assert r.status_code == 200
    assert r.json()["state"] == "buyerCommitted"


def test_simulate_settlement_open(client):
    # Arrange: listed → buyerCommitted → transferred
    client.post("/listings", json={}, headers=AUTH)
    client.post("/admin/simulate-buyer")
    client.post("/orders/ord_demo_001/transfer", headers=AUTH)
    r = client.post("/admin/simulate-settlement")
    assert r.status_code == 200
    assert r.json()["state"] == "settled"


def test_bogus_bearer_401(client):
    r = client.post("/link", headers={"Authorization": "Bearer nope"})
    assert r.status_code == 401


def test_demo_mock_token_accepted(client):
    r = client.post("/link", headers={"Authorization": "Bearer demo-mock-token"})
    assert r.status_code == 200


def test_issued_token_accepted(client):
    token = client.post("/oauth/token").json()["access_token"]
    r = client.post("/link", headers={"Authorization": f"Bearer {token}"})
    assert r.status_code == 200
