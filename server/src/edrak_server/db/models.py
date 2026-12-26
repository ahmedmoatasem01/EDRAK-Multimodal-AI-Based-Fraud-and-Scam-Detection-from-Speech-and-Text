"""The tables of section 7 of the plan. How long a row is kept is written there; task 8.1 cleans up.

No table holds the text of a message in the clear. It stands only in `delivery_queue.payload`, encrypted, until it is
delivered and checked. Emails stand only in `accounts` and `email_codes`, push addresses only in `devices`.

Rows of other tables are never deleted by themselves with an account: rule R9 names the order, and a forgotten table
must show as an error and not disappear quietly.
"""

import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import (
    ARRAY,
    BigInteger,
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Identity,
    Index,
    MetaData,
    Text,
    UniqueConstraint,
    false,
    func,
    text,
    true,
)
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column


class Base(DeclarativeBase):
    metadata = MetaData(
        naming_convention={
            "ix": "ix_%(table_name)s_%(column_0_N_name)s",
            "uq": "uq_%(table_name)s_%(column_0_N_name)s",
            "ck": "ck_%(table_name)s_%(constraint_name)s",
            "fk": "fk_%(table_name)s_%(column_0_N_name)s",
            "pk": "pk_%(table_name)s",
        }
    )
    type_annotation_map = {  # noqa: RUF012
        datetime: DateTime(timezone=True),
        dict[str, Any]: JSONB,
        str: Text,
        list[str]: ARRAY(Text),
    }


def _one_of(column: str, *values: str, empty: bool = False) -> CheckConstraint:
    known = f"{column} IN ({', '.join(repr(value) for value in values)})"
    return CheckConstraint(f"{column} IS NULL OR {known}" if empty else known, name=f"{column}_known")


LEVELS = ("SAFE", "CAUTION", "WARN", "HELP_NOW")
CHANNELS = ("chat", "voice_note", "call_segment", "call_audio", "call_started", "call_ended")
CALL_STATES = ("ringing", "answered", "connecting", "connected", "ended")
END_REASONS = ("hung_up", "declined", "notice_declined", "missed", "busy", "cancelled", "failed")
# What the phone shows after it was signed out: `signed_out.why` of the contract.
SIGNED_OUT = ("other_phone", "suspended", "deleted", "expired")
FEEDBACK = ("dismiss", "report_missed_scam", "mark_false_alarm", "already_did_it", "block_contact", "displayed")


def _account() -> ForeignKey:
    return ForeignKey("accounts.account_id")


def _chat() -> ForeignKey:
    return ForeignKey("conversations.conversation_id")


def _id() -> Mapped[uuid.UUID]:
    return mapped_column(primary_key=True, default=uuid.uuid4)


def _now() -> Mapped[datetime]:
    return mapped_column(server_default=func.now())


# --- People and phones ---


class AccountRow(Base):
    __tablename__ = "accounts"
    __table_args__ = (
        _one_of("status", "active", "suspended", "deleting"),
        CheckConstraint("email = lower(email)", name="email_small"),
        CheckConstraint("char_length(display_name) <= 80", name="name_length"),
    )

    account_id: Mapped[uuid.UUID] = _id()
    email: Mapped[str] = mapped_column(unique=True)
    display_name: Mapped[str] = mapped_column(server_default="")
    google_sub: Mapped[str | None] = mapped_column(unique=True)
    age_confirmed_at: Mapped[datetime | None]
    consent_at: Mapped[datetime | None]
    consent_version: Mapped[str | None]
    verified_business: Mapped[bool] = mapped_column(server_default=false())
    official_domains: Mapped[list[str]] = mapped_column(server_default="{}")
    status: Mapped[str] = mapped_column(server_default="active")
    created_at: Mapped[datetime] = _now()


class Invite(Base):
    __tablename__ = "invites"

    code_hash: Mapped[bytes] = mapped_column(primary_key=True)
    created_at: Mapped[datetime] = _now()
    expires_at: Mapped[datetime]
    used_by: Mapped[uuid.UUID | None] = mapped_column(_account())
    used_at: Mapped[datetime | None]


