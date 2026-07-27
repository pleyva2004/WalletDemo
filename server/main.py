import base64
import hashlib
import json
import secrets
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Optional

from fastapi import Depends, FastAPI, Header, HTTPException, Request
from fastapi.responses import HTMLResponse

from server.apns import send_or_log as _apns_send_or_log

# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------
_FIXTURES_PATH = Path(__file__).parent.parent / "demo-fixtures.json"
fixtures: dict[str, Any] = json.loads(_FIXTURES_PATH.read_text())

# ---------------------------------------------------------------------------
# In-memory state — seeded / reset by reset_state()
# ---------------------------------------------------------------------------
orders: dict[str, dict] = {}
issued_tokens: set[str] = set()
# PKCE: code → {challenge, redirect_uri, expiry}
_auth_codes: dict[str, dict] = {}
# identity: token → account_id
linked_tokens: dict[str, str] = {}


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def reset_state() -> None:
    """(Re)seed in-memory state from fixtures. Called at boot and by tests."""
    orders.clear()
    issued_tokens.clear()
    _auth_codes.clear()
    linked_tokens.clear()
    orders["ord_demo_001"] = {
        "orderId": "ord_demo_001",
        "listingId": "lst_demo_001",
        "ticketId": fixtures["ticket"]["ticketId"],
        "state": "listed",
        "platform": "stubhub",
        "price": 145.00,
        "updatedAt": _now(),
    }


reset_state()

# ---------------------------------------------------------------------------
# PKCE helper (RFC 7636 S256)
# ---------------------------------------------------------------------------

def _pkce_challenge(verifier: str) -> str:
    digest = hashlib.sha256(verifier.encode()).digest()
    return base64.urlsafe_b64encode(digest).rstrip(b"=").decode()


# ---------------------------------------------------------------------------
# C1 — server-owned legal transitions (data, not code)
# ---------------------------------------------------------------------------
# transferPending is app-local and never reaches the server;
# the server goes directly buyerCommitted → transferred.
_LEGAL: dict[str, str] = {
    "listed": "buyerCommitted",      # simulate-buyer
    "buyerCommitted": "transferred", # transfer
    "transferred": "settled",        # simulate-settlement
}

# ---------------------------------------------------------------------------
# App
# ---------------------------------------------------------------------------
app = FastAPI()


# ---------------------------------------------------------------------------
# Auth dependency (C5)
# ---------------------------------------------------------------------------
async def require_bearer(authorization: str | None = Header(default=None)) -> str:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing or invalid Authorization header")
    token = authorization.removeprefix("Bearer ")
    if token != "demo-mock-token" and token not in issued_tokens:
        raise HTTPException(status_code=401, detail="Unknown token")
    return token


# ---------------------------------------------------------------------------
# OAuth endpoints — Bearer-EXEMPT (they establish the token)
# ---------------------------------------------------------------------------
@app.get("/oauth/authorize", response_class=HTMLResponse)
async def oauth_authorize(
    response_type: Optional[str] = None,
    client_id: Optional[str] = None,
    redirect_uri: Optional[str] = None,
    code_challenge: Optional[str] = None,
    code_challenge_method: Optional[str] = None,
    state: Optional[str] = None,
):
    if response_type != "code":
        raise HTTPException(status_code=400, detail="response_type must be 'code'")
    if code_challenge_method != "S256":
        raise HTTPException(status_code=400, detail="code_challenge_method must be 'S256'")
    if not code_challenge:
        raise HTTPException(status_code=400, detail="code_challenge required")

    code = secrets.token_urlsafe(32)
    _auth_codes[code] = {
        "challenge": code_challenge,
        "redirect_uri": redirect_uri,
        "expiry": datetime.now(timezone.utc) + timedelta(minutes=5),
    }

    state_param = f"&state={state}" if state else ""
    redirect_url = f"{redirect_uri}?code={code}{state_param}" if redirect_uri else ""

    # ponytail: embed redirect URL literally so tests can regex-extract the code
    return HTMLResponse(f"""<!doctype html>
<html><head><title>UCP Marketplace — Authorize</title></head>
<body style="font-family:sans-serif;max-width:400px;margin:80px auto;text-align:center">
  <h2>UCP Resale Marketplace</h2>
  <p>Authorizing access to your resale account&hellip;</p>
  <p style="font-size:.85em;color:#666">Redirecting automatically</p>
  <a id="redirect_url" href="{redirect_url}">{redirect_url}</a>
  <script>
    setTimeout(function() {{
      var url = document.getElementById('redirect_url').href;
      if (url) window.location.href = url;
    }}, 1000);
  </script>
</body></html>""")


