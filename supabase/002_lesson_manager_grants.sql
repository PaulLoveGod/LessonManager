grant usage on schema public to anon, authenticated;
grant select, update on public.lm_profiles to authenticated;
grant select, insert, update, delete on public.lm_settings, public.lm_lessons, public.lm_members, public.lm_companies, public.lm_places, public.lm_categories, public.lm_blocks, public.lm_bookings, public.lm_chat_messages to authenticated;
grant select, insert, delete on public.lm_admin_messages to authenticated;
revoke all on public.lm_profiles, public.lm_settings, public.lm_lessons, public.lm_members, public.lm_companies, public.lm_places, public.lm_categories, public.lm_blocks, public.lm_bookings, public.lm_chat_messages, public.lm_admin_messages from anon;
