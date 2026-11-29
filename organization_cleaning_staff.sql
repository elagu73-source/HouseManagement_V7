BEGIN;

CREATE TABLE public.organization_cleaning_staff (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    organization_id uuid NOT NULL DEFAULT public.current_organization_id()
        REFERENCES public.organizations(id) ON DELETE CASCADE,
    name text NOT NULL CHECK (name = btrim(name) AND char_length(name) BETWEEN 1 AND 100)
);

CREATE UNIQUE INDEX organization_cleaning_staff_unique_name
    ON public.organization_cleaning_staff (organization_id, lower(name));

ALTER TABLE public.organization_cleaning_staff ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.organization_cleaning_staff FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.organization_cleaning_staff TO authenticated;
GRANT INSERT (name) ON public.organization_cleaning_staff TO authenticated;

CREATE POLICY organization_cleaning_staff_read ON public.organization_cleaning_staff
FOR SELECT TO authenticated USING (
    organization_id = (SELECT public.current_organization_id())
    AND ((SELECT public.current_organization_role()) = 'admin'
        OR (SELECT public.current_user_is_superadmin()))
);

CREATE POLICY organization_cleaning_staff_insert ON public.organization_cleaning_staff
FOR INSERT TO authenticated WITH CHECK (
    organization_id = (SELECT public.current_organization_id())
    AND ((SELECT public.current_organization_role()) = 'admin'
        OR (SELECT public.current_user_is_superadmin()))
);

COMMIT;
