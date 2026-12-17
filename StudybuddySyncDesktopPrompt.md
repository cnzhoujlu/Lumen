# 给 Lumen Studybuddy 桌面端工作区的提示词

你正在维护桌面端 **Lumen Studybuddy**（工作区 `C:\Users\zhouc\LumenProjects\Lumen Studybuddy`，Electron）。手机端 **Lumen iOS** 已经完成 Studybuddy 整合，并把闪卡、题库、错题和 LumenVocab 的学习数据加入了局域网同步。现在需要你扩展桌面端的 LAN 同步模块，让这些数据也能双向同步。

## 手机端已经完成的事情（作为接口契约）

- iOS 底部新增了 **Studybuddy** Tab（时间线右侧），里面包含：
  - MagicCards 闪卡
  - LumenVocab
  - 新题库（自测、错题本、自测记录）
  - 课程同步
- 手机端仍使用 v2 配对与接口：`GET /health`、`GET /v2/status`、`POST /v2/sync`，**协议版本仍为 2，不要升级协议版本**。
- 手机端 `POST /v2/sync` 请求体在原有四个集合之外，额外发送六个可选数组（字段名固定）：
  - `flashcards`
  - `questions`
  - `testSessions`
  - `mistakes`
  - `vocabDecks`
  - `vocabWords`
- 手机端同步响应模型期望 `data.snapshot` 中对应地出现同名字段时，能读懂并应用；缺少这些字段时手机端不会报错，会保持本地数据不变。桌面端**必须始终保持原有四个集合的字段和行为不变**。
- 手机端源码字段以 `C:\Users\zhouc\Desktop\Lumen\Lumen\Features\StudySync\StudySyncModels.swift` 的 `StudySyncFlashcardDTO`、`StudySyncQuestionDTO`、`StudySyncQuizRecordDTO`、`StudySyncMistakeDTO`、`StudySyncVocabDeckDTO`、`StudySyncVocabWordDTO` 为准。请先完整阅读该文件、`StudySyncApplier.swift`、`StudySyncStore.swift`，以及桌面端 `lib/study-store.js`、`lib/sync-server.js`。

## 需要新增的同步字段（尽量直接按手机端字段传递）

### flashcards（MagicCards）
手机端字段：
`id, title, summary, content, courseName, tags, icon, importance, mastery, viewCount, quizCount, quizTargetCount, backgroundKind, backgroundValue, backgroundImageName, attachmentNames, questionsJSON, sourceTitle, chapter, page, sourceURL, reviewDate?, isFavorite, isPinned, relatedCardIDs, secondaryTitle, secondaryContent, formulaMode, createdAt, updatedAt, lastReviewedAt?`

桌面端已有闪卡，字段有重叠（title、summary、contentHtml、favorite、pinned、importance、viewCount、reviewIndex、colors/cover、reminder）。请：
1. 接收 `flashcards` 时按 `id` 合并：已有桌面闪卡则更新；没有则创建桌面闪卡。
2. 把两边可对应的字段互相映射；**必须保留手机端独有字段**（tags、icon、mastery、quizCount、quizTargetCount、backgroundKind/Value/image、attachmentNames、questionsJSON、sourceTitle、chapter、page、sourceURL、reviewDate、relatedCardIDs、secondaryTitle/Content、formulaMode、lastReviewedAt），不要因为桌面端没有这些字段就在下一次响应里丢掉它们。
3. 返回 `snapshot.flashcards` 时必须包含完整的手机端 DTO 字段，`content` 应返回可读正文（`contentHtml` 的纯文本或 HTML 均可，手机端会当纯文本展示）。
4. 闪卡附件文件本身暂不通过 4 MB JSON 传输，只同步 `attachmentNames` 元数据；如果桌面端支持资产传输，另行扩展，但不要把二进制塞进这个 JSON。

### questions（题库）
手机端字段：
`id, courseName, title, typeRaw (single/multiple/blank/judge/proof/solution/drawing/other), stem, options ([String]), answer, answerBoolean?, blanks ([String]), analysis, hint, source, classicLevelRaw (must/classic/normal/innovative/rare), difficulty?, reviewIndex, score?, tags, favorite, pinned, needsReview, answerSourceRaw, answerConfidenceRaw, reviewNote, createdAt, updatedAt`

桌面端题库有自己的 `stemHtml/options[{id,text}]/answerHtml/answerBoolean/blanks[{accepted}]/analysisHtml` 结构。请做双向适配：
- 手机 → 桌面：按 `id` 合并到桌面题库。纯文本转 HTML 时务必做 HTML 转义；`options` 数组转为桌面选项对象；`answer`/`answerBoolean`/`blanks` 正确写入桌面字段；保留 `source/classicLevel/tags/...` 和未知字段；如果桌面已有同 id 题目，遵守 `updatedAt` 新者胜。
- 桌面 → 手机：生成手机端需要的字段，从桌面 HTML 还原为纯文本时至少保留 `<br>` 换行和可读内容；`options` 输出纯文本数组；`blanks` 输出可接受答案字符串数组；`typeRaw` 使用手机端的单值枚举。
- 手机端暂时没有发送 `questions` 的删除墓碑；桌面端收到 `questions` 缺失时不能删除桌面题目，必须保留桌面独有题目。

### mistakes（错题数据）
手机端字段：
`id, courseName, questionTypeRaw (CHOICE/FILL/JUDGE/OTHER), stem, options ([String]), answer, explanation, imageFileNames ([String]), createdAt, reviewCount, correctCount, lastReviewedAt`

