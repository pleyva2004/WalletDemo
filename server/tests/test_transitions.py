"""C1 server-owned transition tests — legal edges + illegal preconditions."""

AUTH = {"Authorization": "Bearer demo-mock-token"}


def _create_listing(client):
    """Arrange helper: POST /listings so ord_demo_001 exists in 'listed'."""
    client.post("/listings", json={}, headers=AUTH)


# ---------------------------------------------------------------------------
# Legal edges
# ---------------------------------------------------------------------------
def test_listed_to_buyer_committed(client):
    _create_listing(client)
    r = client.post("/admin/simulate-buyer")
    assert r.status_code == 200
    assert r.json()["state"] == "buyerCommitted"


def test_buyer_committed_to_transferred(client):
    _create_listing(client)
    client.post("/admin/simulate-buyer")
    r = client.post("/orders/ord_demo_001/transfer", headers=AUTH)
    assert r.status_code == 200
    assert r.json()["state"] == "transferred"


def test_transferred_to_settled(client):
    _create_listing(client)
    client.post("/admin/simulate-buyer")
    client.post("/orders/ord_demo_001/transfer", headers=AUTH)
    r = client.post("/admin/simulate-settlement")
    assert r.status_code == 200
    assert r.json()["state"] == "settled"


# ---------------------------------------------------------------------------
# Illegal preconditions → 409
# ---------------------------------------------------------------------------
def test_simulate_buyer_when_already_buyer_committed_is_409(client):
    _create_listing(client)
    client.post("/admin/simulate-buyer")
    assert client.post("/admin/simulate-buyer").status_code == 409


def test_transfer_when_listed_is_409(client):
    _create_listing(client)
    # state is 'listed', transfer requires 'buyerCommitted'
    assert client.post("/orders/ord_demo_001/transfer", headers=AUTH).status_code == 409


def test_simulate_settlement_when_listed_is_409(client):
    _create_listing(client)
    # state is 'listed', settlement requires 'transferred'
    assert client.post("/admin/simulate-settlement").status_code == 409


def test_simulate_settlement_when_buyer_committed_is_409(client):
    _create_listing(client)
    client.post("/admin/simulate-buyer")
    assert client.post("/admin/simulate-settlement").status_code == 409


def test_simulate_buyer_when_transferred_is_409(client):
    _create_listing(client)
    client.post("/admin/simulate-buyer")
    client.post("/orders/ord_demo_001/transfer", headers=AUTH)
    assert client.post("/admin/simulate-buyer").status_code == 409
