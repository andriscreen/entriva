CREATE TABLE public.audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  actor_role TEXT NOT NULL,
  action TEXT NOT NULL,
  entity_table TEXT NOT NULL,
  entity_id TEXT,
  old_values JSONB,
  new_values JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp()
);

CREATE INDEX audit_logs_created_at_idx
  ON public.audit_logs (created_at DESC);

CREATE INDEX audit_logs_entity_idx
  ON public.audit_logs (entity_table, entity_id, created_at DESC);

ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.audit_logs TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.audit_logs TO service_role;

CREATE POLICY "Super admins can read audit logs"
  ON public.audit_logs
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.profiles AS profile
      WHERE profile.id = auth.uid()
        AND profile.role = 'super_admin'
    )
  );

DROP POLICY IF EXISTS "Allow auth users full access to profiles" ON public.profiles;

CREATE POLICY "Authenticated users can read profiles"
  ON public.profiles
  FOR SELECT
  TO authenticated
  USING (true);

CREATE POLICY "Users can update their own profile"
  ON public.profiles
  FOR UPDATE
  TO authenticated
  USING (id = auth.uid())
  WITH CHECK (id = auth.uid());

CREATE OR REPLACE FUNCTION public.prevent_self_profile_scope_changes()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF auth.uid() IS NOT NULL
    AND auth.uid() = OLD.id
    AND (
      NEW.email IS DISTINCT FROM OLD.email
      OR
      NEW.role IS DISTINCT FROM OLD.role
      OR NEW.plant_location IS DISTINCT FROM OLD.plant_location
    ) THEN
    RAISE EXCEPTION 'Email, role, and plant assignment can only be changed by a Super Admin.'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER profiles_prevent_self_scope_changes
  BEFORE UPDATE OF role, plant_location ON public.profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_self_profile_scope_changes();

DROP POLICY IF EXISTS "Allow auth users full access to map_nodes" ON public.map_nodes;

CREATE POLICY "Authenticated users can read map nodes"
  ON public.map_nodes
  FOR SELECT
  TO authenticated
  USING (true);

CREATE POLICY "Super Admin and plant Logistics Admins can add docks"
  ON public.map_nodes
  FOR INSERT
  TO authenticated
  WITH CHECK (
    (
      node_type = 'dock'
      AND EXISTS (
        SELECT 1
        FROM public.profiles AS profile
        WHERE profile.id = auth.uid()
          AND profile.role = 'admin_logistics'
          AND profile.plant_location = map_nodes.plant_location
      )
    )
    OR EXISTS (
      SELECT 1
      FROM public.profiles AS profile
      WHERE profile.id = auth.uid()
        AND profile.role = 'super_admin'
    )
  );

CREATE POLICY "Super Admin and plant Logistics Admins can update docks"
  ON public.map_nodes
  FOR UPDATE
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.profiles AS profile
      WHERE profile.id = auth.uid()
        AND profile.role = 'super_admin'
    )
    OR (
      node_type = 'dock'
      AND EXISTS (
        SELECT 1
        FROM public.profiles AS profile
        WHERE profile.id = auth.uid()
          AND profile.role = 'admin_logistics'
          AND profile.plant_location = map_nodes.plant_location
      )
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.profiles AS profile
      WHERE profile.id = auth.uid()
        AND profile.role = 'super_admin'
    )
    OR (
      node_type = 'dock'
      AND EXISTS (
        SELECT 1
        FROM public.profiles AS profile
        WHERE profile.id = auth.uid()
          AND profile.role = 'admin_logistics'
          AND profile.plant_location = map_nodes.plant_location
      )
    )
  );

DROP POLICY IF EXISTS "Allow auth users full access to wifi_vouchers" ON public.wifi_vouchers;

CREATE POLICY "IT Support and Super Admin can read WiFi vouchers"
  ON public.wifi_vouchers
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.profiles AS profile
      WHERE profile.id = auth.uid()
        AND profile.role IN ('it_support', 'super_admin')
    )
  );

CREATE POLICY "IT Support and Super Admin can manage WiFi vouchers"
  ON public.wifi_vouchers
  FOR ALL
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.profiles AS profile
      WHERE profile.id = auth.uid()
        AND profile.role IN ('it_support', 'super_admin')
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.profiles AS profile
      WHERE profile.id = auth.uid()
        AND profile.role IN ('it_support', 'super_admin')
    )
  );

