ALTER TABLE public.houses
    ADD COLUMN IF NOT EXISTS google_maps_url text;
