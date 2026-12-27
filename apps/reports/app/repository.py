from threading import Lock
from uuid import UUID

from app.models import Report, ReportInput, make_report


class Repository:
    def __init__(self) -> None:
        self._items: dict[UUID, Report] = {}
        self._lock = Lock()

    def create(self, data: ReportInput) -> Report:
        item = make_report(data)
        with self._lock:
            self._items[item.id] = item
        return item

    def list(self) -> list[Report]:
        with self._lock:
            return list(self._items.values())

    def get(self, report_id: UUID) -> Report | None:
        with self._lock:
            return self._items.get(report_id)
