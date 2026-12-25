import re

from edrak_server.services.crypto import invite_hash, keyed_hash, new_code, new_invite


def test_a_hash_depends_on_everything():
    hashes = {
        keyed_hash("key", "code", "a", "bc"),
        keyed_hash("other", "code", "a", "bc"),
        keyed_hash("key", "invite", "a", "bc"),
        keyed_hash("key", "code", "ab", "c"),
        keyed_hash("key", "code", "abc"),
    }
    assert len(hashes) == 5
    assert keyed_hash("key", "code", "a") == keyed_hash("key", "code", "a")


def test_codes_have_six_digits_also_with_zeros_in_front():
    codes = [new_code() for _ in range(5000)]
    assert all(re.fullmatch(r"[0-9]{6}", code) for code in codes)
    assert any(code.startswith("0") for code in codes)
    assert len(set(codes)) > 4900


def test_an_invite_can_be_read_aloud():
    invites = {new_invite() for _ in range(1000)}
    assert len(invites) == 1000
    assert all(re.fullmatch(r"([2-9A-HJKMNP-TV-Z]{4}-){2}[2-9A-HJKMNP-TV-Z]{4}", invite) for invite in invites)
    one, other = "ABCD-EF23-4567", "ABCD-EF23-4568"
    assert invite_hash("key", " abcd-ef23 4567") == invite_hash("key", one)
    assert invite_hash("key", one) != invite_hash("key", other)
