"""the last number of the decisions"""

import sqlalchemy as sa
from alembic import op

revision = "0003"
down_revision = "0002"
branch_labels = None
depends_on = None


def upgrade() -> None:
    # Filled when old decisions are cleaned up. Until then the decisions themselves say it.
    op.add_column(
        "conversation_members", sa.Column("decision_seq", sa.BigInteger(), server_default="0", nullable=False)
    )


def downgrade() -> None:
    op.drop_column("conversation_members", "decision_seq")
