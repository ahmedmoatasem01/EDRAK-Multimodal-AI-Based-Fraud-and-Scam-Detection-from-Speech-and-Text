def test_listener_and_livekit_import():
    import edrak_listener
    from livekit import rtc

    assert edrak_listener.__doc__
    assert rtc.Room
