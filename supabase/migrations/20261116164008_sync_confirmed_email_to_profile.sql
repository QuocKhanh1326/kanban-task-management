SET LOCAL lock_timeout = '5s';

-- Email trong hồ sơ do Supabase Auth quản lý.
REVOKE INSERT, UPDATE ON TABLE public.profiles FROM anon, authenticated;
GRANT UPDATE (full_name, bio, avatar_url) ON TABLE public.profiles
    TO authenticated;

CREATE FUNCTION public.sync_profile_confirmed_email()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
    UPDATE public.profiles
    SET email = NEW.email, updated_at = now()
    WHERE id = NEW.id AND email IS DISTINCT FROM NEW.email;
    RETURN NEW;
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.sync_profile_confirmed_email()
    FROM PUBLIC, anon, authenticated;

CREATE TRIGGER sync_profile_confirmed_email
AFTER UPDATE OF email, email_confirmed_at ON auth.users
FOR EACH ROW
WHEN (
    NEW.email_confirmed_at IS NOT NULL
    AND NULLIF(NEW.email, '') IS NOT NULL
    AND (
        OLD.email IS DISTINCT FROM NEW.email
        OR OLD.email_confirmed_at IS DISTINCT FROM NEW.email_confirmed_at
    )
)
EXECUTE FUNCTION public.sync_profile_confirmed_email();