桌面端错题本已有更丰富字段（questionId、wrongCount、correctCount、errorTags、masteredAt 等）。请：
- 手机 → 桌面：按 `id` 合并。可尝试用 `stem + courseName` 匹配桌面题目并填 `questionId`；匹配不到时保留手机端错题，不要丢弃。把 `reviewCount` 映射为桌面尝试次数，把 `correctCount`、`lastReviewedAt` 映射过去；能保留的信息尽量保留。
- 桌面 → 手机：按手机端字段返回；`questionTypeRaw` 由关联题目的题型推导（single/multiple→CHOICE，blank→FILL，judge→JUDGE，其余→OTHER）；`stem/options/answer/explanation` 优先从关联题目取，缺失时用错题记录里保存的副本；`reviewCount` 用桌面错题的总练习次数，`correctCount` 用正确次数，`lastReviewedAt` 用最后作答时间。
- 手机端没有发送错题删除墓碑；桌面端收到 `mistakes` 缺失时不能删除桌面错题。

### testSessions（手机自测记录）
手机端字段：
`id, kindRaw, startedAt, finishedAt, total, correct, wrong, questionIDs ([String]), detailJSON`

桌面端已有更完整自测记录。请至少：
- 手机 → 桌面：按 `id` 合并/保存，保留 `detailJSON` 和手机端字段；不要因为字段不同而整体丢弃。
- 桌面 → 手机：对能对应的记录返回手机端字段；`detailJSON` 可保存额外诊断信息。
- 同样不要因为手机端未发送某个旧记录就删除桌面记录。

### vocabDecks / vocabWords（LumenVocab）
桌面端目前基本没有 LumenVocab 数据模型。请新增两个集合到 store（schema 版本按你们现有迁移机制升级），并直接按手机端字段合并/返回：

- `vocabDecks`: `id, name, summary, difficulty, author, kindRaw (wordbook/exam/scenario/custom), isBuiltIn, cover?, browseCount, studyRounds, createdAt, updatedAt`
- `vocabWords`: `id, deckID?, term, meaning, phonetic, partOfSpeech, tags, example, exampleTranslation, seenCount, correctCount, wrongCount, forgotCount, unmasteredCount, createdAt, updatedAt`

要求：
- `deckID` 关联桌面 deck；找不到时保留 word（`deckID` 可保留原值，UI 可显示未归组）。
- 手机端内置词书可能很大；沿用 4 MB 总请求体限制。若确实超过限制，应先提示/分批，不能静默崩溃。优先保证自定义 deck/word 同步；内置词书是否上传可以在桌面端和手机端协议里明确记录。
- 不要删除手机未发送的桌面 deck/word。

## 合并、兼容与协议细节

1. **协议版本仍为 2**，接口不变。`POST /v2/sync` 和返回 `data.snapshot` 增加上述可选字段；老手机客户端不发送这些字段时，桌面端应保持现有四个集合的行为，并保持新增集合不变。
2. 新集合按 `id` 合并，时间戳使用对应字段（一般 `updatedAt`；`testSessions` 可用 `finishedAt`；`mistakes` 用 `lastReviewedAt`）。**本轮手机端没有为这六个集合发送墓碑，所以桌面端不能因为数组缺项而删除已有条目，也不能把缺失数组当成清空。**
3. `summary`/`toPhone`/`totals` 的原有四个集合语义保持不变；可以为桌面端 UI 额外返回 `studybuddyTotals` 或类似统计，但不要破坏手机端已有的 `summary/toPhone/totals` 结构。
4. `GET /health` 仍返回 `protocol: 2`；`GET /v2/status` 的 `lastSync` 可继续只统计四个集合，若要加入扩展集合，请保持原有四个字段存在。
5. 保持 LAN 明文本地 HTTP、Bearer token、4 MB 限制、超时、错误结构和原有鉴权不变；不要引入云端、WebSocket、Bonjour 或第三方依赖。
6. 如果桌面端在 `/v2/sync` 返回的 `snapshot` 中不包含新字段，手机端保持本地数据不动；如果包含，手机端会按上述字段更新到本地。请确保返回形状和字段名完全一致。

## 实现建议

- 在 `lib/study-store.js` 中增加 sanitizer / merge 函数和对应 state 数组；`study-data.json` 的旧数据迁移要兜底（缺失数组时初始化为空，不删除旧数据）。
- 在 `lib/sync-server.js` 中把数组要求写进说明文档和测试；保持 `/health`、`/v2/status`、`/v2/sync` 路径不变。
- 桌面 UI（`src/renderer.js`）至少不要因为新增 state 字段报错；如果时间允许，可把同步后的闪卡/题目/错题/Vocab 数量展示在同步状态里。
- 增加 `npm test` 覆盖：
  - 新手机客户端上传六组数组后，桌面保存并返回完整 `snapshot`；
  - 重复同步不产生重复；
  - 老客户端不传新数组时，桌面原有和新集合数据均不被清空；
  - 桌面修改闪卡/题目/错题/Vocab 后，返回的手机端 DTO 字段正确；
  - 认证失败、协议错误、4 MB 限制、JSON 错误仍然正确。

## 交付

请用中文汇报：
- 修改文件、store schema 变更和迁移方式；
- 六组字段的接收/合并/返回映射；
- 与现有 v2 四集合同步的兼容性；
- `npm test` 结果和未完成项。

不要修改手机端工程；如果发现手机端 DTO 有缺字段，直接在文档里列出，不要自行改协议版本或接口路径。
