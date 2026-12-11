"""Tests for pipeline validation rules (src/pipeline/validation.py)."""

from datetime import datetime

import pytest

from validation import (
    parse_datetime,
    require_columns,
    unique_ids,
    validate_orders,
    validate_packing,
    validate_picking,
    validate_shipping,
)


ORDER_DT = datetime(2026, 1, 5, 7, 0)
DEADLINE_DT = datetime(2026, 1, 6, 8, 0)
PICK_DT = datetime(2026, 1, 5, 9, 0)
PACK_START_DT = datetime(2026, 1, 5, 10, 0)
PACK_END_DT = datetime(2026, 1, 5, 10, 30)
SHIPPED_DT = datetime(2026, 1, 5, 12, 0)
DELIVERED_DT = datetime(2026, 1, 6, 7, 0)


def make_order(order_id="O1"):
    return {
        "order_id": order_id,
        "order_datetime": ORDER_DT.isoformat(timespec="seconds"),
        "requested_delivery_datetime": DEADLINE_DT.isoformat(timespec="seconds"),
        "delivery_priority": "NORMAL",
        "total_items": "1",
        "total_weight_kg": "5.0",
    }


def make_order_item(order_id="O1", item_id="I1", product_id="P1"):
    return {
        "order_item_id": item_id,
        "order_id": order_id,
        "product_id": product_id,
        "requested_quantity": "10",
    }


def make_pick(order_id="O1", item_id="I1", picked="10"):
    return {
        "picking_id": "PK1",
        "order_item_id": item_id,
        "order_id": order_id,
        "product_id": "P1",
        "inventory_id": "INV1",
        "location_id": "L1",
        "picking_method": "PICKING_CART",
        "container_type": "BOX",
        "container_id": "C1",
        "location_scan": "TRUE",
        "container_scan": "TRUE",
        "pick_status": "PICKED",
        "pick_datetime": PICK_DT.isoformat(timespec="seconds"),
        "picked_quantity": picked,
    }


def make_packing(**overrides):
    row = {
        "packing_id": "PA1",
        "order_id": "O1",
        "packing_type": "SMALL_PACKAGE",
        "packing_area": "KLEIN_PACKEN",
        "packing_station": "H1-KP",
        "package_type": "BOX_201",
        "container_id": "C1",
        "container_type": "BOX",
        "container_count": "1",
        "article_count": "3",
        "total_quantity": "10",
        "order_weight_kg": "5.0",
        "container_scan": "TRUE",
        "order_complete": "TRUE",
        "packing_status": "PACKED",
        "packing_started_at": PACK_START_DT.isoformat(timespec="seconds"),
        "packing_completed_at": PACK_END_DT.isoformat(timespec="seconds"),
    }
    row.update(overrides)
    return row


def make_shipping(**overrides):
    row = {
        "shipment_id": "S1",
        "order_id": "O1",
        "packing_id": "PA1",
        "shipping_method": "PARCEL",
        "transport_mode": "ROAD",
        "vehicle_type": "VAN",
        "carrier": "DHL",
        "origin_country": "Germany",
        "destination_country": "France",
        "destination_region": "Europe",
        "tracking_number": "T1",
        "shipment_status": "DELIVERED",
        "packing_completed_at": PACK_END_DT.isoformat(timespec="seconds"),
        "shipped_at": SHIPPED_DT.isoformat(timespec="seconds"),
        "requested_delivery_datetime": DEADLINE_DT.isoformat(timespec="seconds"),
        "delivered_at": DELIVERED_DT.isoformat(timespec="seconds"),
        "transit_hours": "19",
        "fulfillment_hours": "24",
        "delivery_margin_hours": "1",
        "on_time_delivery": "TRUE",
        "delivery_priority": "NORMAL",
    }
    row.update(overrides)
    return row


class TestHelpers:
    def test_require_columns_raises_on_missing(self):
        rows = [{"a": "1"}]
        with pytest.raises(AssertionError):
            require_columns(rows, {"a", "b"}, "Test")

    def test_require_columns_raises_on_empty(self):
        with pytest.raises(AssertionError):
            require_columns([], {"a"}, "Test")

    def test_unique_ids_detects_duplicates(self):
        rows = [{"id": "1"}, {"id": "1"}]
        with pytest.raises(AssertionError):
            unique_ids(rows, "id", "Test")

    def test_parse_datetime(self):
        assert parse_datetime("2026-01-05T07:00:00") == ORDER_DT


