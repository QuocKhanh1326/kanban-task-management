-- Áp dụng giới hạn dung lượng và định dạng MIME phía máy chủ cho bucket Storage
-- khớp với giới hạn ứng dụng (covers: 5 MiB chỉ ảnh an toàn; attachments: 20 MiB).

UPDATE storage.buckets
SET
  file_size_limit = 5242880,
  allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp']
WHERE id = 'covers';

UPDATE storage.buckets
SET
  file_size_limit = 20971520
WHERE id = 'attachments';