class EmailCode(Base):
    __tablename__ = "email_codes"
    __table_args__ = (Index(None, "email", "created_at"),)

    code_id: Mapped[uuid.UUID] = _id()
    email: Mapped[str]
    code_hash: Mapped[bytes]
    created_at: Mapped[datetime] = _now()
    expires_at: Mapped[datetime]
    attempts: Mapped[int] = mapped_column(server_default="0")
    used_at: Mapped[datetime | None]


class Device(Base):
    """A phone names itself, so its id counts only together with its account."""

    __tablename__ = "devices"
    __table_args__ = (
        _one_of("platform", "android", "ios"),
        # Rule R1: one active phone for each account.
        Index("uq_devices_one_active", "account_id", unique=True, postgresql_where=text("active")),
    )

    account_id: Mapped[uuid.UUID] = mapped_column(_account(), primary_key=True)
    device_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)
    platform: Mapped[str]
    app_version: Mapped[str]
    push_token: Mapped[str | None]
    voip_token: Mapped[str | None]
    full_screen_ok: Mapped[bool | None]
    active: Mapped[bool] = mapped_column(server_default=true())
    created_at: Mapped[datetime] = _now()


class Session(Base):
    __tablename__ = "sessions"
    __table_args__ = (
        ForeignKeyConstraint(["account_id", "device_id"], ["devices.account_id", "devices.device_id"]),
        _one_of("revoked_why", *SIGNED_OUT, empty=True),
        CheckConstraint("(revoked_at IS NULL) = (revoked_why IS NULL)", name="revoked_has_reason"),
        Index(None, "account_id"),
    )

    session_id: Mapped[uuid.UUID] = _id()
    account_id: Mapped[uuid.UUID]
    device_id: Mapped[uuid.UUID]
    refresh_hash: Mapped[bytes]
    previous_hash: Mapped[bytes | None]
    # When `previous_hash` was replaced: it works for 60 seconds more (rule R1).
    refreshed_at: Mapped[datetime] = _now()
    created_at: Mapped[datetime] = _now()
    expires_at: Mapped[datetime]
    revoked_at: Mapped[datetime | None]
    revoked_why: Mapped[str | None]


class Contact(Base):
    __tablename__ = "contacts"
    __table_args__ = (
        UniqueConstraint("owner_account_id", "contact_account_id"),
        CheckConstraint("owner_account_id <> contact_account_id", name="two_people"),
        CheckConstraint("char_length(saved_name) <= 80", name="name_length"),
        Index(None, "contact_account_id"),
    )

    contact_id: Mapped[uuid.UUID] = _id()
    owner_account_id: Mapped[uuid.UUID] = mapped_column(_account())
    contact_account_id: Mapped[uuid.UUID] = mapped_column(_account())
    # Empty means: not saved.
    saved_name: Mapped[str | None]
    first_message_at: Mapped[datetime | None]


class Block(Base):
    __tablename__ = "blocks"
    __table_args__ = (
        CheckConstraint("blocker_id <> blocked_id", name="two_people"),
        Index(None, "blocked_id"),
    )

    blocker_id: Mapped[uuid.UUID] = mapped_column(_account(), primary_key=True)
    blocked_id: Mapped[uuid.UUID] = mapped_column(_account(), primary_key=True)
    created_at: Mapped[datetime] = _now()


# --- Chats, messages and calls ---


class Conversation(Base):
    __tablename__ = "conversations"
    __table_args__ = (
        UniqueConstraint("account_a_id", "account_b_id"),
        # One chat for each pair, whoever starts it.
        CheckConstraint("account_a_id < account_b_id", name="in_order"),
        Index(None, "account_b_id"),
    )

    conversation_id: Mapped[uuid.UUID] = _id()
    account_a_id: Mapped[uuid.UUID] = mapped_column(_account())
    account_b_id: Mapped[uuid.UUID] = mapped_column(_account())
    last_seq: Mapped[int] = mapped_column(BigInteger, server_default="0")
    created_at: Mapped[datetime] = _now()


