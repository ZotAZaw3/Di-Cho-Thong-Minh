-- Một người ở được nhiều nhóm gia đình; vào nhóm phải qua lời mời và người được mời đồng ý.

-- Bỏ giới hạn "mỗi người một nhóm" (khóa chính (group_id, user_id) vẫn chặn trùng trong một nhóm).
DROP INDEX IF EXISTS public.group_members_one_active_group;
CREATE INDEX group_members_user_active_idx ON public.group_members (user_id) WHERE left_at IS NULL;

CREATE TABLE public.group_invitations (
  id bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  group_id bigint NOT NULL,
  user_id bigint NOT NULL,
  invited_by bigint NOT NULL,
  status character varying(10) DEFAULT 'pending' NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  responded_at timestamp with time zone,
  CONSTRAINT group_invitations_pkey PRIMARY KEY (id),
  CONSTRAINT group_invitations_status_check CHECK (status IN ('pending', 'accepted', 'declined', 'cancelled')),
  CONSTRAINT group_invitations_group_id_fkey FOREIGN KEY (group_id) REFERENCES public.family_groups(id),
  CONSTRAINT group_invitations_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id),
  CONSTRAINT group_invitations_invited_by_fkey FOREIGN KEY (invited_by) REFERENCES public.users(id)
);
-- Mỗi nhóm chỉ có một lời mời đang chờ cho một người; đã từ chối thì mời lại được.
CREATE UNIQUE INDEX group_invitations_one_pending ON public.group_invitations (group_id, user_id) WHERE status = 'pending';
CREATE INDEX group_invitations_user_pending_idx ON public.group_invitations (user_id) WHERE status = 'pending';
ALTER TABLE public.group_invitations ENABLE ROW LEVEL SECURITY;
