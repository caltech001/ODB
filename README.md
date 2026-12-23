# Open Door Bakery (ODB)

Bakery Reservation MVP: a mobile-first web app for reserving bread for in-store pickup, with a staff page for stock and orders.

**Status:** Phases 1 and 2 of the Implementation Plan (app and database setup). The home page is a temporary setup check. The storefront, checkout and staff pages come in Phases 3 to 5.

## Set up

You need [Node.js](https://nodejs.org) 22 or newer and a free [Supabase](https://supabase.com) project.

1. **Create the database.** In Supabase, open the SQL Editor. Paste and run these files from `supabase/`, one at a time and in this order:
   1. `schema.sql` creates the tables, order rules and permissions.
   2. `seed.sql` adds the breads. The names are real, but the prices and counts are samples.
   3. `test.sql` checks the rules. It should end with "All checks passed". It undoes its own test data.
2. **Create the manager login.** In Supabase, go to Authentication > Users and add an email and password. Put that email in `manager.sql` and run it in the SQL Editor. It should return one row.
3. **Connect the app.** Copy `.env.example` to `.env.local`. Fill in the project URL and publishable key, which are under Connect in your Supabase project. Never use the secret key here, and never commit `.env.local`.
4. **Run the app.**

   ```bash
   npm install
   npm run dev
   ```

   Open <http://localhost:3000>. You should see three green ticks and 12 breads.

## What differs from the Database Schema document

- `orders.payment_status` (`unpaid` or `paid`) is new. Staff set it by hand after checking a MoMo payment. A payment gateway could set the same column later.
- The badge always follows a tracked count, so In Stock cannot be shown for a count of 0 to 3.
- The limit of 3 pending orders also holds when orders arrive at the same moment.
- An unknown payment method returns `INVALID_PAYMENT_METHOD`. Names and MoMo references are limited to 100 characters.
- Default access to the tables is removed before the documented permissions are granted, because some Supabase projects start with it open.
- The breads are the bakery's real list instead of the sample one. The prices and counts are still samples, and the Specialty category is empty for now.

## What is here

- `app/`, `lib/`: the Next.js app
- `supabase/`: the database scripts
- `docs/`: the six v2 planning documents (PRD, TRD, App Flow, Database Schema, Design Brief, Implementation Plan)
- `docs/BUILD_RULES.md`: the five confirmed rules for the build
- `design/screenshots/`: pictures of each screen
- `design/source/`: source of the interactive preview, a Claude Design canvas. These files need the canvas to run, so they do not work when opened directly in a browser.

Customer names, phone numbers (including the MoMo number) and prices in the design are samples. The pickup hours and separate stock at each pickup place are waiting for confirmation.

| Storefront | Checkout | Order success | Staff: stock | Staff: orders |
|---|---|---|---|---|
| ![Storefront](design/screenshots/1-storefront.png) | ![Checkout](design/screenshots/2-checkout.png) | ![Order success](design/screenshots/3-order-success.png) | ![Staff stock](design/screenshots/4-staff-stock.png) | ![Staff orders](design/screenshots/5-staff-orders.png) |
