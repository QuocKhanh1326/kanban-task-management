SET LOCAL lock_timeout = '5s';

ALTER TABLE public.profiles ALTER COLUMN email DROP NOT NULL;

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
    display_name text := COALESCE(
        NULLIF(btrim(NEW.raw_user_meta_data->>'full_name'), ''),
        NULLIF(btrim(NEW.raw_user_meta_data->>'name'), ''),
        NULLIF(split_part(NEW.email, '@', 1), '')
    );
BEGIN
    INSERT INTO public.profiles AS profile (id, email, full_name, avatar_url)
    VALUES (
        NEW.id,
        NEW.email,
        COALESCE(display_name, 'Người dùng'),
        COALESCE(NEW.raw_user_meta_data->>'avatar_url', NEW.raw_user_meta_data->>'picture', '')
    )
    ON CONFLICT (id) DO UPDATE SET
        email = COALESCE(EXCLUDED.email, profile.email),
        full_name = COALESCE(display_name, profile.full_name),
        avatar_url = CASE
            WHEN profile.avatar_url IS NULL OR profile.avatar_url = ''
            THEN EXCLUDED.avatar_url
            ELSE profile.avatar_url
        END;
    RETURN NEW;
END;
$function$;
