"""Tests for the hall capacity queue (src/generators/capacity_queue.py)."""

from datetime import date, datetime
from collections import Counter

import pytest

from capacity_queue import HourlyCapacity, apply_hall_capacity


# 2026-01-05 is a Monday. Weekdays operate at full capacity,
# the weekend is closed (factor 0.0).
CAPACITY = {
    date(2026, 1, 5): 1.0,
    date(2026, 1, 6): 1.0,
    date(2026, 1, 7): 1.0,
    date(2026, 1, 8): 1.0,
    date(2026, 1, 9): 1.0,
    date(2026, 1, 10): 0.0,
    date(2026, 1, 11): 0.0,
    date(2026, 1, 12): 1.0,
}

MONDAY_MORNING = datetime(2026, 1, 5, 6, 30)


def make_pick(picking_id, order_id, hall, wanted):
    return {
        "picking_id": picking_id,
        "order_id": order_id,
        "hall_id": hall,
        "pick_datetime": wanted.isoformat(timespec="seconds"),
    }


class TestHourlyCapacityConstruction:
    def test_rejects_non_positive_capacity(self):
        with pytest.raises(ValueError):
            HourlyCapacity(CAPACITY, picks_per_hour={1: 0})

    def test_rejects_duplicate_hall_after_normalization(self):
        with pytest.raises(ValueError):
            HourlyCapacity(CAPACITY, picks_per_hour={"1": 42, 1: 42})

    def test_rejects_unknown_hall_on_reserve(self):
        queue = HourlyCapacity(CAPACITY, picks_per_hour={1: 42})
        with pytest.raises(ValueError):
            queue.reserve(99, MONDAY_MORNING)


class TestReserve:
    def test_first_picks_stay_in_requested_hour(self):
        queue = HourlyCapacity(CAPACITY, picks_per_hour={1: 42})
        first = queue.reserve(1, MONDAY_MORNING)
        assert first == MONDAY_MORNING

    def test_full_hour_overflows_to_next_hour(self):
        queue = HourlyCapacity(CAPACITY, picks_per_hour={1: 42})
        for _ in range(42):
            timestamp = queue.reserve(1, MONDAY_MORNING)
        assert timestamp.hour == 6

        overflow = queue.reserve(1, MONDAY_MORNING)
        assert overflow.hour == 7

    def test_reduced_capacity_rounds_down(self):
        # Monday runs at half staff: 10 picks/hour * 0.5 factor = 5 slots.
        half_monday = dict(CAPACITY)
        half_monday[date(2026, 1, 5)] = 0.5
        queue = HourlyCapacity(half_monday, picks_per_hour={1: 10})
        for _ in range(5):
            timestamp = queue.reserve(1, MONDAY_MORNING)
        assert timestamp.hour == 6

        overflow = queue.reserve(1, MONDAY_MORNING)
        assert overflow.hour == 7

    def test_closed_day_skips_to_next_working_day(self):
        sunday = datetime(2026, 1, 11, 10, 0)
        queue = HourlyCapacity(CAPACITY, picks_per_hour={1: 42})
        timestamp = queue.reserve(1, sunday)
        assert timestamp.date() == date(2026, 1, 12)
        assert timestamp.hour == 6


class TestApplyHallCapacity:
    def test_hourly_limit_is_never_exceeded(self):
        records = [
            make_pick(f"P{i:03d}", f"O{i:03d}", 1, datetime(2026, 1, 5, 6, 40))
            for i in range(100)
        ]
        apply_hall_capacity(records, CAPACITY)

        per_hour = Counter()
        for record in records:
            scheduled = datetime.fromisoformat(record["pick_datetime"])
            per_hour[(scheduled.date(), scheduled.hour)] += 1

        assert all(count <= 42 for count in per_hour.values())
        assert per_hour[(date(2026, 1, 5), 6)] == 42

    def test_order_picks_stay_chronological(self):
        wanted = datetime(2026, 1, 5, 6, 40)
        records = [
            make_pick(f"P{i}", "ORDER-1", 3, wanted)
            for i in range(5)
        ]
        apply_hall_capacity(records, CAPACITY)

        scheduled = [
            datetime.fromisoformat(r["pick_datetime"]) for r in records
        ]
        assert scheduled == sorted(scheduled)
        assert all(ts >= wanted for ts in scheduled)
        # Hall 3 fits only 4 picks/hour: the 5th must move to the next hour.
        assert scheduled[-1].hour == 7

    def test_urgent_picks_win_same_hour_slots(self):
        wanted = datetime(2026, 1, 5, 6, 40)
        deadline = "2026-01-06T06:00:00"
        metadata = {}
        records = []
        for i in range(6):
            order_id = f"O{i}"
            priority = "URGENT" if i < 2 else "NORMAL"
            metadata[order_id] = {"deadline": deadline, "priority": priority}
            records.append(make_pick(f"P{i}", order_id, 3, wanted))

        apply_hall_capacity(records, CAPACITY, order_metadata=metadata)

        hour6 = {
            r["order_id"]
            for r in records
            if datetime.fromisoformat(r["pick_datetime"]).hour == 6
        }
        # Hall 3 fits 4 picks in the first hour: both URGENT orders must
        # be among them when deadlines and arrival times are equal.
        assert {"O0", "O1"}.issubset(hour6)

    def test_preserves_record_fields(self):
        records = [
            {
                "picking_id": "P1",
                "order_id": "O1",
                "hall_id": 1,
                "pick_datetime": MONDAY_MORNING.isoformat(timespec="seconds"),
                "picked_quantity": "3",
            }
        ]
        apply_hall_capacity(records, CAPACITY)
        assert records[0]["picked_quantity"] == "3"
        assert datetime.fromisoformat(records[0]["pick_datetime"]) == MONDAY_MORNING