class ConversationMember(Base):
    __tablename__ = "conversation_members"
    __table_args__ = (Index(None, "account_id"),)

    conversation_id: Mapped[uuid.UUID] = mapped_column(_chat(), primary_key=True)
    account_id: Mapped[uuid.UUID] = mapped_column(_account(), primary_key=True)
    delivered_seq: Mapped[int] = mapped_column(BigInteger, server_default="0")
    read_seq: Mapped[int] = mapped_column(BigInteger, server_default="0")
    # The next decision gets a higher number. Written when old decisions are cleaned up, and after a backup came back.
    decision_seq: Mapped[int] = mapped_column(BigInteger, server_default="0")


class Call(Base):
    __tablename__ = "calls"
    __table_args__ = (
        _one_of("state", *CALL_STATES),
        _one_of("end_reason", *END_REASONS, empty=True),
        CheckConstraint("(state = 'ended') = (end_reason IS NOT NULL)", name="end_has_reason"),
        UniqueConstraint("caller_id", "client_id"),
        Index(None, "conversation_id"),
        Index("ix_calls_open", "state", postgresql_where=text("state <> 'ended'")),
    )

    call_id: Mapped[uuid.UUID] = _id()
    conversation_id: Mapped[uuid.UUID] = mapped_column(_chat())
    client_id: Mapped[uuid.UUID]
    caller_id: Mapped[uuid.UUID] = mapped_column(_account())
    callee_id: Mapped[uuid.UUID] = mapped_column(_account())
    state: Mapped[str]
    created_at: Mapped[datetime] = _now()
    notice_caller_at: Mapped[datetime | None]
    notice_callee_at: Mapped[datetime | None]
    connected_at: Mapped[datetime | None]
    ended_at: Mapped[datetime | None]
    end_reason: Mapped[str | None]
    unchecked_s: Mapped[float] = mapped_column(server_default="0")


class Event(Base):
    """That something was said, never what."""

    __tablename__ = "events"
    __table_args__ = (
        _one_of("channel", *CHANNELS),
        UniqueConstraint("conversation_id", "seq"),
        # A phone that sends again creates nothing new. What the server makes itself has no `client_id`.
        Index(
            "uq_events_client_id",
            "sender_account_id",
            "client_id",
            "part",
            unique=True,
            postgresql_where=text("client_id IS NOT NULL"),
            postgresql_nulls_not_distinct=True,
        ),
        # Rule L6: what still has to be checked when the server starts.
        Index("ix_events_not_analysed", "received_at", postgresql_where=text("analysed_at IS NULL")),
        Index(None, "received_at"),
        Index(None, "call_id"),
    )

    event_id: Mapped[uuid.UUID] = _id()
    conversation_id: Mapped[uuid.UUID] = mapped_column(_chat())
    seq: Mapped[int] = mapped_column(BigInteger)
    channel: Mapped[str]
    sender_account_id: Mapped[uuid.UUID] = mapped_column(_account())
    client_id: Mapped[uuid.UUID | None]
    call_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("calls.call_id"))
    note_id: Mapped[uuid.UUID | None]
    part: Mapped[int | None]
    occurred_at: Mapped[datetime]
    received_at: Mapped[datetime] = _now()
    analysed_at: Mapped[datetime | None]
    # From somebody who is blocked: accepted, but never delivered or checked (rule R8).
    dropped: Mapped[bool] = mapped_column(server_default=false())


