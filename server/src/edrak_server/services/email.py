"""Sends the email with the sign-in code. Its text stands in docs/COPY.md."""

import asyncio
import logging
import smtplib
import ssl
from email.message import EmailMessage

from edrak_server.config import Settings
from edrak_server.logging import log

_TIMEOUT_S = 15

SUBJECT = "Your EDRAK code"
TEXT = """\
{code} is your EDRAK code. It works for 10 minutes.

Did you not ask for it? Then ignore this email. Give this code to nobody. EDRAK never asks for it.
"""

# This one goes to the team and not to a user.
TEAM_SUBJECT = "EDRAK: a new report"
TEAM_TEXT = """\
Somebody reported a person or a message in EDRAK. Look at it within a day: the command is "reports" (docs/RUNBOOK.md).

This email comes once an hour at most, so there can be more than one.
"""


class Mailer:
    def __init__(self, settings: Settings) -> None:
        self._settings = settings

    async def send_code(self, email: str, code: str) -> None:
        """Runs after the answer has gone, so nobody can wait for an error here. It is logged, without the address."""
        await self._to(email, SUBJECT, TEXT.format(code=code))

    async def tell_the_team(self) -> None:
        await self._to(self._settings.team_email, TEAM_SUBJECT, TEAM_TEXT)

    async def _to(self, email: str, subject: str, text: str) -> None:
        message = EmailMessage()
        message["From"] = self._settings.mail_from
        message["To"] = email
        message["Subject"] = subject
        message.set_content(text)
        try:
            await asyncio.to_thread(self._send, message)
        except (OSError, smtplib.SMTPException) as error:
            log("email_failed", level=logging.ERROR, error=error)

    def _send(self, message: EmailMessage) -> None:
        settings = self._settings
        if settings.mail_security == "tls":
            server = smtplib.SMTP_SSL(
                settings.mail_host, settings.mail_port, timeout=_TIMEOUT_S, context=ssl.create_default_context()
            )
        else:
            server = smtplib.SMTP(settings.mail_host, settings.mail_port, timeout=_TIMEOUT_S)
        with server:
            if settings.mail_security == "starttls":
                server.starttls(context=ssl.create_default_context())
            if settings.mail_user:
                server.login(settings.mail_user, settings.mail_password)
            server.send_message(message)
