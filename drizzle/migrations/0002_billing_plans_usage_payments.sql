CREATE TABLE public.subscriptions (
  user_id uuid PRIMARY KEY,
  plan text NOT NULL CHECK (plan IN ('starter','pro','enterprise')),
  expires_at timestamptz,
  source text NOT NULL DEFAULT 'payment' CHECK (source IN ('payment','granted')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT ON public.subscriptions TO authenticated;
GRANT ALL ON public.subscriptions TO service_role;
ALTER TABLE public.subscriptions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users read own subscription" ON public.subscriptions FOR SELECT TO authenticated USING (auth.uid() = user_id);

CREATE TABLE public.usage_daily (
  user_id uuid NOT NULL,
  day date NOT NULL,
  kind text NOT NULL CHECK (kind IN ('ai','build')),
  count integer NOT NULL DEFAULT 0 CHECK (count >= 0),
  PRIMARY KEY (user_id, day, kind)
);
GRANT SELECT ON public.usage_daily TO authenticated;
GRANT ALL ON public.usage_daily TO service_role;
ALTER TABLE public.usage_daily ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users read own usage" ON public.usage_daily FOR SELECT TO authenticated USING (auth.uid() = user_id);

CREATE TABLE public.payments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  plan text NOT NULL CHECK (plan IN ('starter','pro','enterprise')),
  lamports bigint NOT NULL CHECK (lamports > 0),
  reference text NOT NULL UNIQUE,
  wallet text NOT NULL,
  signature text UNIQUE,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','confirmed','failed')),
  created_at timestamptz NOT NULL DEFAULT now(),
  confirmed_at timestamptz
);
CREATE INDEX payments_user_id_idx ON public.payments (user_id, created_at DESC);
GRANT SELECT ON public.payments TO authenticated;
GRANT ALL ON public.payments TO service_role;
ALTER TABLE public.payments ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users read own payments" ON public.payments FOR SELECT TO authenticated USING (auth.uid() = user_id);

-- Counts one use for today (UTC) unless the limit is already reached. Returns false when refused.
CREATE OR REPLACE FUNCTION public.consume_usage(_user uuid, _kind text, _limit integer)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  _count integer;
BEGIN
  IF _limit IS NULL OR _limit <= 0 THEN
    RETURN false;
  END IF;
  INSERT INTO public.usage_daily (user_id, day, kind, count)
  VALUES (_user, (now() AT TIME ZONE 'utc')::date, _kind, 1)
  ON CONFLICT (user_id, day, kind)
  DO UPDATE SET count = public.usage_daily.count + 1
  WHERE public.usage_daily.count < _limit
  RETURNING count INTO _count;
  RETURN _count IS NOT NULL;
END;
$$;

-- Gives back one use when the work it paid for never started.
CREATE OR REPLACE FUNCTION public.release_usage(_user uuid, _kind text)
RETURNS void
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  UPDATE public.usage_daily SET count = count - 1
  WHERE user_id = _user AND day = (now() AT TIME ZONE 'utc')::date AND kind = _kind AND count > 0;
$$;

REVOKE ALL ON FUNCTION public.consume_usage(uuid, text, integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.release_usage(uuid, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consume_usage(uuid, text, integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.release_usage(uuid, text) TO service_role;

INSERT INTO public.subscriptions (user_id, plan, expires_at, source)
SELECT id, 'enterprise', NULL, 'granted' FROM public.profiles
WHERE lower(email) = 'almeflehabdalrhman33@gmail.com';