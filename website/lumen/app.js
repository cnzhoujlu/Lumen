(() => {
  "use strict";

  const state = { skills: [], filtered: [], active: null, query: "" };
  const $ = (id) => document.getElementById(id);
  const listEl = $("list");
  const metaEl = $("meta");
  const detailEl = $("detail");
  const searchEl = $("search");

  const toast = document.createElement("div");
  toast.className = "toast";
  document.body.appendChild(toast);
  let toastTimer = 0;
  function showToast(text) {
    toast.textContent = text;
    toast.classList.add("show");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => toast.classList.remove("show"), 1600);
  }

  function escapeHTML(value) {
    return String(value ?? "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }

  function inline(value) {
    let text = escapeHTML(value);
    text = text.replace(/`([^`]+)`/g, "<code>$1</code>");
    text = text.replace(/\*\*([^*]+)\*\*/g, "<strong>$1</strong>");
    text = text.replace(/\*([^*]+)\*/g, "<em>$1</em>");
    text = text.replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/g, '<a href="$2" target="_blank" rel="noopener">$1</a>');
    return text;
  }

  function renderMarkdown(markdown) {
    const lines = String(markdown).replace(/\r\n/g, "\n").split("\n");
    const html = [];
    let code = [];
    let inCode = false;
    let listType = "";
    let paragraph = [];

    const flushParagraph = () => {
      if (!paragraph.length) return;
      html.push(`<p>${inline(paragraph.join(" "))}</p>`);
      paragraph = [];
    };
    const closeList = () => {
      if (listType) {
        html.push(`</${listType}>`);
        listType = "";
      }
    };

    for (const raw of lines) {
      const line = raw.replace(/\s+$/, "");
      if (line.startsWith("```")) {
        if (inCode) {
          html.push(`<pre><code>${escapeHTML(code.join("\n"))}</code></pre>`);
          code = [];
          inCode = false;
        } else {
          flushParagraph();
          closeList();
          inCode = true;
        }
        continue;
      }
      if (inCode) {
        code.push(raw);
        continue;
      }
      if (!line.trim()) {
        flushParagraph();
        closeList();
        continue;
      }
      const heading = line.match(/^(#{1,3})\s+(.+)$/);
      if (heading) {
        flushParagraph();
        closeList();
        const level = heading[1].length;
        html.push(`<h${level}>${inline(heading[2])}</h${level}>`);
        continue;
      }
      if (line.startsWith("> ")) {
        flushParagraph();
        closeList();
        html.push(`<blockquote>${inline(line.slice(2))}</blockquote>`);
        continue;
      }
      const ul = line.match(/^\s*[-*]\s+(.+)$/);
      const ol = line.match(/^\s*\d+\.\s+(.+)$/);
      if (ul || ol) {
        flushParagraph();
        const type = ul ? "ul" : "ol";
        if (listType !== type) {
          closeList();
          html.push(`<${type}>`);
          listType = type;
        }
        html.push(`<li>${inline((ul || ol)[1])}</li>`);
        continue;
      }
      paragraph.push(line.trim());
    }
    if (inCode) html.push(`<pre><code>${escapeHTML(code.join("\n"))}</code></pre>`);
    flushParagraph();
    closeList();
    return html.join("");
  }

  function tagsHTML(tags) {
    return (tags || []).map((tag) => `<span class="tag">#${escapeHTML(tag)}</span>`).join("");
  }

  function renderList() {
    listEl.innerHTML = "";
    if (!state.filtered.length) {
      listEl.innerHTML = `<div class="meta-line">没有匹配的 Skill。</div>`;
      return;
    }
    for (const skill of state.filtered) {
      const card = document.createElement("button");
      card.type = "button";
      card.className = "skill-card" + (state.active?.id === skill.id ? " active" : "");
      card.innerHTML = `
        <h3>${escapeHTML(skill.title)}</h3>
        <p>${escapeHTML(skill.summary || "")}</p>
        <div class="skill-meta">
          <span>${escapeHTML(skill.author || "未知作者")}</span>
          ${tagsHTML(skill.tags)}
        </div>`;
      card.addEventListener("click", () => openSkill(skill));
      listEl.appendChild(card);
    }
  }

  function filter() {
    const q = state.query.trim().toLowerCase();
    state.filtered = !q ? state.skills : state.skills.filter((skill) => {
      return [skill.title, skill.summary, skill.author, ...(skill.tags || [])]
        .join(" ").toLowerCase().includes(q);
    });
    renderList();
  }

  async function openSkill(skill) {
    state.active = skill;
    renderList();
    detailEl.className = "detail-pane";
    detailEl.innerHTML = `<div class="meta-line">正在加载 ${escapeHTML(skill.title)}…</div>`;
    try {
      const url = new URL(skill.path, document.baseURI);
      const response = await fetch(url, { cache: "no-store" });
      if (!response.ok) throw new Error(`HTTP ${response.status}`);
      const markdown = await response.text();
      detailEl.innerHTML = `
        <div class="detail-head">
          <h1>${escapeHTML(skill.title)}</h1>
          <p class="summary">${escapeHTML(skill.summary || "")}</p>
          <div class="skill-meta">
            <span>作者：${escapeHTML(skill.author || "未知")}</span>
            ${tagsHTML(skill.tags)}
            <span>更新：${escapeHTML(skill.updatedAt || "")}</span>
          </div>
          <div class="actions">
            <button class="action primary" id="copySkill">复制 Skill</button>
            <button class="action" id="copyLink">复制页面链接</button>
          </div>
        </div>
        <article class="markdown">${renderMarkdown(markdown)}</article>`;
      $("copySkill").addEventListener("click", async () => {
        await navigator.clipboard.writeText(markdown);
        showToast("Skill 已复制");
      });
      $("copyLink").addEventListener("click", async () => {
        await navigator.clipboard.writeText(location.href);
        showToast("链接已复制");
      });
    } catch (error) {
      detailEl.innerHTML = `<div class="empty-state"><div class="empty-icon">!</div><h2>加载失败</h2><p>${escapeHTML(error.message)}</p></div>`;
    }
  }

  async function boot() {
    try {
      const response = await fetch("metadata.json", { cache: "no-store" });
      if (!response.ok) throw new Error(`metadata.json HTTP ${response.status}`);
      const metadata = await response.json();
      state.skills = Array.isArray(metadata.skills) ? metadata.skills : [];
      state.filtered = state.skills;
      metaEl.textContent = `${state.skills.length} 个 Skill · 更新于 ${metadata.updatedAt || "—"}`;
      renderList();
      if (state.skills.length) openSkill(state.skills[0]);
    } catch (error) {
      metaEl.textContent = "metadata.json 加载失败";
      listEl.innerHTML = `<div class="meta-line">${escapeHTML(error.message)}</div>`;
    }
  }

  searchEl.addEventListener("input", () => {
    state.query = searchEl.value;
    filter();
  });
  boot();
})();
