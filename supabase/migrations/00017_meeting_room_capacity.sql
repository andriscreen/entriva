CREATE TABLE public.meeting_rooms (
  map_node_id UUID PRIMARY KEY REFERENCES public.map_nodes(id) ON DELETE CASCADE,
  capacity INTEGER CHECK (capacity IS NULL OR capacity > 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE public.meeting_rooms IS
  'Operational capacity metadata for meeting room map nodes; reservations remain managed in Paraspace.';

COMMENT ON COLUMN public.meeting_rooms.map_node_id IS
  'One-to-one reference to the meeting room location in public.map_nodes.';

COMMENT ON COLUMN public.meeting_rooms.capacity IS
  'Maximum meeting room capacity; NULL means the capacity has not been configured.';

INSERT INTO public.meeting_rooms (map_node_id)
SELECT node.id
FROM public.map_nodes AS node
WHERE node.node_type = 'meeting_room'
ON CONFLICT (map_node_id) DO NOTHING;

ALTER TABLE public.meeting_rooms ENABLE ROW LEVEL SECURITY;

GRANT SELECT, INSERT, UPDATE, DELETE ON public.meeting_rooms TO authenticated;

CREATE POLICY "Authenticated users can view meeting room capacity"
  ON public.meeting_rooms
  FOR SELECT
  TO authenticated
  USING (true);

CREATE POLICY "Admin FS can manage meeting room capacity"
  ON public.meeting_rooms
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

CREATE OR REPLACE FUNCTION public.sync_meeting_room_metadata()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.node_type = 'meeting_room' THEN
    INSERT INTO public.meeting_rooms (map_node_id)
    VALUES (NEW.id)
    ON CONFLICT (map_node_id) DO NOTHING;
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER map_nodes_sync_meeting_room_metadata
  AFTER INSERT OR UPDATE OF node_type ON public.map_nodes
  FOR EACH ROW
  EXECUTE FUNCTION public.sync_meeting_room_metadata();
