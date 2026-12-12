ALTER TABLE public.mess_rooms
  ADD COLUMN room_type TEXT NOT NULL DEFAULT 'regular';

UPDATE public.mess_rooms
SET room_type = 'vip'
WHERE room_name ILIKE '%vip%';

ALTER TABLE public.mess_rooms
  ADD CONSTRAINT mess_rooms_room_type_check
  CHECK (room_type IN ('vip', 'regular'));

CREATE TABLE public.mess_room_allocations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  mess_room_id UUID NOT NULL REFERENCES public.mess_rooms(id) ON DELETE RESTRICT,
  guest_invitation_id UUID NOT NULL REFERENCES public.guest_invitations(id) ON DELETE CASCADE,
  check_in_date DATE NOT NULL,
  check_out_date DATE NOT NULL,
  status TEXT NOT NULL DEFAULT 'reserved'
    CHECK (status IN ('reserved', 'cancelled', 'completed')),
  created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  cancelled_at TIMESTAMPTZ,
  completed_at TIMESTAMPTZ,
  CHECK (check_out_date > check_in_date)
);

CREATE INDEX mess_room_allocations_room_dates_idx
  ON public.mess_room_allocations (mess_room_id, check_in_date, check_out_date)
  WHERE status = 'reserved';

CREATE INDEX mess_room_allocations_guest_active_idx
  ON public.mess_room_allocations (guest_invitation_id)
  WHERE status = 'reserved';

ALTER TABLE public.mess_room_allocations ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.mess_room_allocations TO authenticated;

DROP POLICY IF EXISTS "Allow auth users full access to mess_rooms" ON public.mess_rooms;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.mess_rooms TO authenticated;

CREATE POLICY "Authenticated users can view mess rooms"
  ON public.mess_rooms
  FOR SELECT
  TO authenticated
  USING (true);

CREATE POLICY "Admin FS can manage mess rooms"
  ON public.mess_rooms
  FOR ALL
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.profiles AS profile
      WHERE profile.id = auth.uid()
        AND profile.role IN ('admin_fs', 'super_admin')
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.profiles AS profile
      WHERE profile.id = auth.uid()
        AND profile.role IN ('admin_fs', 'super_admin')
    )
  );

CREATE POLICY "Admin FS can view mess room allocations"
  ON public.mess_room_allocations
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.profiles AS profile
      WHERE profile.id = auth.uid()
        AND profile.role IN ('admin_fs', 'super_admin')
    )
  );

CREATE OR REPLACE FUNCTION public.allocate_guest_mess_room(
  p_mess_room_id UUID,
  p_guest_invitation_id UUID,
  p_check_in_date DATE,
  p_check_out_date DATE
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  invitation_status public.guest_status;
  guest_visit_date DATE;
  room_capacity INTEGER;
  occupied_capacity BIGINT;
  allocation_id UUID;
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.profiles AS profile
    WHERE profile.id = auth.uid()
      AND profile.role IN ('admin_fs', 'super_admin')
  ) THEN
    RAISE EXCEPTION 'admin_fs_required' USING ERRCODE = '42501';
  END IF;

  IF p_check_in_date IS NULL OR p_check_out_date IS NULL
    OR p_check_out_date <= p_check_in_date THEN
    RAISE EXCEPTION 'invalid_stay_dates' USING ERRCODE = '22023';
  END IF;

  SELECT
    invitation.status,
    (invitation.visit_date AT TIME ZONE 'Asia/Jakarta')::DATE
  INTO invitation_status, guest_visit_date
  FROM public.guest_invitations AS invitation
  WHERE invitation.id = p_guest_invitation_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'guest_invitation_not_found' USING ERRCODE = '22023';
  END IF;

  IF invitation_status NOT IN ('invited', 'checked_in') THEN
    RAISE EXCEPTION 'guest_invitation_not_active' USING ERRCODE = '22023';
  END IF;

  IF invitation_status = 'invited'
    AND guest_visit_date < (clock_timestamp() AT TIME ZONE 'Asia/Jakarta')::DATE THEN
    RAISE EXCEPTION 'guest_invitation_expired' USING ERRCODE = '22023';
  END IF;

  SELECT COALESCE(room.capacity, 1)
  INTO room_capacity
  FROM public.mess_rooms AS room
  WHERE room.id = p_mess_room_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'mess_room_not_found' USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.mess_room_allocations AS allocation
    WHERE allocation.guest_invitation_id = p_guest_invitation_id
      AND allocation.status = 'reserved'
      AND allocation.check_in_date < p_check_out_date
      AND allocation.check_out_date > p_check_in_date
  ) THEN
    RAISE EXCEPTION 'guest_already_allocated' USING ERRCODE = '23505';
  END IF;

  SELECT COUNT(*)
  INTO occupied_capacity
  FROM public.mess_room_allocations AS allocation
  WHERE allocation.mess_room_id = p_mess_room_id
    AND allocation.status = 'reserved'
    AND allocation.check_in_date < p_check_out_date
    AND allocation.check_out_date > p_check_in_date;

  IF occupied_capacity >= room_capacity THEN
    RAISE EXCEPTION 'mess_room_at_capacity' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.mess_room_allocations (
    mess_room_id,
    guest_invitation_id,
    check_in_date,
    check_out_date,
    created_by
  )
  VALUES (
    p_mess_room_id,
    p_guest_invitation_id,
    p_check_in_date,
    p_check_out_date,
    auth.uid()
  )
  RETURNING id INTO allocation_id;

  RETURN allocation_id;
END;
$$;

REVOKE ALL ON FUNCTION public.allocate_guest_mess_room(UUID, UUID, DATE, DATE) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.allocate_guest_mess_room(UUID, UUID, DATE, DATE) TO authenticated;

CREATE OR REPLACE FUNCTION public.cancel_guest_mess_room_allocation(
  p_allocation_id UUID
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  updated_id UUID;
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.profiles AS profile
    WHERE profile.id = auth.uid()
      AND profile.role IN ('admin_fs', 'super_admin')
  ) THEN
    RAISE EXCEPTION 'admin_fs_required' USING ERRCODE = '42501';
  END IF;

  UPDATE public.mess_room_allocations AS allocation
  SET
    status = 'cancelled',
    cancelled_at = clock_timestamp()
  WHERE allocation.id = p_allocation_id
    AND allocation.status = 'reserved'
  RETURNING allocation.id INTO updated_id;

  IF updated_id IS NULL THEN
    RAISE EXCEPTION 'mess_allocation_not_active' USING ERRCODE = '22023';
  END IF;

  RETURN TRUE;
END;
$$;

REVOKE ALL ON FUNCTION public.cancel_guest_mess_room_allocation(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.cancel_guest_mess_room_allocation(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.release_mess_allocation_for_guest_status()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.status = 'cancelled' AND OLD.status IS DISTINCT FROM NEW.status THEN
    UPDATE public.mess_room_allocations
    SET
      status = 'cancelled',
      cancelled_at = clock_timestamp()
    WHERE guest_invitation_id = NEW.id
      AND status = 'reserved';
  ELSIF NEW.status = 'completed' AND OLD.status IS DISTINCT FROM NEW.status THEN
    UPDATE public.mess_room_allocations
    SET
      status = 'completed',
      completed_at = clock_timestamp()
    WHERE guest_invitation_id = NEW.id
      AND status = 'reserved';
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER guest_invitation_release_mess_allocation
  AFTER UPDATE OF status ON public.guest_invitations
  FOR EACH ROW
  EXECUTE FUNCTION public.release_mess_allocation_for_guest_status();
