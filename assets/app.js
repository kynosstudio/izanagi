/* Izanagi — página de prévias (etapa 1).
   Lê projetos/músicas publicados do Supabase via REST, no padrão do Drop.
   Votação (etapa 2), comentários (etapa 3) e admin (etapa 4) entram depois,
   sobre o mesmo schema — sem refazer esta página. */
(function () {
  "use strict";

  var TIPOS = {
    single: "Single",
    ep: "EP",
    album: "Álbum",
    ideia: "Ideia",
    guia: "Guia",
  };

  var listaEl = document.getElementById("lista");
  var carregandoEl = document.getElementById("estado-carregando");
  var vazioEl = document.getElementById("estado-vazio");
  var filtroVazioEl = document.getElementById("estado-filtro-vazio");
  var filtrosEl = document.getElementById("filtros");

  var itens = []; // { musica, projeto, tipo }
  var filtroAtual = "tudo";
  var audioAtual = null; // um áudio por vez

  function esc(texto) {
    return String(texto == null ? "" : texto)
      .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;").replace(/'/g, "&#39;");
  }

  function tempo(seg) {
    if (!isFinite(seg) || seg < 0) return "0:00";
    seg = Math.floor(seg);
    var m = Math.floor(seg / 60);
    var s = seg % 60;
    return m + ":" + (s < 10 ? "0" : "") + s;
  }

  function buscar(tabela) {
    var cfg = window.IZANAGI_SUPABASE;
    var url = cfg.url + "/rest/v1/" + tabela +
      "?status=eq.publicado&select=*&order=ordem.asc,criado_em.desc";
    return fetch(url, {
      headers: {
        apikey: cfg.publishableKey,
        Authorization: "Bearer " + cfg.publishableKey,
      },
    }).then(function (r) {
      if (!r.ok) throw new Error(tabela + ": HTTP " + r.status);
      return r.json();
    });
  }

  var CAPA_VAZIA =
    '<div class="capa capa-vazia" aria-hidden="true">' +
    '<svg viewBox="0 0 48 48" focusable="false">' +
    '<path class="engrenagem" d="M24 4l2.2 5.1 5.3-1.7 1 5.5 5.5 1-1.7 5.3L41.4 21l-5.1 2.2 1.7 5.3-5.5 1-1 5.5-5.3-1.7L24 38.4l-2.2-5.1-5.3 1.7-1-5.5-5.5-1 1.7-5.3L6.6 21l5.1-2.2L10 13.5l5.5-1 1-5.5 5.3 1.7z" transform="translate(0 3)"/>' +
    '<path class="lua" d="M30.5 15.5a9 9 0 1 0 4 12.6A10.5 10.5 0 0 1 30.5 15.5z"/>' +
    "</svg></div>";

  function cardHTML(item, indice) {
    var m = item.musica;
    var capaUrl = m.capa_url || (item.projeto && item.projeto.capa_url) || "";
    var capa = capaUrl
      ? '<img class="capa" src="' + esc(capaUrl) + '" alt="Capa de ' + esc(m.titulo) + '" loading="lazy">'
      : CAPA_VAZIA;
    var projetoLinha = item.projeto
      ? '<p class="card-projeto">' + esc(item.projeto.titulo) + "</p>"
      : "";
    var descricao = m.descricao
      ? '<p class="card-descricao">' + esc(m.descricao) + "</p>"
      : "";

    var player;
    if (m.audio_url) {
      player =
        '<div class="player">' +
        '<button type="button" class="play" data-play="' + indice + '" aria-label="Tocar ' + esc(m.titulo) + '">' +
        '<svg class="icone-play" viewBox="0 0 24 24" aria-hidden="true"><path d="M7 4.5v15l13-7.5z"/></svg>' +
        '<svg class="icone-pause" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 4h4.5v16H6zM13.5 4H18v16h-4.5z"/></svg>' +
        "</button>" +
        '<div class="player-meio">' +
        '<input type="range" class="progresso" data-progresso="' + indice + '" min="0" max="1000" value="0" step="1" aria-label="Progresso de ' + esc(m.titulo) + '">' +
        '<div class="tempos"><span data-atual="' + indice + '">0:00</span>' +
        '<span data-total="' + indice + '">' + (m.duracao_seg ? tempo(m.duracao_seg) : "–:––") + "</span></div>" +
        "</div>" +
        '<audio data-audio="' + indice + '" src="' + esc(m.audio_url) + '" preload="metadata"></audio>' +
        "</div>";
    } else {
      player = '<p class="sem-audio">Áudio em breve</p>';
    }

    var letraBotao = m.letra
      ? '<button type="button" class="letra-botao" data-letra="' + indice + '" aria-expanded="false" aria-controls="letra-' + indice + '">Ver letra</button>'
      : "";
    var letra = m.letra
      ? '<div class="letra" id="letra-' + indice + '" hidden>' + esc(m.letra) + "</div>"
      : "";

    return (
      '<article class="card" data-tipo="' + esc(item.tipo) + '">' +
      capa +
      '<div class="card-corpo">' +
      '<span class="selo">' + esc(TIPOS[item.tipo] || "Prévia") + "</span>" +
      "<h3>" + esc(m.titulo) + "</h3>" +
      projetoLinha + descricao + player + letraBotao +
      "</div>" + letra +
      "</article>"
    );
  }

  function renderizar() {
    var visiveis = itens.filter(function (item) {
      return filtroAtual === "tudo" || item.tipo === filtroAtual;
    });
    listaEl.innerHTML = visiveis.map(function (item) {
      return cardHTML(item, itens.indexOf(item));
    }).join("");
    filtroVazioEl.hidden = visiveis.length > 0;
    ligarPlayers();
  }

  function ligarPlayers() {
    listaEl.querySelectorAll("[data-play]").forEach(function (botao) {
      var i = botao.getAttribute("data-play");
      var audio = listaEl.querySelector('[data-audio="' + i + '"]');
      var progresso = listaEl.querySelector('[data-progresso="' + i + '"]');
      var atualEl = listaEl.querySelector('[data-atual="' + i + '"]');
      var totalEl = listaEl.querySelector('[data-total="' + i + '"]');
      if (!audio) return;

      botao.addEventListener("click", function () {
        if (audio.paused) {
          if (audioAtual && audioAtual !== audio) audioAtual.pause();
          audioAtual = audio;
          audio.play();
        } else {
          audio.pause();
        }
      });
      audio.addEventListener("play", function () {
        botao.classList.add("tocando");
        botao.setAttribute("aria-label", botao.getAttribute("aria-label").replace(/^Tocar/, "Pausar"));
      });
      function pausado() {
        botao.classList.remove("tocando");
        botao.setAttribute("aria-label", botao.getAttribute("aria-label").replace(/^Pausar/, "Tocar"));
      }
      audio.addEventListener("pause", pausado);
      audio.addEventListener("ended", function () {
        pausado();
        audio.currentTime = 0;
      });
      audio.addEventListener("loadedmetadata", function () {
        totalEl.textContent = tempo(audio.duration);
      });
      audio.addEventListener("timeupdate", function () {
        if (audio.duration) {
          var pct = (audio.currentTime / audio.duration) * 100;
          progresso.value = Math.round(pct * 10);
          progresso.style.setProperty("--preenchido", pct + "%");
        }
        atualEl.textContent = tempo(audio.currentTime);
      });
      progresso.addEventListener("input", function () {
        if (audio.duration) {
          audio.currentTime = (Number(progresso.value) / 1000) * audio.duration;
          progresso.style.setProperty("--preenchido", Number(progresso.value) / 10 + "%");
          atualEl.textContent = tempo(audio.currentTime);
        }
      });
    });

    listaEl.querySelectorAll("[data-letra]").forEach(function (botao) {
      botao.addEventListener("click", function () {
        var painel = document.getElementById("letra-" + botao.getAttribute("data-letra"));
        var abrir = painel.hidden;
        painel.hidden = !abrir;
        botao.setAttribute("aria-expanded", String(abrir));
        botao.textContent = abrir ? "Esconder letra" : "Ver letra";
      });
    });
  }

  filtrosEl.addEventListener("click", function (e) {
    var botao = e.target.closest("[data-filtro]");
    if (!botao) return;
    filtroAtual = botao.getAttribute("data-filtro");
    filtrosEl.querySelectorAll("[data-filtro]").forEach(function (b) {
      var ativo = b === botao;
      b.classList.toggle("ativo", ativo);
      b.setAttribute("aria-pressed", String(ativo));
    });
    if (audioAtual) audioAtual.pause();
    renderizar();
  });

  Promise.all([buscar("izanagi_musicas"), buscar("izanagi_projetos")])
    .then(function (resultados) {
      var musicas = resultados[0] || [];
      var projetos = {};
      (resultados[1] || []).forEach(function (p) { projetos[p.id] = p; });
      itens = musicas.map(function (m) {
        var projeto = m.projeto_id ? projetos[m.projeto_id] || null : null;
        return {
          musica: m,
          projeto: projeto,
          tipo: (projeto && projeto.tipo) || m.tipo || "guia",
        };
      });
      carregandoEl.hidden = true;
      if (!itens.length) {
        vazioEl.hidden = false;
        return;
      }
      filtrosEl.hidden = false;
      renderizar();
    })
    .catch(function (erro) {
      // Banco ainda sem as tabelas (schema não aplicado) ou rede fora:
      // mostra o estado vazio honesto, sem erro técnico na tela.
      console.warn("Izanagi: não foi possível carregar as prévias.", erro);
      carregandoEl.hidden = true;
      vazioEl.hidden = false;
    });
})();
