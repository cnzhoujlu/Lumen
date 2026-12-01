-- Server-side reviewer/developer flag, used for automatic demo seeding.
CREATE OR REPLACE FUNCTION lumen_is_developer()
RETURNS JSONB
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT jsonb_build_object(
        'developer',
        coalesce(
            (
                SELECT enabled
                FROM lumen_developer_permissions
                WHERE owner_id = auth.uid()
            ),
            FALSE
        )
    );
$$;

REVOKE ALL ON FUNCTION lumen_is_developer() FROM public;
GRANT EXECUTE ON FUNCTION lumen_is_developer() TO authenticated;
