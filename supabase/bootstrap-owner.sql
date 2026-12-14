-- Run AFTER registering your own account through the PWA.
-- Replace the example number with the exact normalized number used at signup.
-- Example format: +919876543210
update public.profiles
set role = 'owner'
where phone = '+91XXXXXXXXXX';

-- Verify that exactly one account was promoted:
select id, full_name, phone, role
from public.profiles
where phone = '+91XXXXXXXXXX';
