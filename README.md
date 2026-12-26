# Izanagi

Site de guias e prévias das músicas do Izanagi — [izanagi.kynoslabs.com.br](https://izanagi.kynoslabs.com.br/)

HTML/CSS/JS puro no GitHub Pages, dados no Supabase (mesmo projeto do Drop de
Ofertas, tabelas `izanagi_*`). Sem anúncio.

## Etapas

1. **Estrutura + banco + página de prévias com player** ← atual
2. Votação positivo/negativo sem login (um voto por aparelho)
3. Comentários curtos com moderação
4. Painel admin completo

O schema completo (incluindo votos e comentários) já está em
[`supabase/schema.sql`](supabase/schema.sql) — aplicar no SQL Editor do
Supabase. A página lê só itens `publicado` via REST com a publishable key;
quem protege os dados é o RLS.

## Estrutura

- `index.html` — página de prévias (principal)
- `assets/styles.css` — visual steampunk roxo/arcane, mobile primeiro
- `assets/app.js` — busca no Supabase, cards, player, letra expansível
- `assets/supabase-config.js` — URL + publishable key (pública por design)
- `supabase/schema.sql` — tabelas, RLS, view de votação e buckets de storage

Novas páginas (portfólio etc.) reaproveitam o header/nav e o CSS — sem
refazer o site.
