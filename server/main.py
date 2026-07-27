import json
import secrets
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from fastapi import Depends, FastAPI, Header, HTTPException
from fastapi.responses import HTMLResponse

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


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def reset_state() -> None:
    """(Re)seed in-memory state from fixtures. Called at boot and by tests."""
    orders.clear()
    issued_tokens.clear()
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
async def oauth_authorize():
    return HTMLResponse("""<!doctype html>
<html><head><title>UCP Demo — Authorize</title></head>
<body style="font-family:sans-serif;max-width:400px;margin:80px auto;text-align:center">
  <h2>UCP Resale Demo</h2>
  <p>Authorize this app to manage your resale account?</p>
  <script>
    // ponytail: auto-approve for demo consent stub
    const params = new URLSearchParams(location.search);
    const redirect = params.get('redirect_uri');
    const state = params.get('state');
    const code = 'demo_auth_code';
    if (redirect) {
      const url = new URL(redirect);
      url.searchParams.set('code', code);
      if (state) url.searchParams.set('state', state);
      window.location.href = url.toString();
    } else {
      document.write('<p><b>Approved.</b> code=' + code + '</p>');
    }
  </script>
</body></html>""")


@app.post("/oauth/token")
async def oauth_token():
    token = secrets.token_hex(16)
    issued_tokens.add(token)
    return {"access_token": token, "token_type": "Bearer", "expires_in": 3600}


# ---------------------------------------------------------------------------
# Protected routes
# ---------------------------------------------------------------------------
@app.post("/link")
async def link(_token: str = Depends(require_bearer)):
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
    return order


@app.post("/admin/simulate-settlement")
async def simulate_settlement():
    order = orders.get("ord_demo_001")
    if order is None or order["state"] != "transferred":
        raise HTTPException(status_code=409, detail=f"Cannot simulate-settlement from state '{order['state'] if order else 'none'}'")
    order["state"] = "settled"
    order["updatedAt"] = _now()
    return order
