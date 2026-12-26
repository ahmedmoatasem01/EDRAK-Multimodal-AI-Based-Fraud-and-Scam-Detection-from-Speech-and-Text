import pytest
from edrak_server.config import Settings, SettingsError, load_settings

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


def test_the_pilot_does_not_start_with_the_keys_of_a_laptop():
    with pytest.raises(SettingsError, match="EDRAK_DATABASE_URL"):
        load_settings({"EDRAK_ENVIRONMENT": "pilot"})
    assert load_settings({"EDRAK_ENVIRONMENT": "pilot", "EDRAK_DATABASE_URL": DATABASE}).environment == "pilot"


def test_a_secret_is_not_shown():
    assert "very-secret" not in repr(load_settings({"EDRAK_DATABASE_URL": DATABASE}))
