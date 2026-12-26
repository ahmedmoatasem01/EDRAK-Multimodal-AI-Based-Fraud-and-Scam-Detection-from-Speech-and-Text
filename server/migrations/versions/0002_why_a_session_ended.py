"""why a session ended"""

import sqlalchemy as sa
from alembic import op

revision = "0002"
down_revision = "0001"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("sessions", sa.Column("revoked_why", sa.Text(), nullable=True))
    op.execute("UPDATE sessions SET revoked_why = 'expired' WHERE revoked_at IS NOT NULL")
    # Alembic does not find check rules by itself.
    op.create_check_constraint(
        op.f("ck_sessions_revoked_why_known"),
        "sessions",
        "revoked_why IS NULL OR revoked_why IN ('other_phone', 'suspended', 'deleted', 'expired')",
    )
    op.create_check_constraint(
        op.f("ck_sessions_revoked_has_reason"), "sessions", "(revoked_at IS NULL) = (revoked_why IS NULL)"
    )


def downgrade() -> None:
    op.drop_column("sessions", "revoked_why")
