from edrak_server.main import create_app
from fastapi.testclient import TestClient


def test_health_answers():
    answer = TestClient(create_app()).get("/v1/health")
    assert answer.status_code == 200
    assert answer.json()["status"] == "ok"
    assert answer.json()["release_id"].startswith("r-")
    assert set(answer.json()["slots"].values()) == {"stand-in"}
