-- Izanagi — schema completo (etapa 1: estrutura + banco + prévias com player)
-- Rode no SQL Editor do Supabase, no MESMO projeto do Drop de Ofertas.
-- Idempotente: pode rodar de novo sem duplicar nada.
--
-- O que cada etapa usa:
--   Etapa 1 (agora): izanagi_projetos + izanagi_musicas (leitura pública
--                    do que estiver 'publicado') e os buckets de áudio/capa.
--   Etapa 2:         izanagi_votos + view izanagi_votacao_resultado
--                    (votação sem login, um voto por aparelho).
--   Etapa 3:         izanagi_comentarios (nome livre, nasce 'pendente',
--                    só aparece depois da moderação).
--   Etapa 4:         painel admin — escrita total via public.eh_admin(),
--                    função que já existe no projeto do Drop (não recriar
--                    perfis aqui; o admin é o mesmo login do dashboard).
--
-- Regra geral: RLS ligado em tudo. Publishable key no site é pública por
-- design; quem protege os dados são as policies abaixo.

-- ---------------------------------------------------------------- tabelas

create table if not exists public.izanagi_projetos (
  id uuid primary key default gen_random_uuid(),
  tipo text not null default 'single'
    check (tipo in ('single', 'ep', 'album', 'ideia', 'guia')),
  titulo text not null check (char_length(trim(titulo)) between 1 and 120),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  descricao text not null default '' check (char_length(descricao) <= 500),
  capa_url text not null default '',
  status text not null default 'rascunho'
    check (status in ('rascunho', 'publicado', 'arquivado')),
  ordem integer not null default 0,
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now()
);

create table if not exists public.izanagi_musicas (
  id uuid primary key default gen_random_uuid(),
  projeto_id uuid references public.izanagi_projetos(id) on delete set null,
  -- tipo da música avulsa (sem projeto); com projeto, vale o tipo do projeto
  tipo text not null default 'guia'
    check (tipo in ('single', 'ep', 'album', 'ideia', 'guia')),
  titulo text not null check (char_length(trim(titulo)) between 1 and 120),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  descricao text not null default '' check (char_length(descricao) <= 500),
  letra text not null default '',
  audio_url text not null default '',
  capa_url text not null default '',
  duracao_seg integer check (duracao_seg is null or duracao_seg > 0),
  status text not null default 'rascunho'
    check (status in ('rascunho', 'publicado', 'arquivado')),
  votacao_aberta boolean not null default true,
  ordem integer not null default 0,
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now()
);

-- Etapa 2: um voto por aparelho por música (unique abaixo é a trava;
-- aparelho_hash é um identificador aleatório gerado no navegador, sem login)
create table if not exists public.izanagi_votos (
  id uuid primary key default gen_random_uuid(),
  musica_id uuid not null references public.izanagi_musicas(id) on delete cascade,
  voto smallint not null check (voto in (1, -1)),
  aparelho_hash text not null check (char_length(aparelho_hash) between 16 and 128),
  criado_em timestamptz not null default now(),
  unique (musica_id, aparelho_hash)
);

-- Etapa 3: comentário curto, nome livre, nasce pendente pra moderação
create table if not exists public.izanagi_comentarios (
  id uuid primary key default gen_random_uuid(),
  musica_id uuid not null references public.izanagi_musicas(id) on delete cascade,
  nome text not null check (char_length(trim(nome)) between 2 and 40),
  texto text not null check (char_length(trim(texto)) between 1 and 280),
  status text not null default 'pendente'
    check (status in ('pendente', 'aprovado', 'rejeitado')),
  aparelho_hash text not null default '' check (char_length(aparelho_hash) <= 128),
  criado_em timestamptz not null default now(),
  atualizado_em timestamptz not null default now()
);

create index if not exists izanagi_musicas_publicadas_idx
  on public.izanagi_musicas (status, ordem, criado_em desc);
create index if not exists izanagi_musicas_projeto_idx
  on public.izanagi_musicas (projeto_id);
create index if not exists izanagi_projetos_publicados_idx
  on public.izanagi_projetos (status, ordem, criado_em desc);
create index if not exists izanagi_votos_musica_idx
  on public.izanagi_votos (musica_id);
create index if not exists izanagi_comentarios_musica_idx
  on public.izanagi_comentarios (musica_id, status, criado_em desc);

-- ------------------------------------------------------- atualizado_em

create or replace function public.izanagi_tocar_atualizado_em()
returns trigger language plpgsql as $$
begin
  new.atualizado_em = now();
  return new;
end $$;

drop trigger if exists izanagi_projetos_atualizado on public.izanagi_projetos;
create trigger izanagi_projetos_atualizado
  before update on public.izanagi_projetos
  for each row execute function public.izanagi_tocar_atualizado_em();

drop trigger if exists izanagi_musicas_atualizado on public.izanagi_musicas;
create trigger izanagi_musicas_atualizado
  before update on public.izanagi_musicas
  for each row execute function public.izanagi_tocar_atualizado_em();

drop trigger if exists izanagi_comentarios_atualizado on public.izanagi_comentarios;
create trigger izanagi_comentarios_atualizado
  before update on public.izanagi_comentarios
  for each row execute function public.izanagi_tocar_atualizado_em();

-- ------------------------------------------------------------------- RLS

alter table public.izanagi_projetos enable row level security;
alter table public.izanagi_musicas enable row level security;
alter table public.izanagi_votos enable row level security;
alter table public.izanagi_comentarios enable row level security;

-- Projetos: público lê só publicado; admin (etapa 4) faz tudo
drop policy if exists "izanagi projetos leitura publica" on public.izanagi_projetos;
create policy "izanagi projetos leitura publica" on public.izanagi_projetos
  for select to anon, authenticated using (status = 'publicado');

