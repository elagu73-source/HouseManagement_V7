BEGIN;

CREATE TABLE public.reservation_entry_access (
    reservation_id uuid PRIMARY KEY REFERENCES public.house_reservations(id) ON DELETE CASCADE,
    holder_dni text NOT NULL DEFAULT '' CHECK (char_length(holder_dni) <= 20),
    holder_authorized boolean NOT NULL DEFAULT false CHECK (NOT holder_authorized OR char_length(btrim(holder_dni)) > 0),
    vehicle_plate text NOT NULL DEFAULT '' CHECK (char_length(vehicle_plate) <= 16),
    companions jsonb NOT NULL DEFAULT '[]' CHECK (jsonb_typeof(companions) = 'array' AND jsonb_array_length(companions) <= 100),
    revision uuid NOT NULL DEFAULT gen_random_uuid()
);

ALTER TABLE public.reservation_entry_access ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.reservation_entry_access FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.reservation_entry_access TO authenticated;
GRANT UPDATE (holder_dni, holder_authorized, vehicle_plate, companions, revision)
ON public.reservation_entry_access TO authenticated;

CREATE POLICY reservation_entry_access_read ON public.reservation_entry_access
FOR SELECT TO authenticated
USING (
    public.current_user_can_access_reservation(reservation_id)
    AND (public.current_organization_role() IN ('admin', 'propietario') OR public.current_user_is_superadmin())
);

CREATE POLICY reservation_entry_access_insert ON public.reservation_entry_access
FOR INSERT TO authenticated
WITH CHECK (
    public.current_user_can_access_reservation(reservation_id)
    AND (public.current_organization_role() = 'admin' OR public.current_user_is_superadmin())
);

CREATE POLICY reservation_entry_access_update ON public.reservation_entry_access
FOR UPDATE TO authenticated
USING (
    public.current_user_can_access_reservation(reservation_id)
    AND (public.current_organization_role() = 'admin' OR public.current_user_is_superadmin())
)
WITH CHECK (
    public.current_user_can_access_reservation(reservation_id)
    AND (public.current_organization_role() = 'admin' OR public.current_user_is_superadmin())
);

CREATE FUNCTION public.guardar_autorizacion_reserva(
    p_reservation_id uuid,
    p_revision uuid,
    p_data jsonb
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
    v_revision uuid;
    v_dni text := coalesce(p_data->>'holder_dni', '');
    v_autorizado boolean := coalesce((p_data->>'holder_authorized')::boolean, false);
    v_patente text := coalesce(p_data->>'vehicle_plate', '');
    v_acompanantes jsonb := coalesce(p_data->'companions', '[]'::jsonb);
    v_nombre text := nullif(btrim(p_data->>'tenant_name'), '');
    v_correo text := nullif(btrim(p_data->>'tenant_email'), '');
    v_celular text := nullif(btrim(p_data->>'tenant_phone'), '');
    v_cantidad integer := (p_data->>'guest_count')::integer;
BEGIN
    IF auth.uid() IS NULL
        OR NOT coalesce(public.current_user_can_access_reservation(p_reservation_id), false)
        OR NOT (coalesce(public.current_organization_role() = 'admin', false)
                OR coalesce(public.current_user_is_superadmin(), false)) THEN
        RAISE EXCEPTION 'Acceso denegado' USING ERRCODE = '42501';
    END IF;

    IF v_cantidad < 1 OR char_length(v_nombre) > 100
        OR char_length(v_correo) > 254 OR char_length(v_celular) > 40 THEN
        RAISE EXCEPTION 'Datos de contacto inválidos' USING ERRCODE = '22023';
    END IF;

    IF p_revision IS NULL THEN
        INSERT INTO public.reservation_entry_access (
            reservation_id, holder_dni, holder_authorized, vehicle_plate, companions
        ) VALUES (p_reservation_id, v_dni, v_autorizado, v_patente, v_acompanantes)
        ON CONFLICT (reservation_id) DO NOTHING
        RETURNING revision INTO v_revision;
    ELSE
        UPDATE public.reservation_entry_access
        SET holder_dni = v_dni,
            holder_authorized = v_autorizado,
            vehicle_plate = v_patente,
            companions = v_acompanantes,
            revision = pg_catalog.gen_random_uuid()
        WHERE reservation_id = p_reservation_id AND revision = p_revision
        RETURNING revision INTO v_revision;
    END IF;

    IF v_revision IS NULL THEN RETURN NULL; END IF;

    INSERT INTO public.reservation_details (
        reservation_id, tenant_name, tenant_email, tenant_phone, guest_count
    ) VALUES (p_reservation_id, v_nombre, v_correo, v_celular, v_cantidad)
    ON CONFLICT (reservation_id) DO UPDATE
    SET tenant_name = EXCLUDED.tenant_name,
        tenant_email = EXCLUDED.tenant_email,
        tenant_phone = EXCLUDED.tenant_phone,
        guest_count = EXCLUDED.guest_count;

    RETURN v_revision;
END;
$function$;

REVOKE ALL ON FUNCTION public.guardar_autorizacion_reserva(uuid, uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.guardar_autorizacion_reserva(uuid, uuid, jsonb) TO authenticated;

COMMIT;