class QueueItem(Base):
    __tablename__ = "delivery_queue"
    __table_args__ = (
        _one_of("kind", "message", "decision", "call", "contact.gone"),
        Index(None, "recipient_account_id", "position"),
        Index(None, "event_id"),
        Index(None, "expires_at"),
    )

    item_id: Mapped[uuid.UUID] = _id()
    recipient_account_id: Mapped[uuid.UUID] = mapped_column(_account())
    position: Mapped[int] = mapped_column(BigInteger, Identity(always=True), unique=True)
    event_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("events.event_id"))
    kind: Mapped[str]
    payload: Mapped[bytes]
    key_id: Mapped[str]
    created_at: Mapped[datetime] = _now()
    delivered_at: Mapped[datetime | None]
    expires_at: Mapped[datetime]


class VoiceNote(Base):
    __tablename__ = "voice_notes"
    __table_args__ = (Index(None, "event_id"), Index(None, "expires_at"))

    note_id: Mapped[uuid.UUID] = _id()
    event_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("events.event_id"))
    file_ref: Mapped[str]
    duration_s: Mapped[float]
    sha256: Mapped[bytes]
    received_at: Mapped[datetime | None]
    expires_at: Mapped[datetime]


# --- What the engine found ---


class Release(Base):
    __tablename__ = "releases"
    __table_args__ = (Index("uq_releases_one_active", "active", unique=True, postgresql_where=text("active")),)

    release_id: Mapped[str] = mapped_column(primary_key=True)
    parent_release_id: Mapped[str | None] = mapped_column(ForeignKey("releases.release_id"))
    components: Mapped[dict[str, Any]]
    guardian_result: Mapped[dict[str, Any]]
    active: Mapped[bool] = mapped_column(server_default=false())
    created_at: Mapped[datetime] = _now()


class Card(Base):
    __tablename__ = "cards"
    __table_args__ = (Index(None, "event_id"), Index(None, "conversation_id"), Index(None, "created_at"))

    card_id: Mapped[str] = mapped_column(primary_key=True)
    revision: Mapped[int] = mapped_column(primary_key=True)
    event_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("events.event_id"))
    conversation_id: Mapped[uuid.UUID] = mapped_column(_chat())
    viewer_account_id: Mapped[uuid.UUID] = mapped_column(_account())
    # Masked before it comes here (rule L1).
    body: Mapped[dict[str, Any]]
    # Where the links and the marked words are. Numbers only.
    places: Mapped[dict[str, Any]]
    created_at: Mapped[datetime] = _now()


class S1Output(Base):
    __tablename__ = "s1_outputs"
    __table_args__ = (ForeignKeyConstraint(["card_id", "revision"], ["cards.card_id", "cards.revision"]),)

    card_id: Mapped[str] = mapped_column(primary_key=True)
    revision: Mapped[int] = mapped_column(primary_key=True)
    release_id: Mapped[str] = mapped_column(ForeignKey("releases.release_id"))
    body: Mapped[dict[str, Any]]


class Slot(Base):
    """One request, as one of the two people sees it. Each has their own, so the viewer is a part of the key."""

    __tablename__ = "slots"
    __table_args__ = (_one_of("status", "pending", "done", "dropped"), _one_of("level", *LEVELS))

    conversation_id: Mapped[uuid.UUID] = mapped_column(_chat(), primary_key=True)
    viewer_account_id: Mapped[uuid.UUID] = mapped_column(_account(), primary_key=True)
    slot_id: Mapped[str] = mapped_column(primary_key=True)
    action: Mapped[str]
    object_type: Mapped[str | None]
    status: Mapped[str]
    level: Mapped[str]
    body: Mapped[dict[str, Any]]
    closed_at: Mapped[datetime | None]


