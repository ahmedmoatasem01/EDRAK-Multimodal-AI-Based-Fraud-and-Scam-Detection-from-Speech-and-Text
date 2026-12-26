"""Two people who write to each other, for tests with the whole server."""

import uuid


def chat_of(server, me: dict, other: dict) -> str:
    return server.ask(me, "POST", "/v1/conversations", {"account_id": other["account_id"]}).json()["conversation_id"]


def says(phone, chat: str, words: str) -> dict:
    """The answer. What comes before it is saved."""
    phone.send({"type": "message.send", "client_id": str(uuid.uuid4()), "conversation_id": chat, "text": words})
    while (message := phone.next())["type"] == "item":
        phone.send({"type": "ack", "item_ids": [message["item_id"]]})
    assert message["type"] == "accepted", message
    return message


def decision(phone, event_id: str) -> dict:
    """The decision about this message. What comes before it is saved."""
    while True:
        message = phone.next()
        if message["type"] == "item":
            phone.send({"type": "ack", "item_ids": [message["item_id"]]})
            if message["kind"] == "decision" and message["event_id"] == event_id:
                return message