class TestOrderRules:
    def test_deadline_must_be_after_order_datetime(self):
        order = make_order()
        order["requested_delivery_datetime"] = ORDER_DT.isoformat(
            timespec="seconds"
        )
        products = [{"product_id": "P1"}]
        with pytest.raises(AssertionError):
            validate_orders([order], [make_order_item()], products)

    def test_order_without_items_is_rejected(self):
        with pytest.raises(AssertionError):
            validate_orders(
                [make_order()],
                [],
                [{"product_id": "P1"}],
            )


class TestPickingRules:
    def test_picked_quantity_may_not_exceed_requested(self):
        with pytest.raises(AssertionError):
            validate_picking(
                [make_order()],
                [make_order_item()],
                [make_pick(picked="11")],
                [{"inventory_id": "INV1"}],
            )

    def test_missing_scan_is_rejected(self):
        pick = make_pick()
        pick["location_scan"] = "FALSE"
        with pytest.raises(AssertionError):
            validate_picking(
                [make_order()],
                [make_order_item()],
                [pick],
                [{"inventory_id": "INV1"}],
            )


class TestPackingRules:
    def make_setup(self, packing_row):
        order = make_order()
        item = make_order_item()
        pick = make_pick()
        return [order], [item], [pick], [packing_row]

    def test_heavy_order_requires_pallet(self):
        row = make_packing(
            packing_type="PALLET_SHIPMENT",
            packing_area="PALLET_PACKING",
            package_type="PALLET",
            article_count="10",
            order_weight_kg="35.0",
        )
        validate_packing(*self.make_setup(row))

    def test_heavy_order_as_small_package_is_rejected(self):
        row = make_packing(
            article_count="10",
            order_weight_kg="35.0",
        )
        with pytest.raises(AssertionError):
            validate_packing(*self.make_setup(row))

    def test_small_order_requires_klein_packen(self):
        validate_packing(*self.make_setup(make_packing()))

    def test_mid_size_order_requires_gross_packen(self):
        row = make_packing(
            packing_type="LARGE_PACKAGE",
            packing_area="GROSS_PACKEN",
            package_type="BOX_202",
            article_count="6",
            order_weight_kg="12.0",
        )
        validate_packing(*self.make_setup(row))

    def test_packing_may_not_start_before_last_pick(self):
        row = make_packing(
            packing_started_at="2026-01-05T08:00:00",
            packing_completed_at=PICK_DT.isoformat(timespec="seconds"),
        )
        with pytest.raises(AssertionError):
            validate_packing(*self.make_setup(row))


class TestShippingRules:
    def make_setup(self, shipping_row):
        order = make_order()
        packing = make_packing()
        return [order], [packing], [shipping_row]

    def test_on_time_shipment_passes(self):
        validate_shipping(*self.make_setup(make_shipping()))

    def test_wrong_on_time_flag_is_rejected(self):
        row = make_shipping(on_time_delivery="FALSE")
        with pytest.raises(AssertionError):
            validate_shipping(*self.make_setup(row))

    def test_late_shipment_must_be_flagged(self):
        late_dt = datetime(2026, 1, 6, 9, 0)  # one hour past the deadline
        row = make_shipping(
            delivered_at=late_dt.isoformat(timespec="seconds"),
            on_time_delivery="FALSE",
            transit_hours="21",
        )
        validate_shipping(*self.make_setup(row))

    def test_shipment_before_packing_completed_is_rejected(self):
        row = make_shipping(
            shipped_at=PACK_START_DT.isoformat(timespec="seconds")
        )
        with pytest.raises(AssertionError):
            validate_shipping(*self.make_setup(row))

    def test_foreign_origin_is_rejected(self):
        row = make_shipping(origin_country="Poland")
        with pytest.raises(AssertionError):
            validate_shipping(*self.make_setup(row))
