# Build rules

Confirmed on 2026-12-23. Where a planning document differs, these win.

1. Pickup is in store only, within the next 24 hours.
2. At most 20 of each item, and at most 3 pending orders per phone number.
3. A stock count of 1 to 3 shows "Almost Done".
4. MoMo payments are checked by hand, alongside Pay at Pickup.
5. A paid hosting plan is needed at launch, not during local development.

## Payments

The MVP supports Pay at Pickup and manual Mobile Money. Keep the payment code separate from the rest of the order flow, so that an automated payment gateway can be added later. Do not build payment webhooks in the MVP.

## Design

The bakery is Open Door Bakery (ODB). The layout of all four screens in `design/screenshots/` is approved.