@app.post("/oauth/token")
async def oauth_token(request: Request):
    # Accept JSON or form; fall back to legacy stub when no code presented (C5 / P1 compat).
    content_type = request.headers.get("content-type", "")
    if "application/json" in content_type:
        body = await request.json()
    elif content_type and "form" in content_type:
        form = await request.form()
        body = dict(form)
    else:
        # ponytail: no body / unknown type → empty dict triggers legacy stub path
        body = {}

    code = body.get("code")

    # ponytail: legacy stub path — P1 contract tests call /oauth/token with no body
    if not code:
        token = secrets.token_hex(16)
        issued_tokens.add(token)
        return {"access_token": token, "token_type": "Bearer", "expires_in": 3600}

    # PKCE exchange
    grant_type = body.get("grant_type")
    if grant_type != "authorization_code":
        raise HTTPException(status_code=400, detail="grant_type must be 'authorization_code'")

    code_verifier = body.get("code_verifier")
    redirect_uri = body.get("redirect_uri")

    entry = _auth_codes.get(code)
    if entry is None:
        raise HTTPException(status_code=400, detail="Invalid or already-used code")
    if datetime.now(timezone.utc) > entry["expiry"]:
        _auth_codes.pop(code, None)
        raise HTTPException(status_code=400, detail="Code expired")
    if entry["redirect_uri"] != redirect_uri:
        raise HTTPException(status_code=400, detail="redirect_uri mismatch")
    if not code_verifier or _pkce_challenge(code_verifier) != entry["challenge"]:
        raise HTTPException(status_code=400, detail="PKCE verification failed")

    # Consume code (one-time use)
    _auth_codes.pop(code)
    token = secrets.token_hex(16)
    issued_tokens.add(token)
    return {"access_token": token, "token_type": "Bearer", "expires_in": 3600}


# ---------------------------------------------------------------------------
# Protected routes
# ---------------------------------------------------------------------------
@app.post("/link")
async def link(_token: str = Depends(require_bearer)):
    linked_tokens[_token] = "acct_demo_001"
    return {"linked": True, "account": "acct_demo_001"}


@app.get("/comps")
async def comps(event: str = "", _token: str = Depends(require_bearer)):
    return {"event": event, "comps": fixtures["comps"]}


@app.post("/listings", status_code=201)
async def create_listing(body: dict, _token: str = Depends(require_bearer)):
    # (Re)create canonical order with posted platform/price for demo idempotency.
    orders["ord_demo_001"] = {
        "orderId": "ord_demo_001",
        "listingId": "lst_demo_001",
        "ticketId": fixtures["ticket"]["ticketId"],
        "state": "listed",
        "platform": body.get("platform", "stubhub"),
        "price": body.get("price", 145.00),
        "updatedAt": _now(),
    }
    return {"listingId": "lst_demo_001", "orderId": "ord_demo_001", "state": "listed"}


@app.get("/orders/{order_id}")
async def get_order(order_id: str, _token: str = Depends(require_bearer)):
    order = orders.get(order_id)
    if order is None:
        raise HTTPException(status_code=404, detail="Order not found")
    return order


@app.post("/orders/{order_id}/transfer")
async def transfer_order(order_id: str, _token: str = Depends(require_bearer)):
    order = orders.get(order_id)
    if order is None:
        raise HTTPException(status_code=404, detail="Order not found")
    # Server guard: buyerCommitted → transferred only.
    # transferPending is app-local and never reaches the server (C1).
    if order["state"] != "buyerCommitted":
        raise HTTPException(status_code=409, detail=f"Cannot transfer from state '{order['state']}'")
    order["state"] = "transferred"
    order["updatedAt"] = _now()
    return order


# ---------------------------------------------------------------------------
# Admin routes — open (no auth)
# ---------------------------------------------------------------------------
@app.post("/admin/simulate-buyer")
async def simulate_buyer():
    order = orders.get("ord_demo_001")
    if order is None or order["state"] != "listed":
        raise HTTPException(status_code=409, detail=f"Cannot simulate-buyer from state '{order['state'] if order else 'none'}'")
    order["state"] = "buyerCommitted"
    order["updatedAt"] = _now()
    _apns_send_or_log(order["orderId"])
    return order


@app.post("/admin/simulate-settlement")
async def simulate_settlement():
    order = orders.get("ord_demo_001")
    if order is None or order["state"] != "transferred":
        raise HTTPException(status_code=409, detail=f"Cannot simulate-settlement from state '{order['state'] if order else 'none'}'")
    order["state"] = "settled"
    order["updatedAt"] = _now()
    return order
