BEGIN;

GRANT DELETE ON public.organization_cleaning_staff TO authenticated;

CREATE POLICY organization_cleaning_staff_delete ON public.organization_cleaning_staff
FOR DELETE TO authenticated USING (
    organization_id = (SELECT public.current_organization_id())
    AND ((SELECT public.current_organization_role()) = 'admin'
        OR (SELECT public.current_user_is_superadmin()))
);

COMMIT;
