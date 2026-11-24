-- SEC-03: người dùng đã chỉ định hoàn thiện quyền xóa ảnh bìa của chủ bảng.
-- Giữ quyền chủ tệp, giữ kiểm tra chủ bảng; không cấp quyền cho thành viên hoặc anon.
ALTER POLICY storage_objects_delete ON storage.objects
USING (
  (auth.uid() = owner)
  OR (
    bucket_id IN ('covers', 'attachments')
    AND public.is_owner_of_board(((storage.foldername(name))[1])::uuid)
  )
);
