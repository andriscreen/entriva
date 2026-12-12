ALTER TABLE public.guest_invitations
  ADD COLUMN guest_email TEXT,
  ADD COLUMN meeting_room_id UUID REFERENCES public.map_nodes(id) ON DELETE SET NULL,
  ADD COLUMN meeting_room TEXT;
