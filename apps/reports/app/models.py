from datetime import UTC, datetime
from enum import StrEnum
from uuid import UUID, uuid4

from pydantic import BaseModel, ConfigDict, Field


class ReportStatus(StrEnum):
    PENDING = "PENDING"


class ReportInput(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True, str_strip_whitespace=True)
    name: str = Field(min_length=1, max_length=120)
    type: str = Field(min_length=1, max_length=80)


class Report(ReportInput):
    model_config = ConfigDict(frozen=True)
    id: UUID
    status: ReportStatus
    created_at: datetime
    updated_at: datetime


def make_report(data: ReportInput) -> Report:
    now = datetime.now(UTC)
    return Report(
        **data.model_dump(), id=uuid4(), status=ReportStatus.PENDING, created_at=now, updated_at=now
    )