class DecisionRow(Base):
    """A decision made by time has the next revision of the last card, and no card of its own (rule L5). So there is no
    link to `cards`."""

    __tablename__ = "decisions"
    __table_args__ = (
        _one_of("level", *LEVELS),
        UniqueConstraint("conversation_id", "viewer_account_id", "decision_seq"),
        Index(None, "decided_at"),
    )

    card_id: Mapped[str] = mapped_column(primary_key=True)
    revision: Mapped[int] = mapped_column(primary_key=True)
    conversation_id: Mapped[uuid.UUID] = mapped_column(_chat())
    viewer_account_id: Mapped[uuid.UUID] = mapped_column(_account())
    decision_seq: Mapped[int] = mapped_column(BigInteger)
    decided_at: Mapped[datetime]
    release_id: Mapped[str] = mapped_column(ForeignKey("releases.release_id"))
    level: Mapped[str]
    # Empty for a decision by time or by feedback: it says nothing about a message.
    checked: Mapped[bool | None]
    body: Mapped[dict[str, Any]]
    displayed_at: Mapped[datetime | None]


class EngineState(Base):
    __tablename__ = "engine_states"
    __table_args__ = (Index(None, "next_end_at"),)

    conversation_id: Mapped[uuid.UUID] = mapped_column(_chat(), primary_key=True)
    viewer_account_id: Mapped[uuid.UUID] = mapped_column(_account(), primary_key=True)
    state: Mapped[dict[str, Any]]
    version: Mapped[int]
    # When something ends by time (rule L5).
    next_end_at: Mapped[datetime | None]
    last_event_at: Mapped[datetime]


# --- What people tell us ---


class Feedback(Base):
    __tablename__ = "feedback"
    __table_args__ = (
        _one_of("kind", *FEEDBACK),
        UniqueConstraint("viewer_account_id", "client_id"),
        Index(None, "card_id"),
    )

    feedback_id: Mapped[uuid.UUID] = _id()
    client_id: Mapped[uuid.UUID]
    viewer_account_id: Mapped[uuid.UUID] = mapped_column(_account())
    card_id: Mapped[str]
    revision: Mapped[int]
    slot_id: Mapped[str | None]
    kind: Mapped[str]
    at: Mapped[datetime]
    quarantined: Mapped[bool] = mapped_column(server_default=true())


class AccountReport(Base):
    __tablename__ = "account_reports"
    __table_args__ = (
        _one_of("kind", "person", "missed_scam"),
        _one_of("reason", "scam", "fake_identity", "abuse", "other"),
        _one_of("status", "open", "closed"),
        UniqueConstraint("reporter_id", "client_id"),
        Index(None, "reported_id"),
    )

    report_id: Mapped[uuid.UUID] = _id()
    client_id: Mapped[uuid.UUID]
    reporter_id: Mapped[uuid.UUID] = mapped_column(_account())
    reported_id: Mapped[uuid.UUID] = mapped_column(_account())
    conversation_id: Mapped[uuid.UUID | None] = mapped_column(_chat())
    event_id: Mapped[uuid.UUID | None] = mapped_column(ForeignKey("events.event_id"))
    kind: Mapped[str]
    reason: Mapped[str]
    status: Mapped[str] = mapped_column(server_default="open")
    at: Mapped[datetime] = _now()
    closed_at: Mapped[datetime | None]


class SandboxAction(Base):
    """That somebody typed into the test payment, never what."""

    __tablename__ = "sandbox_actions"
    __table_args__ = (_one_of("kind", "test_payment", "test_code"),)

    account_id: Mapped[uuid.UUID] = mapped_column(_account(), primary_key=True)
    client_id: Mapped[uuid.UUID] = mapped_column(primary_key=True)
    conversation_id: Mapped[uuid.UUID] = mapped_column(_chat())
    kind: Mapped[str]
    at: Mapped[datetime] = _now()


# --- For the team ---


class DeletedAccount(Base):
    """Only to repeat a deletion when a backup is put back (rule R9)."""

    __tablename__ = "deleted_accounts"

    account_hash: Mapped[bytes] = mapped_column(primary_key=True)
    done_at: Mapped[datetime] = _now()


class AdminAction(Base):
    __tablename__ = "admin_actions"

    action_id: Mapped[int] = mapped_column(BigInteger, Identity(always=True), primary_key=True)
    member: Mapped[str]
    command: Mapped[str]
    target_hash: Mapped[bytes | None]
    at: Mapped[datetime] = _now()
