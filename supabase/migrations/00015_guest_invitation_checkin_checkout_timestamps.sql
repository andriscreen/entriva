ALTER TABLE public.guest_invitations
  ADD COLUMN IF NOT EXISTS checked_in_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS checked_out_at TIMESTAMPTZ;

COMMENT ON COLUMN public.guest_invitations.checked_in_at IS
  'Timestamp recorded when the guest QR code is scanned for check-in.';

COMMENT ON COLUMN public.guest_invitations.checked_out_at IS
  'Timestamp recorded when the guest QR code is scanned again for check-out.';

CREATE OR REPLACE FUNCTION public.kiosk_process_guest_invitation_scan(
  p_qr_code TEXT
)
RETURNS TABLE (
  outcome TEXT,
  guest_name TEXT,
  guest_status public.guest_status
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  invitation_row public.guest_invitations%ROWTYPE;
BEGIN
  SELECT invitation.*
  INTO invitation_row
  FROM public.guest_invitations AS invitation
  WHERE invitation.qr_code = p_qr_code
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN QUERY
    SELECT 'not_found'::TEXT, NULL::TEXT, NULL::public.guest_status;
    RETURN;
  END IF;

  IF invitation_row.status = 'checked_in' THEN
    UPDATE public.guest_invitations AS invitation
    SET
      status = 'completed',
      checked_out_at = clock_timestamp()
    WHERE invitation.id = invitation_row.id;

    RETURN QUERY
    SELECT 'checked_out'::TEXT, invitation_row.guest_name, 'completed'::public.guest_status;
    RETURN;
  END IF;

  IF invitation_row.status <> 'invited' THEN
    RETURN QUERY
    SELECT
      CASE
        WHEN invitation_row.status = 'completed' THEN 'already_checked_out'
        ELSE 'invalid'
      END::TEXT,
      invitation_row.guest_name,
      invitation_row.status;
    RETURN;
  END IF;

  IF (invitation_row.visit_date AT TIME ZONE 'Asia/Jakarta')::DATE
    <> (clock_timestamp() AT TIME ZONE 'Asia/Jakarta')::DATE THEN
    RETURN QUERY
    SELECT 'not_today'::TEXT, invitation_row.guest_name, invitation_row.status;
    RETURN;
  END IF;

  UPDATE public.guest_invitations AS invitation
  SET
    status = 'checked_in',
    checked_in_at = clock_timestamp()
  WHERE invitation.id = invitation_row.id;

  RETURN QUERY
  SELECT 'checked_in'::TEXT, invitation_row.guest_name, 'checked_in'::public.guest_status;
END;
$$;

REVOKE ALL ON FUNCTION public.kiosk_process_guest_invitation_scan(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.kiosk_process_guest_invitation_scan(TEXT) TO anon, authenticated;
