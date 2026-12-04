-- 1. RLS-safe RPC for customers to replace proof on a rejected or pending_payment purchase
CREATE OR REPLACE FUNCTION public.resubmit_payment_proof(
  p_purchase_id UUID,
  p_proof_image_url TEXT,
  p_payment_method TEXT,
  p_submitted_amount NUMERIC,
  p_transaction_reference TEXT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_purchase RECORD;
BEGIN
  SELECT p.* INTO v_purchase
  FROM public.purchases p
  JOIN public.users u ON u.id = p.user_id
  WHERE p.id = p_purchase_id
    AND u.auth_user_id = auth.uid()
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Purchase not found or unauthorized.';
  END IF;

  IF v_purchase.payment_status NOT IN ('pending_payment', 'rejected') THEN
    RAISE EXCEPTION 'Only pending or rejected purchases can resubmit a receipt.';
  END IF;

  -- Replace previous proof and stale AI verification on the same purchase
  DELETE FROM public.payment_ai_verifications WHERE purchase_id = p_purchase_id;
  DELETE FROM public.payment_proofs WHERE purchase_id = p_purchase_id;

  INSERT INTO public.payment_proofs (
    purchase_id,
    proof_image_url,
    payment_method,
    submitted_amount,
    transaction_reference,
    status
  )
  VALUES (
    p_purchase_id,
    p_proof_image_url,
    p_payment_method,
    p_submitted_amount,
    p_transaction_reference,
    'pending'
  );

  UPDATE public.purchases
  SET payment_status = 'proof_uploaded',
      admin_notes = NULL
  WHERE id = p_purchase_id;

  RETURN TRUE;
END;
$$;

REVOKE ALL ON FUNCTION public.resubmit_payment_proof(UUID, TEXT, TEXT, NUMERIC, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.resubmit_payment_proof(UUID, TEXT, TEXT, NUMERIC, TEXT) TO authenticated, service_role;

-- 2. Enforce at most one active booking per user per drop window (allows Day + Night on same date)
CREATE UNIQUE INDEX IF NOT EXISTS bookings_unique_active_user_window
ON public.bookings (user_id, drop_window_id)
WHERE status IN ('scheduled', 'locked', 'delivered', 'missed');

-- 3. Track manual one-tap WhatsApp delivery confirmation on bookings
ALTER TABLE public.bookings
  ADD COLUMN IF NOT EXISTS whatsapp_sent_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS whatsapp_sent_by UUID REFERENCES public.admin_users(id);

CREATE OR REPLACE FUNCTION public.mark_whatsapp_sent(p_booking_id UUID)
RETURNS TIMESTAMPTZ
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role VARCHAR;
  v_admin_id UUID;
  v_sent_at TIMESTAMPTZ := now();
BEGIN
  v_role := public.get_admin_role();
  IF v_role NOT IN ('owner', 'admin', 'operations') THEN
    RAISE EXCEPTION 'Unauthorized: Only admin or operations can record WhatsApp delivery messages.';
  END IF;

  SELECT id INTO v_admin_id
  FROM public.admin_users
  WHERE auth_user_id = auth.uid()
  LIMIT 1;

  UPDATE public.bookings
  SET whatsapp_sent_at = v_sent_at,
      whatsapp_sent_by = v_admin_id
  WHERE id = p_booking_id
    AND status = 'delivered';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Delivered booking not found.';
  END IF;

  RETURN v_sent_at;
END;
$$;

REVOKE ALL ON FUNCTION public.mark_whatsapp_sent(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_whatsapp_sent(UUID) TO authenticated, service_role;
