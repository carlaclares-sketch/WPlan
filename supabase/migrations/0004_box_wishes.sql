-- WPlan: lista de desejos por caixinha (nome, preço e foto de cada item).
-- Guardada na própria caixinha, então quem participa dela vê e edita.
alter table public.boxes add column wishes jsonb not null default '[]';