drop policy if exists "izanagi projetos admin" on public.izanagi_projetos;
create policy "izanagi projetos admin" on public.izanagi_projetos
  for all to authenticated using (public.eh_admin()) with check (public.eh_admin());

-- Músicas: público lê só publicada; admin faz tudo
drop policy if exists "izanagi musicas leitura publica" on public.izanagi_musicas;
create policy "izanagi musicas leitura publica" on public.izanagi_musicas
  for select to anon, authenticated using (status = 'publicado');

drop policy if exists "izanagi musicas admin" on public.izanagi_musicas;
create policy "izanagi musicas admin" on public.izanagi_musicas
  for all to authenticated using (public.eh_admin()) with check (public.eh_admin());

-- Votos (etapa 2): público só INSERE, e só em música publicada com votação
-- aberta. Sem select/update/delete público: ninguém lê hash de aparelho,
-- ninguém troca nem apaga voto. Resultado sai pela view agregada abaixo.
drop policy if exists "izanagi votos insercao publica" on public.izanagi_votos;
create policy "izanagi votos insercao publica" on public.izanagi_votos
  for insert to anon, authenticated
  with check (exists (
    select 1 from public.izanagi_musicas m
    where m.id = musica_id and m.status = 'publicado' and m.votacao_aberta
  ));

drop policy if exists "izanagi votos admin" on public.izanagi_votos;
create policy "izanagi votos admin" on public.izanagi_votos
  for all to authenticated using (public.eh_admin()) with check (public.eh_admin());

-- Comentários (etapa 3): público lê só aprovado e insere forçando
-- 'pendente' (não dá pra nascer aprovado); moderação é do admin.
drop policy if exists "izanagi comentarios leitura publica" on public.izanagi_comentarios;
create policy "izanagi comentarios leitura publica" on public.izanagi_comentarios
  for select to anon, authenticated using (status = 'aprovado');

drop policy if exists "izanagi comentarios insercao publica" on public.izanagi_comentarios;
create policy "izanagi comentarios insercao publica" on public.izanagi_comentarios
  for insert to anon, authenticated
  with check (
    status = 'pendente'
    and exists (
      select 1 from public.izanagi_musicas m
      where m.id = musica_id and m.status = 'publicado'
    )
  );

drop policy if exists "izanagi comentarios admin" on public.izanagi_comentarios;
create policy "izanagi comentarios admin" on public.izanagi_comentarios
  for all to authenticated using (public.eh_admin()) with check (public.eh_admin());

-- ------------------------------------------- resultado da votação (etapa 2)
-- Função agregada: contagens por música, sem expor aparelho_hash.
-- security definer: lê os votos mesmo sem policy pública de select na
-- tabela (view comum devolveu 401 no PostgREST ao testar em 26/12/2026).
-- Uso no site: POST /rest/v1/rpc/izanagi_votacao_resultado
drop view if exists public.izanagi_votacao_resultado;
create or replace function public.izanagi_votacao_resultado()
returns table (musica_id uuid, positivos bigint, negativos bigint, total bigint)
language sql stable security definer set search_path = public as $$
  select
    m.id,
    count(v.id) filter (where v.voto = 1),
    count(v.id) filter (where v.voto = -1),
    count(v.id)
  from public.izanagi_musicas m
  left join public.izanagi_votos v on v.musica_id = m.id
  where m.status = 'publicado'
  group by m.id
$$;

revoke all on function public.izanagi_votacao_resultado() from public;
grant execute on function public.izanagi_votacao_resultado() to anon, authenticated;

-- --------------------------------------------------------------- grants
-- Sem grant, o PostgREST devolve 401 mesmo com policy certa: grant libera
-- a porta, RLS decide a linha. Público: lê publicado/aprovado e insere
-- voto/comentário. Admin (authenticated + eh_admin nas policies): tudo.
grant select on public.izanagi_projetos, public.izanagi_musicas,
  public.izanagi_comentarios to anon, authenticated;
grant insert on public.izanagi_votos, public.izanagi_comentarios
  to anon, authenticated;
grant select, insert, update, delete on public.izanagi_projetos,
  public.izanagi_musicas, public.izanagi_votos, public.izanagi_comentarios
  to authenticated;

-- ------------------------------------------------- storage: áudio e capas
-- Leitura pública (player/capa no site), escrita só admin (etapa 4).
insert into storage.buckets (id, name, public)
values ('izanagi-audio', 'izanagi-audio', true),
       ('izanagi-capas', 'izanagi-capas', true)
on conflict (id) do update set public = true;

drop policy if exists "izanagi storage leitura publica" on storage.objects;
create policy "izanagi storage leitura publica" on storage.objects
  for select to anon, authenticated
  using (bucket_id in ('izanagi-audio', 'izanagi-capas'));

drop policy if exists "izanagi storage admin escreve" on storage.objects;
create policy "izanagi storage admin escreve" on storage.objects
  for insert to authenticated
  with check (bucket_id in ('izanagi-audio', 'izanagi-capas') and public.eh_admin());

drop policy if exists "izanagi storage admin atualiza" on storage.objects;
create policy "izanagi storage admin atualiza" on storage.objects
  for update to authenticated
  using (bucket_id in ('izanagi-audio', 'izanagi-capas') and public.eh_admin())
  with check (bucket_id in ('izanagi-audio', 'izanagi-capas') and public.eh_admin());

drop policy if exists "izanagi storage admin apaga" on storage.objects;
create policy "izanagi storage admin apaga" on storage.objects
  for delete to authenticated
  using (bucket_id in ('izanagi-audio', 'izanagi-capas') and public.eh_admin());