CREATE OR REPLACE FUNCTION public.audit_value_projection(
  p_table_name TEXT,
  p_row JSONB
)
RETURNS JSONB
LANGUAGE SQL
IMMUTABLE
SET search_path = pg_catalog, public
AS $$
  SELECT CASE p_table_name
    WHEN 'profiles' THEN jsonb_strip_nulls(jsonb_build_object(
      'role', p_row -> 'role',
      'plant_location', p_row -> 'plant_location'
    ))
    WHEN 'map_nodes' THEN jsonb_strip_nulls(jsonb_build_object(
      'name', p_row -> 'name',
      'plant_location', p_row -> 'plant_location',
      'node_type', p_row -> 'node_type',
      'x_coord', p_row -> 'x_coord',
      'y_coord', p_row -> 'y_coord',
      'is_active', p_row -> 'is_active'
    ))
    WHEN 'guest_invitations' THEN jsonb_strip_nulls(jsonb_build_object(
      'status', p_row -> 'status',
      'visit_date', p_row -> 'visit_date',
      'checked_in_at', p_row -> 'checked_in_at',
      'checked_out_at', p_row -> 'checked_out_at'
    ))
    WHEN 'logistics_queues' THEN jsonb_strip_nulls(jsonb_build_object(
      'status', p_row -> 'status',
      'plant_location', p_row -> 'plant_location',
      'current_node_id', p_row -> 'current_node_id',
      'assigned_dock_id', p_row -> 'assigned_dock_id',
      'approved_by', p_row -> 'approved_by',
      'checked_in_at', p_row -> 'checked_in_at',
      'checked_out_at', p_row -> 'checked_out_at'
    ))
    WHEN 'mess_rooms' THEN jsonb_strip_nulls(jsonb_build_object(
      'room_name', p_row -> 'room_name',
      'plant_location', p_row -> 'plant_location',
      'room_type', p_row -> 'room_type',
      'capacity', p_row -> 'capacity',
      'is_occupied', p_row -> 'is_occupied'
    ))
    WHEN 'mess_room_allocations' THEN jsonb_strip_nulls(jsonb_build_object(
      'mess_room_id', p_row -> 'mess_room_id',
      'guest_invitation_id', p_row -> 'guest_invitation_id',
      'check_in_date', p_row -> 'check_in_date',
      'check_out_date', p_row -> 'check_out_date',
      'status', p_row -> 'status'
    ))
    WHEN 'meeting_rooms' THEN jsonb_strip_nulls(jsonb_build_object(
      'map_node_id', p_row -> 'map_node_id',
      'capacity', p_row -> 'capacity'
    ))
    WHEN 'wifi_vouchers' THEN jsonb_strip_nulls(jsonb_build_object(
      'assigned_guest_id', p_row -> 'assigned_guest_id',
      'is_used', p_row -> 'is_used'
    ))
    WHEN 'vendors' THEN jsonb_strip_nulls(jsonb_build_object(
      'name', p_row -> 'name',
      'company_code', p_row -> 'company_code'
    ))
    ELSE '{}'::JSONB
  END;
$$;

CREATE OR REPLACE FUNCTION public.capture_audit_log()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  actor UUID := auth.uid();
  actor_role TEXT := auth.role();
  old_row JSONB;
  new_row JSONB;
  old_snapshot JSONB;
  new_snapshot JSONB;
  entity_identifier TEXT;
BEGIN
  -- Server-side service-role mutations are audited by their API handlers with verified actor IDs.
  IF actor_role = 'service_role' THEN
    IF TG_OP = 'DELETE' THEN
      RETURN OLD;
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP <> 'INSERT' THEN
    old_row := to_jsonb(OLD);
    old_snapshot := public.audit_value_projection(TG_TABLE_NAME, old_row);
  END IF;

  IF TG_OP <> 'DELETE' THEN
    new_row := to_jsonb(NEW);
    new_snapshot := public.audit_value_projection(TG_TABLE_NAME, new_row);
  END IF;

  IF TG_OP = 'UPDATE' AND old_snapshot IS NOT DISTINCT FROM new_snapshot THEN
    RETURN NEW;
  END IF;

  entity_identifier := COALESCE(
    new_row ->> 'id',
    new_row ->> 'map_node_id',
    old_row ->> 'id',
    old_row ->> 'map_node_id'
  );

  IF actor IS NOT NULL THEN
    SELECT profile.role::TEXT
    INTO actor_role
    FROM public.profiles AS profile
    WHERE profile.id = actor;
  END IF;

  INSERT INTO public.audit_logs (
    actor_id,
    actor_role,
    action,
    entity_table,
    entity_id,
    old_values,
    new_values
  )
  VALUES (
    actor,
    COALESCE(actor_role, 'unknown'),
    lower(TG_OP),
    TG_TABLE_NAME,
    entity_identifier,
    old_snapshot,
    new_snapshot
  );

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER audit_profiles_changes
  AFTER INSERT OR UPDATE OR DELETE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.capture_audit_log();

CREATE TRIGGER audit_map_nodes_changes
  AFTER INSERT OR UPDATE OR DELETE ON public.map_nodes
  FOR EACH ROW EXECUTE FUNCTION public.capture_audit_log();

CREATE TRIGGER audit_guest_invitation_changes
  AFTER INSERT OR UPDATE OR DELETE ON public.guest_invitations
  FOR EACH ROW EXECUTE FUNCTION public.capture_audit_log();

CREATE TRIGGER audit_logistics_queue_changes
  AFTER INSERT OR UPDATE OR DELETE ON public.logistics_queues
  FOR EACH ROW EXECUTE FUNCTION public.capture_audit_log();

CREATE TRIGGER audit_mess_room_changes
  AFTER INSERT OR UPDATE OR DELETE ON public.mess_rooms
  FOR EACH ROW EXECUTE FUNCTION public.capture_audit_log();

CREATE TRIGGER audit_mess_room_allocation_changes
  AFTER INSERT OR UPDATE OR DELETE ON public.mess_room_allocations
  FOR EACH ROW EXECUTE FUNCTION public.capture_audit_log();

CREATE TRIGGER audit_meeting_room_changes
  AFTER INSERT OR UPDATE OR DELETE ON public.meeting_rooms
  FOR EACH ROW EXECUTE FUNCTION public.capture_audit_log();

CREATE TRIGGER audit_wifi_voucher_changes
  AFTER INSERT OR UPDATE OR DELETE ON public.wifi_vouchers
  FOR EACH ROW EXECUTE FUNCTION public.capture_audit_log();

CREATE TRIGGER audit_vendor_changes
  AFTER INSERT OR UPDATE OR DELETE ON public.vendors
  FOR EACH ROW EXECUTE FUNCTION public.capture_audit_log();
