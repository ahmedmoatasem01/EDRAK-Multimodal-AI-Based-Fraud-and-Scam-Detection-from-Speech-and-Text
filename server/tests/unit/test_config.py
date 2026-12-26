import pytest
from edrak_server.config import Settings, SettingsError, load_settings, needs_a_real_model

DATABASE = "postgresql+asyncpg://edrak:very-secret@db/edrak"


def test_nothing_set_is_a_laptop():
    assert load_settings({}) == Settings()


def test_a_setting_comes_from_the_environment():
    settings = load_settings({"EDRAK_REQUESTS_PER_MINUTE": " 30 ", "EDRAK_DATABASE_URL": DATABASE})
    assert settings.requests_per_minute == 30
    assert settings.database_url == DATABASE


@pytest.mark.parametrize("value", ["none", "0", "-1", "1.5", "٣"])
def test_a_wrong_number_is_named_but_not_repeated(value):
    with pytest.raises(SettingsError) as error:
        load_settings({"EDRAK_MAX_BODY_BYTES": value})
    assert str(error.value) == "EDRAK_MAX_BODY_BYTES must be a whole number above 0"


def test_an_unknown_environment_is_refused():
    with pytest.raises(SettingsError, match="EDRAK_ENVIRONMENT must be one of: dev, pilot"):
        load_settings({"EDRAK_ENVIRONMENT": "Pilot"})


PILOT = {
    "EDRAK_ENVIRONMENT": "pilot",
    "EDRAK_DATABASE_URL": DATABASE,
    "EDRAK_HASH_KEY": "h" * 32,
    "EDRAK_TOKEN_KEY": "t" * 32,
    "EDRAK_LISTENER_KEY": "l" * 32,
    "EDRAK_LIVEKIT_KEY": "k" * 32,
    "EDRAK_LIVEKIT_URL": "wss://calls.example",
    "EDRAK_MAIL_PASSWORD": "mail-secret",
    "EDRAK_MAIL_SECURITY": "tls",
}


def test_the_pilot_starts_with_its_own_keys():
    assert load_settings(PILOT).environment == "pilot"


def test_only_the_pilot_needs_a_real_text_model():
    assert not needs_a_real_model(load_settings({}))
    assert needs_a_real_model(load_settings(PILOT))
    assert not needs_a_real_model(load_settings(PILOT | {"EDRAK_STAND_IN_TEXT": "allow"}))
    with pytest.raises(SettingsError, match="EDRAK_STAND_IN_TEXT must be one of: refuse, allow"):
        load_settings(PILOT | {"EDRAK_STAND_IN_TEXT": "yes"})


@pytest.mark.parametrize("name", [name for name in PILOT if name != "EDRAK_ENVIRONMENT"])
def test_the_pilot_does_not_start_with_the_values_of_a_laptop(name):
    with pytest.raises(SettingsError, match=name):
        load_settings({key: value for key, value in PILOT.items() if key != name})


@pytest.mark.parametrize("name", ["EDRAK_HASH_KEY", "EDRAK_TOKEN_KEY", "EDRAK_LISTENER_KEY", "EDRAK_LIVEKIT_KEY"])
def test_a_short_key_is_refused_and_not_repeated(name):
    with pytest.raises(SettingsError, match=name) as error:
        load_settings(PILOT | {name: "short-key"})
    assert "short-key" not in str(error.value)


def test_a_secret_is_not_shown():
    shown = repr(load_settings(PILOT))
    secrets = [
        value
        for name, value in PILOT.items()
        if name.endswith(("_KEY", "_URL", "_PASSWORD")) and "LIVEKIT_URL" not in name
    ]
    assert len(secrets) == 6
    assert not [value for value in secrets if value in shown]


@pytest.mark.parametrize("name", ["EDRAK_LIVEKIT_API_URL", "EDRAK_APNS_URL"])
def test_the_pilot_talks_to_nobody_outside_without_tls(name):
    for url in ("http://calls.example", "http://127.0.0.1.calls.example", "calls.example"):
        with pytest.raises(SettingsError, match=f"{name} must start with https://"):
            load_settings(PILOT | {name: url})
    assert load_settings(PILOT | {name: "https://calls.example"})
    assert load_settings(PILOT | {name: "http://127.0.0.1:7880"})
