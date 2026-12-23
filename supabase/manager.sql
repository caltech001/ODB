-- Gives a login access to the staff page.
-- 1. In Supabase, go to Authentication > Users and add the manager's email and password.
-- 2. Replace the email and name below, then run this. It should return one row.
--    No rows means the email does not match a login. Do not commit the real email.
insert into public.users (id, email, full_name, role)
select id, email, 'Store Manager', 'admin'
from auth.users
where email = 'manager@example.com'
returning email, full_name, role;
