-- Checks the order, stock and permission rules. Run in the SQL Editor after schema.sql.
-- Success shows "All checks passed". A failure stops with a message naming the check.
-- The test data is undone at the end. The only trace is that a few order numbers are skipped.

do $$
declare
  c_tracked constant uuid := '00000000-0000-4000-8000-000000000001'; -- count 10
  c_untracked constant uuid := '00000000-0000-4000-8000-000000000002'; -- no count
  c_staff constant uuid := '00000000-0000-4000-8000-000000000003';
  c_stranger constant uuid := '00000000-0000-4000-8000-000000000004';
  c_phone constant text := '0000000001';
  v_case record;
  v_result jsonb;
  v_order public.orders;
  v_product public.products;
  v_error text;
  v_count integer;
begin
  insert into public.products (id, name, price, category, stock_count) values
    (c_tracked, 'Test tracked', 15.00, 'Loaves', 10),
    (c_untracked, 'Test untracked', 7.50, 'Rolls', null);
  insert into auth.users (id, email) values
    (c_staff, 'test-staff@example.invalid'), (c_stranger, 'test-stranger@example.invalid');
  insert into public.users (id, email, full_name) values
    (c_staff, 'test-staff@example.invalid', 'Test Staff');

  -- Orders that must be refused, placed as a customer
  set local role anon;
  for v_case in
    select * from (values
      ('empty order', 'Ama', c_phone, 'momo', interval '1 hour', '[]'::jsonb, 'EMPTY_ORDER'),
      ('short name', 'A', c_phone, 'momo', '1 hour', jsonb_build_array(jsonb_build_object('product_id', c_tracked, 'quantity', 1)), 'INVALID_DETAILS'),
      ('bad phone', 'Ama', '24000', 'momo', '1 hour', jsonb_build_array(jsonb_build_object('product_id', c_tracked, 'quantity', 1)), 'INVALID_DETAILS'),
      ('unknown payment', 'Ama', c_phone, 'card', '1 hour', jsonb_build_array(jsonb_build_object('product_id', c_tracked, 'quantity', 1)), 'INVALID_PAYMENT_METHOD'),
      ('pickup in the past', 'Ama', c_phone, 'momo', '-1 hour', jsonb_build_array(jsonb_build_object('product_id', c_tracked, 'quantity', 1)), 'INVALID_PICKUP_TIME'),
      ('pickup after 24 hours', 'Ama', c_phone, 'momo', '25 hours', jsonb_build_array(jsonb_build_object('product_id', c_tracked, 'quantity', 1)), 'INVALID_PICKUP_TIME'),
      ('zero of an item', 'Ama', c_phone, 'momo', '1 hour', jsonb_build_array(jsonb_build_object('product_id', c_untracked, 'quantity', 0)), 'INVALID_QUANTITY'),
      ('21 of an item', 'Ama', c_phone, 'momo', '1 hour', jsonb_build_array(jsonb_build_object('product_id', c_untracked, 'quantity', 21)), 'INVALID_QUANTITY'),
      ('21 of an item, split in two', 'Ama', c_phone, 'momo', '1 hour', jsonb_build_array(jsonb_build_object('product_id', c_untracked, 'quantity', 20), jsonb_build_object('product_id', c_untracked, 'quantity', 1)), 'INVALID_QUANTITY'),
      ('more than remain', 'Ama', c_phone, 'momo', '1 hour', jsonb_build_array(jsonb_build_object('product_id', c_tracked, 'quantity', 11)), 'NOT_ENOUGH:' || c_tracked || ':10')
    ) as t (name, customer, phone, payment, pickup_in, items, expected)
  loop
    v_error := 'accepted';
    begin
      perform public.place_order(v_case.customer, v_case.phone, v_case.payment, null,
        now() + v_case.pickup_in, v_case.items);
    exception when others then
      v_error := sqlerrm;
    end;
    assert v_error = v_case.expected,
      format('%s: expected %s, got %s', v_case.name, v_case.expected, v_error);
  end loop;

  -- A good order: 8 tracked and 2 untracked = 8 x 15.00 + 2 x 7.50
  v_result := public.place_order('Ama', c_phone, 'momo', ' REF1 ', now() + interval '1 hour',
    jsonb_build_array(
      jsonb_build_object('product_id', c_tracked, 'quantity', 8),
      jsonb_build_object('product_id', c_untracked, 'quantity', 2)));
  assert (v_result->>'total')::numeric = 135.00, 'order total is wrong';
  assert v_result->>'order_ref' ~ '^BK-[0-9]+$', 'order reference is wrong';

  -- Customers cannot read or change orders, staff details or stock
  foreach v_error in array array[
    'select 1 from public.orders', 'select 1 from public.order_items',
    'select 1 from public.users', 'insert into public.orders default values',
    'update public.products set price = 0', 'delete from public.products'
  ] loop
    begin
      execute v_error;
      raise exception 'customers are allowed to run: %', v_error;
    exception when insufficient_privilege then null;
    end;
  end loop;
  reset role;

  select * into v_order from public.orders where order_ref = v_result->>'order_ref';
  assert v_order.status = 'pending' and v_order.payment_status = 'unpaid'
    and v_order.momo_reference = 'REF1' and v_order.total = 135.00, 'order was saved wrongly';
  select * into v_product from public.products where id = c_tracked;
  assert v_product.stock_count = 2 and v_product.stock_status = 'low_stock',
    'stock was not reduced to 2, Almost Done';

  -- A login that is not on the staff list sees and changes nothing
  perform set_config('request.jwt.claims', json_build_object('sub', c_stranger)::text, true);
  set local role authenticated;
  assert not exists (select 1 from public.orders), 'a non-staff login can read orders';
  update public.products set price = 0 where id = c_tracked;
  get diagnostics v_count = row_count;
  assert v_count = 0, 'a non-staff login can change stock';
  reset role;

  -- Staff can read orders, record a payment and cancel, but not edit totals
  perform set_config('request.jwt.claims', json_build_object('sub', c_staff)::text, true);
  set local role authenticated;
  assert exists (select 1 from public.orders where id = v_order.id), 'staff cannot read orders';
  update public.orders set payment_status = 'paid' where id = v_order.id;
  get diagnostics v_count = row_count;
  assert v_count = 1, 'staff cannot mark an order paid';
  begin
    update public.orders set total = 0 where id = v_order.id;
    raise exception 'staff can edit an order total';
  exception when insufficient_privilege then null;
  end;
  update public.orders set status = 'cancelled' where id = v_order.id;
  select * into v_product from public.products where id = c_tracked;
  assert v_product.stock_count = 10 and v_product.stock_status = 'in_stock',
    'cancelling did not return the stock';

  -- Badges follow the count
  for v_case in
    select * from (values (0, 'sold_out'), (1, 'low_stock'), (3, 'low_stock'), (4, 'in_stock'))
      as t (stock, badge)
  loop
    update public.products set stock_count = v_case.stock where id = c_tracked
    returning * into v_product;
    assert v_product.stock_status = v_case.badge, format('badge is wrong at a count of %s', v_case.stock);
  end loop;
  update public.products set stock_status = 'sold_out' where id = c_tracked returning * into v_product;
  assert v_product.stock_count = 0, 'tapping Sold Out did not clear the count';
  reset role;

  -- Fourth pending order for one phone is refused
  set local role anon;
  for i in 1..4 loop
    v_error := 'accepted';
    begin
      perform public.place_order('Ama', c_phone, 'cash_on_pickup', null, now() + interval '1 hour',
        jsonb_build_array(jsonb_build_object('product_id', c_untracked, 'quantity', 1)));
    exception when others then
      v_error := sqlerrm;
    end;
    assert v_error = case when i <= 3 then 'accepted' else 'TOO_MANY_ORDERS' end,
      format('pending order %s: got %s', i, v_error);
  end loop;

  -- Undo everything above
  raise exception using errcode = 'ODB01', message = 'undo test data';
exception when sqlstate 'ODB01' then null;
end;
$$;

select 'All checks passed' as result;
