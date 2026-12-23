-- The bakery's breads. Run after schema.sql. Safe to run again: it removes the first
-- set of sample breads, unless they are on an order, and adds only what is missing.
--
-- The names are the bakery's real list. ALL PRICES AND COUNTS ARE SAMPLES: replace them
-- before launch. The Specialty breads are still to come, so that category is empty.

begin;

delete from public.products p
where p.name in (
    'Butter Bread', 'Cocoa Bread', 'Sugar Bread Rolls (Pack of 4)',
    'Wheat Loaf', 'Banana Bread', 'Coconut Bread'
  )
  and not exists (select 1 from public.order_items i where i.product_id = p.id);

insert into public.products (name, price, category, stock_status, stock_count)
select * from (values
  -- name, SAMPLE price, category, SAMPLE badge, SAMPLE count (null = not tracked)
  ('Butter Bread Loaf', 15.00, 'Loaves', 'in_stock', 15),
  ('Butter Bread Rolls', 10.00, 'Rolls', 'in_stock', 20),
  ('Sugar Bread Loaf', 15.00, 'Loaves', 'in_stock', 12),
  ('Sugar Bread Rolls', 10.00, 'Rolls', 'in_stock', 20),
  ('Butter-Mix Bread Loaf', 15.00, 'Loaves', 'in_stock', 8),
  ('Butter-Mix Bread Rolls', 10.00, 'Rolls', 'in_stock', 10),
  ('Brown Bread Loaf', 15.00, 'Loaves', 'sold_out', 0),
  ('Brown Bread Rolls', 10.00, 'Rolls', 'in_stock', 10),
  ('Cocoa Bread Rolls', 10.00, 'Rolls', 'low_stock', 3),
  ('Coconut Bread Loaf', 15.00, 'Loaves', 'in_stock', null),
  ('Coconut Bread Rolls', 10.00, 'Rolls', 'in_stock', 10),
  ('Yellow Bread Rolls', 10.00, 'Rolls', 'in_stock', 10)
) as bread (name, price, category, stock_status, stock_count)
where not exists (select 1 from public.products p where p.name = bread.name);

commit;
