-- Sample breads for testing. Run once, after schema.sql.
-- Banana Bread and Coconut Bread come from the approved screen design, so that the
-- Specialty tab is not empty. Replace all of these with the real menu before launch.
insert into public.products (name, price, category, stock_status, stock_count) values
  ('Butter Bread', 15.00, 'Loaves', 'in_stock', 15),
  ('Cocoa Bread', 12.00, 'Loaves', 'low_stock', 3),
  ('Sugar Bread Rolls (Pack of 4)', 10.00, 'Rolls', 'in_stock', 20),
  ('Wheat Loaf', 18.00, 'Loaves', 'sold_out', 0),
  ('Banana Bread', 20.00, 'Specialty', 'in_stock', 8),
  ('Coconut Bread', 16.00, 'Specialty', 'in_stock', null);
