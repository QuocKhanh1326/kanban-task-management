INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('avatars', 'avatars', false, 2097152, ARRAY['image/jpeg', 'image/png', 'image/webp']);

CREATE POLICY profile_avatars_insert ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'avatars'
  AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
);

CREATE POLICY profile_avatars_select ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'avatars'
  AND (
    (storage.foldername(name))[1] = (SELECT auth.uid())::text
    OR EXISTS (
      SELECT 1
      FROM public.profiles AS profile
      WHERE profile.id::text = (storage.foldername(storage.objects.name))[1]
        AND profile.avatar_url = 'avatars/' || storage.objects.name
        AND EXISTS (
          SELECT 1
          FROM public.boards AS board
          WHERE board.owner_id = profile.id
            OR EXISTS (
              SELECT 1
              FROM public.board_members AS member
              WHERE member.board_id = board.id AND member.user_id = profile.id
            )
        )
    )
  )
);
