# Lumen Skill 助手静态站

部署时把整个 `website/lumen` 目录上传到静态托管站点根目录下的 `lumen/`，确保最终可访问：

- `https://kronoszhou.com/lumen/`
- `https://kronoszhou.com/lumen/metadata.json`
- `https://kronoszhou.com/lumen/skills/xxx.md`

## 目录

```text
lumen/
  index.html
  styles.css
  app.js
  metadata.json
  skills/
    writing-polish.md
    code-review.md
    study-plan.md
```

## metadata.json

```json
{
  "version": 1,
  "updatedAt": "2026-12-02",
  "skills": [
    {
      "id": "writing-polish",
      "title": "中文写作润色",
      "summary": "简介",
      "author": "Kronos",
      "tags": ["写作", "中文"],
      "path": "skills/writing-polish.md",
      "updatedAt": "2026-12-02"
    }
  ]
}
```

- `path` 必须是相对 `lumen/` 的路径。
- 新增 skill：把 `.md` 放进 `skills/`，再在 `metadata.json` 增加一条。
- 本站不依赖后端，也不需要构建步骤；`fetch` 使用相对路径，可在任意静态托管上运行。
- 手机端 Lumen 通过 `https://kronoszhou.com/lumen/metadata.json` 拉取列表，再按 `path` 拉取详情。
