"""Tests for Bronze data-quality injection (src/pipeline/bronze.py).

The injection must never touch key columns: Silver deduplication depends
on them staying clean.
"""

import random

import pandas as pd
import pytest

from bronze import (
    DUPLICATE_RATE,
    add_category_issue,
    add_whitespace,
    inject_issues,
    is_key_column,
)


def make_frame(rows=200):
    return pd.DataFrame(
        {
            "order_id": [f"O{i:04d}" for i in range(rows)],
            "carrier": ["DHL"] * rows,
            "type": ["STANDARD"] * rows,
            "quantity": [str(10 + i) for i in range(rows)],
        },
        dtype=object,
    )


class TestKeyColumns:
    def test_key_column_detection(self):
        assert is_key_column("order_id")
        assert is_key_column("picking_id")
        assert not is_key_column("carrier")

    def test_key_values_are_never_corrupted(self):
        df = make_frame()
        rng = random.Random(7)
        dirty, _ = inject_issues(df, rng)

        original = sorted(df["order_id"].tolist())
        # Duplicate rows may repeat key values, but the multiset of
        # distinct keys must be identical.
        assert sorted(set(dirty["order_id"])) == sorted(set(original))
        # No whitespace or casing artefacts may appear on keys.
        stripped = dirty["order_id"].str.strip()
        assert (stripped == dirty["order_id"]).all()

    def test_row_count_grows_only_by_duplicates(self):
        df = make_frame()
        rng = random.Random(7)
        dirty, counts = inject_issues(df, rng)

        expected = len(df) + int(len(df) * DUPLICATE_RATE)
        assert len(dirty) == expected
        assert counts["duplicate_rows"] == expected - len(df)


class TestInjection:
    def test_injects_all_issue_types(self):
        df = make_frame(rows=500)
        rng = random.Random(7)
        _, counts = inject_issues(df, rng)

        assert counts["whitespace_issues"] > 0
        assert counts["missing_values"] > 0
        assert counts["category_issues"] > 0
        assert counts["duplicate_rows"] > 0

    def test_is_deterministic_for_same_seed(self):
        df = make_frame(rows=500)
        first, _ = inject_issues(df.copy(), random.Random(42))
        second, _ = inject_issues(df.copy(), random.Random(42))
        pd.testing.assert_frame_equal(first, second)

    def test_whitespace_is_visible_in_output(self):
        df = make_frame(rows=500)
        rng = random.Random(7)
        dirty, counts = inject_issues(df, rng)

        with_spaces = dirty["carrier"].str.startswith(" ").sum()
        assert int(with_spaces) > 0
        assert counts["whitespace_issues"] > 0


class TestValueMutators:
    def test_add_whitespace_wraps_non_empty_value(self):
        assert add_whitespace("DHL") == " DHL "

    def test_add_whitespace_ignores_empty_and_nan(self):
        assert add_whitespace("") == ""
        assert add_whitespace("") == ""
        assert pd.isna(add_whitespace(pd.NA))

    def test_add_category_issue_flips_casing(self):
        assert add_category_issue("DHL") == "dhl"
        assert add_category_issue("dhl") == "DHL"

    def test_add_category_issue_ignores_empty_and_nan(self):
        assert add_category_issue("") == ""
        assert pd.isna(add_category_issue(pd.NA))
