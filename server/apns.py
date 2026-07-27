"""APNs sender for the UCP resale demo (C6).

Two modes:
  REAL  — certs/apns.p8 exists + APNS_KEY_ID / APNS_TEAM_ID /
          APNS_DEVICE_TOKEN / APNS_TOPIC all set → sign ES256 JWT, HTTP/2 push.
  LOG   — anything missing → print the exact request that WOULD be sent,
          with no fabricated JWT (Authorization line omitted or marked).
"""

import json
import logging
import os
import time
from pathlib import Path
from typing import Optional

logger = logging.getLogger(__name__)

_KEY_PATH = Path(__file__).parent / "certs" / "apns.p8"
_APNS_SANDBOX_HOST = "https://api.sandbox.push.apple.com"


# ---------------------------------------------------------------------------
# Pure helpers
# ---------------------------------------------------------------------------

def apns_payload(order_id: str) -> dict:
    """Return the C6 push payload verbatim for the given order id."""
    return {
        "aps": {
            "alert": {
                "title": "Buyer ready",
                "body": "Your ticket has a committed buyer — authorize the transfer.",
            },
            "sound": "default",
        },
        "type": "buyer_committed",
        "orderId": order_id,
        "deepLink": f"resaledemo://order/{order_id}/transfer",
    }


def sign_apns_jwt(key_pem: str, key_id: str, team_id: str, *, iat: int) -> str:
    """Sign a real ES256 JWT for APNs.

    Uses PyJWT + cryptography backend.  Header: {alg: ES256, kid: key_id}.
    Claims: {iss: team_id, iat: iat}.
    """
    import jwt  # pyjwt[crypto]

    token: str = jwt.encode(
        {"iss": team_id, "iat": iat},
        key_pem,
        algorithm="ES256",
        headers={"kid": key_id},
    )
    return token


def build_apns_request(
    device_token: str,
    topic: str,
    payload: dict,
    jwt_token: Optional[str] = None,
) -> tuple[str, dict, bytes]:
    """Return (url, headers, body) for an APNs HTTP/2 request.

    jwt_token: include as Authorization: Bearer only when provided (real mode).
    """
    url = f"{_APNS_SANDBOX_HOST}/3/device/{device_token}"
    headers: dict = {
        "apns-topic": topic,
        "apns-push-type": "alert",
        "apns-priority": "10",
        "content-type": "application/json",
    }
    if jwt_token is not None:
        headers["authorization"] = f"Bearer {jwt_token}"
    body = json.dumps(payload).encode()
    return url, headers, body


# ---------------------------------------------------------------------------
# Two-mode sender
# ---------------------------------------------------------------------------

def _env(*names: str) -> Optional[tuple]:
    """Return tuple of env values if ALL names are set, else None."""
    vals = [os.environ.get(n) for n in names]
    if all(vals):
        return tuple(vals)  # type: ignore[return-value]
    return None


def send_or_log(order_id: str) -> dict:
    """Fire APNs push (real) or log the request (log-only).

    Returns a dict describing what happened:
      {"mode": "real"|"log", "url": ..., "headers": ..., "body": ...}
    Exceptions from real send are caught — simulate-buyer never fails due to push.
    """
    payload = apns_payload(order_id)
    env_vals = _env("APNS_KEY_ID", "APNS_TEAM_ID", "APNS_DEVICE_TOKEN", "APNS_TOPIC")
    key_exists = _KEY_PATH.exists()

    if key_exists and env_vals is not None:
        key_id, team_id, device_token, topic = env_vals
        try:
            return _send_real(key_id, team_id, device_token, topic, payload)
        except Exception as exc:  # noqa: BLE001
            logger.warning("APNs real send failed, falling back to log: %s", exc)

    # ponytail: log-only — print exact request, no fake JWT
    device_token = (
        os.environ.get("APNS_DEVICE_TOKEN") or "<APNS_DEVICE_TOKEN not set>"
    )
    topic = os.environ.get("APNS_TOPIC") or "<APNS_TOPIC not set>"
    url, headers, body = build_apns_request(device_token, topic, payload)
    # Annotate that authorization is absent because there's no key
    headers["authorization"] = "Bearer <requires certs/apns.p8>"
    result = {
        "mode": "log",
        "method": "POST",
        "url": url,
        "headers": headers,
        "body": json.loads(body),
    }
    # ponytail: warning, not info — uvicorn leaves root unhandled at WARNING, so
    # info would be swallowed and the log-only evidence never printed
    logger.warning("[APNs LOG-ONLY] %s", json.dumps(result, indent=2))
    return result


def _send_real(
    key_id: str,
    team_id: str,
    device_token: str,
    topic: str,
    payload: dict,
) -> dict:
    import httpx

    key_pem = _KEY_PATH.read_text()
    jwt_token = sign_apns_jwt(key_pem, key_id, team_id, iat=int(time.time()))
    url, headers, body = build_apns_request(device_token, topic, payload, jwt_token)

    # ponytail: http2=True required for APNs HTTP/2 transport
    with httpx.Client(http2=True) as client:
        resp = client.post(url, headers=headers, content=body, timeout=10)

    result = {
        "mode": "real",
        "method": "POST",
        "url": url,
        "status": resp.status_code,
        "response": resp.text,
    }
    logger.warning("[APNs REAL] status=%s body=%s", resp.status_code, resp.text)
    return result
