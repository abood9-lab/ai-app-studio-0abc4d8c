CREATE TABLE public.native_builds (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id text NOT NULL REFERENCES public.projects(id) ON DELETE CASCADE,
  owner_id uuid NOT NULL,
  platform text NOT NULL,
  repo text NOT NULL,
  commit_sha text NOT NULL,
  run_id bigint,
  run_url text NOT NULL DEFAULT '',
  status text NOT NULL DEFAULT 'queued',
  artifacts jsonb NOT NULL DEFAULT '[]'::jsonb,
  failure_log text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.native_builds TO authenticated;
GRANT ALL ON public.native_builds TO service_role;
ALTER TABLE public.native_builds ENABLE ROW LEVEL SECURITY;
CREATE POLICY "own native builds" ON public.native_builds FOR ALL TO authenticated USING (auth.uid() = owner_id) WITH CHECK (auth.uid() = owner_id);
CREATE INDEX native_builds_project_created_idx ON public.native_builds (project_id, created_at DESC);