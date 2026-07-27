import pytest
from starlette.testclient import TestClient

from server.main import app, reset_state


@pytest.fixture(autouse=True)
def fresh_state():
    reset_state()
    yield


@pytest.fixture
def client():
    return TestClient(app)
