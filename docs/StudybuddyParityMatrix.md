# Studybuddy iOS parity matrix

Updated: 2026-12-22

Legend: **已有** = iOS already had it before this pass; **本轮完成** = implemented in this pass;
**部分** = implemented with a noted limitation; **缺失** = not implemented; **不适用** = iOS/desktop
platform difference.

## Models and records

| Feature | iOS status | Where |
| --- | --- | --- |
| `StudyQuizRecord` title / defaultTitle / retryKind / parentSessionID / replayOf / status / elapsed / endReason / updatedAt | 本轮完成 | `StudyQuestionModels.swift`; old records get computed fallbacks |
| Old records without title or status remain readable | 本轮完成 | `StudyQuizRecord.resolvedTitle`, `statusLabel` |
| `detailJSON` stores config, question IDs, per-question item state, snapshots, elapsed time | 本轮完成 | `StudyQuizSessionState`, `QuizSessionView` |
| `StudyQuestionFolder` + `StudyQuestion.folderID` | 本轮完成 | `StudyQuestionModels.swift`, `LumenContainer.swift` |
| Folder name/length/depth/duplicate validation | 本轮完成 | `StudyQuestionFolderService` |
| Delete folder recursively, move questions to parent | 本轮完成 | `QuestionBankFolderView.deleteFolder` |
| `Mistake.questionID`, wrong/mastered/streak/source session fields | 本轮完成 | `Models.swift` |
| Old mistakes without questionID fallback by stem + course | 本轮完成 | `StudyMistakeRecorder.findMistake`, `StudyQuestionStatistics`, `StudyQuizSessionFactory.mistakeMatches` |
| Per-question attempts/correct/wrong/accuracy/last attempt | 本轮完成 | `StudyQuestionStatistics`, computed from `detailJSON` and mistakes |
| Old records without per-question results treat stats as zero | 本轮完成 | `StudyQuestionStatistics` |
| One-time idempotent startup repair for missing titles/status/question links | 本轮完成 | `StudyBuddyDataRepair` |

## Titles, labels, and history

| Feature | iOS status | Where |
| --- | --- | --- |
| Central default-title rules (single source, multi-source, course, no course, 60-char truncation) | 本轮完成 | `StudyQuizTitle.selfTestDefault` |
| Retry wrong / mistake review / replay default titles | 本轮完成 | `StudyQuizTitle.retryWrongDefault`, `replayDefault`, `mistakeReviewTitle` |
| Central type label priority: 自测 / 本轮错题重练 / 错题本重练 / 复现 | 本轮完成 | `StudyQuizLabel` |
| Central status labels: 进行中 / 已完成 / 超时 / 中途退出 / 已放弃 | 本轮完成 | `StudyQuizLabel.statusLabel` |
| Result page and record detail title editor; empty title restores default | 本轮完成 | `QuizSettlementView`, `QuizRecordDetailView` |
| Title edit updates `updatedAt` and is included in sync payload | 本轮完成 | title editors; `StudySyncPayloadBuilder` |
| “全部自测” entry always visible beside 最近自测 | 本轮完成 | `StudybuddyHomeView.recentCard` |
| Full self-test history route, sorted by `finishedAt` descending, self-test only | 本轮完成 | `Route.quizHistory`, `QuizHistoryView` |
| Empty self-test history can jump back to the question bank | 本轮完成 | `QuizHistoryView` |
| Question bank 自测记录 segment reuses the same record list | 本轮完成 | `QuizRecordList`, `QuestionBankRootView.recordContent` |
| Recent self-test card shows 3 self-test records | 本轮完成 | `StudybuddyHomeView` |
| Mistake book 最近复习 section | 本轮完成 | `MistakeBookContent.recentReviewSection` |
| Record card title + independent type/status/replay tags | 本轮完成 | `QuizRecordSummary`, `QuizRecordCard` |

## Question bank hierarchy

| Feature | iOS status | Where |
| --- | --- | --- |
| Course tiles grouped by courseName, matched Course color, unassigned course bucket | 本轮完成 | `QuestionBankRootView.courseGroups` |
| Course root aggregates auto source folders; no-source questions shown at root | 本轮完成 | `QuestionBankCourseView` |
| Source page: source folders, nested user folders, no-folder questions, breadcrumb | 本轮完成 | `QuestionBankSourceView`, `QuestionBankFolderView` |
| Nested user folder create / rename / delete / move | 本轮完成 | `QuestionFolderEditorView`, `QuestionFolderMoveSheet`, `QuestionBankFolderView` |
| Move question to folder | 本轮完成 | `QuestionMoveSheet`, `QuestionDetailView` |
| Recursive folder counts | 本轮完成 | `QuestionBankSourceView`, `QuestionBankFolderView` |
| Search title/stem/source/tags/course; filters type/classic/difficulty/source/tag/status | 本轮完成 | `QuestionFilterSheet`, `StudyQuestionFilter` |
| Sort created/title/classic/difficulty/reviewIndex/score/source/attempts/accuracy/lastAttempt, asc/desc | 本轮完成 | `QuestionBrowserControls`, `StudyQuizSessionFactory.sortQuestions` |
| Clear search/filter | 本轮完成 | `QuestionBrowserControls`, `QuestionFilterSheet` |
| Search hides folder grid and breadcrumb, restores level when cleared | 本轮完成 | `QuestionBankCourseView`, `QuestionBankSourceView`, `QuestionBankFolderView` |
| Batch modify all or one course; course/classic/difficulty (clearable)/source/tags; only changed fields | 本轮完成 | `QuestionBatchEditView` |
| Question detail: answer, analysis, source/course/tags/metadata, stats, linked mistakes/records | 本轮完成 | `QuestionDetailView` |
| Question detail: answer source/confidence/review note and full flashcard detail links | 本轮完成 | `QuestionDetailView`, `MagicCardDetailView` |
| Question editor: score and flashcard references | 本轮完成 | `QuestionEditorView` |
| Favorite / pin / needsReview / delete | 本轮完成 | `QuestionDetailView`, list editing |
| AI import retained and lands in the same course/source view | 已有 | `QuestionBankHomeView`, `StudyAIImportView` |
| Question/mistake AI prompt: forced source (`sourceOverride`) and saved prompt settings compatibility | 本轮完成 | `StudyAIPromptBuilder`, `StudyQuizPromptSettings`, `StudyAIImportView` |
| Root recent self-tests, recent added (4+), in-progress session resume | 本轮完成 | `QuestionBankRootView.selfTestContent` |
| Root statistics tiles (题库/收藏/错题/自测) | 本轮完成 | `QuestionBankRootView.selfTestContent` |

## Self-test setup and session

| Feature | iOS status | Where |
| --- | --- | --- |
| Root/course/source self-test opens setup instead of starting immediately | 本轮完成 | `QuizSetupView` |
| Locked course/source when opened from that level | 本轮完成 | course/source/folder toolbars |
| Scope: all or multi-select courses; sources; types; classic levels; difficulty range; review index; answer status; tags | 本轮完成 | `QuizSetupView` |
| Count 1–300 with 10/20/50/全部; order random/created/classic/difficulty; option shuffle; time limit; grading mode; auto mistakes | 本轮完成 | `QuizSetupView`, `StudyQuizConfig` |
| Live available count, default title preview, validation errors | 本轮完成 | `QuizSetupView` |
| Create in-progress record with defaultTitle, question order, option order, config, startedAt | 本轮完成 | `StudyQuizSessionFactory.createRecord` |
| Resume / pause / answer card / skip / 不会 / self-assessed reference / timer / timeout | 本轮完成 | `QuizSessionView` |
| Immediate vs after-grading behavior | 本轮完成 | `QuizSessionView`, `StudyQuizEvaluator` |
| Save per-question result and timing to detailJSON | 本轮完成 | `QuizSessionView.saveProgress` |
| End confirmation with unanswered count; abandoned status | 本轮完成 | `QuizSessionView` |
| Settlement: title edit, accuracy, total/judged/unanswered/time, per-question detail | 本轮完成 | `QuizSettlementView` |
| Retry wrong + unanswered as new self-test; parent/retry metadata | 本轮完成 | `QuizSessionView.retryWrong` |
| Replay in original question order; replayOf metadata | 本轮完成 | `QuizSessionView.replaySession` |
| Add only wrong items to mistake book | 本轮完成 | `QuizSettlementView.addWrongToMistakes`, `StudyMistakeRecorder.manualAdd` |
| Auto add wrong/unanswered per switch | 本轮完成 | `QuizSessionView.finish`, `StudyMistakeRecorder` |
| Mistake-review session uses same session/settlement UI; no 加入错题本 button | 本轮完成 | `QuizSessionView`, `QuizSettlementView` |

## Mistake book

| Feature | iOS status | Where |
| --- | --- | --- |
| Stats: pending/mastered/cumulative wrong/review count | 本轮完成 | `MistakeBookContent.summaryCard` |
| Start review with range/sort/count/time/shuffle | 本轮完成 | `MistakeReviewSetupView` |
| Review session kind `mistake-review` + 错题本重练 label | 本轮完成 | `MistakeReviewSetupView`, `StudyQuizLabel` |
| Result writeback (correct/streak/mastered or wrong/pending) | 本轮完成 | `StudyMistakeRecorder.mode.mistakeReview` |
| Practice one question from detail | 本轮完成 | `MistakeDetailView.startPractice` |
| Add from question bank: unadded only, search, multi-select, no wrong-count increase | 本轮完成 | `MistakeAddFromBankView` |
| AI mistake import, PDF paper builder, local editor retained | 已有 | Mistake book toolbar / content |
| Recent mistake reviews (up to 4, latest `updatedAt` first) | 本轮完成 | `MistakeBookContent.recentReviewSection` |
| In-progress mistake review resume banner | 本轮完成 | `MistakeBookContent.resumeCard` |
| Course mistake tiles (count/due/teacher/color) | 本轮完成 | `MistakeBookContent.courseSection` |
| Mistake course view: search, sort, type/status/addedBy/classic/difficulty/source/tag filters, source groups | 本轮完成 | `MistakeCourseView`, `MistakeFilterSheet` |
| Mistake course view add-from-bank and course-locked review | 本轮完成 | `MistakeCourseView`, `MistakeReviewSetupView`, `MistakeAddFromBankView` |
| Add from bank: search, multi-select, select-all current results, course lock, no wrong count | 本轮完成 | `MistakeAddFromBankView` |
| Mistake detail: latest wrong attempt, archive chips/facts, editable note, source records, mark mastered/restore due, linked question detail/edit, remove-from-book wording | 本轮完成 | `MistakeDetailView` |
| Mistake root review count = completed mistake-review sessions | 本轮完成 | `MistakeBookContent.completedReviewSessions` |
| Legacy `from-question-bank` mistake source is normalized to manual and still matches the manual filter | 本轮完成 | `StudyBuddyDataRepair`, `MistakeReviewLabels`, `MistakeReviewFilter` |
| Course mistake filter | 本轮完成 | course tiles + course view filters |
| Recent mistakes sorted by `lastWrongAt` (fallback `createdAt`) | 本轮完成 | `MistakeBookContent.filtered` |

## Sync (protocol remains v2)

| Feature | iOS status | Desktop follow-up |
| --- | --- | --- |
| `StudySyncQuizRecordDTO` optional title/defaultTitle/retryKind/parentSessionID/replayOf/statusRaw/elapsedMs/endReasonRaw/updatedAt | 本轮完成 | persist and return these optional fields |
| Missing new fields do not clear local title/retry metadata | 本轮完成 | old desktop remains compatible |
| `StudySyncQuestionDTO.folderID` optional | 本轮完成 | persist/return folderID |
| `StudySyncSnapshotDTO.questionFolders` optional + payload collection | 本轮完成 | persist folder tree; do not delete folders when absent |
| New mistake parity fields synced as optional DTO fields | 本轮完成 | persist/return questionID, wrongCount, masteredAt, lastWrongAt, lastCorrectAt, correctStreak, sourceSessionIDs, note |
| Existing four collections and `/v2` endpoints untouched | 本轮完成 | protocol still 2 |

### Desktop follow-up sample

```json
{
  "testSessions": [{
    "id": "session-id",
    "kindRaw": "self-test",
    "title": "2024 期末 · 错题重练",
    "defaultTitle": "2024 期末 · 错题重练",
    "retryKindRaw": "wrong",
    "parentSessionID": "parent-id",
    "replayOf": null,
    "statusRaw": "completed",
    "elapsedMs": 60000,
    "endReasonRaw": "completed",
    "updatedAt": "2026-12-22T08:00:00.000Z"
  }],
  "questions": [{
    "id": "question-id",
    "folderID": "folder-id"
  }],
  "questionFolders": [{
    "id": "folder-id",
    "courseName": "高等数学",
    "source": "2024 期末",
    "parentID": null,
    "name": "第一章",
    "createdAt": "2026-12-22T08:00:00.000Z",
    "updatedAt": "2026-12-22T08:00:00.000Z"
  }]
}
```

## Verification and known gaps

| Item | Status |
| --- | --- |
| Swift syntax parse (tree-sitter) of all app Swift files | 通过；仅两个既有未修改文件报旧有语法节点错误 |
| Xcode project regeneration/check | 通过 |
| Desktop reference was not modified | 符合约束 |
| Xcode build / simulator test | 未在本 Windows 环境执行 |
| New UI test `testStudybuddyParityFlow` | 已加入；未在 Xcode 中执行 |
| Pure logic unit-test target | 缺失；当前工程只有 `LumenUITests` |
| Question rich-text editor / rendered HTML | 既有能力限制，本轮未扩展（纯文本编辑与展示） |
| Question attachments (PDF/DOCX/Markdown) | 既有能力限制，本轮未扩展 |
| Question images/attachments in AI question packs | 既有能力限制，本轮未扩展 |
| Fill-in questions with multiple blanks (each blank has its own accepted answers) | 剩余结构差异：iOS 的 `StudyQuestion.blanks` / `StudyQuizItem` 目前按单空多选答案处理，AI 导入和编辑会合并多空；本轮 AI 导入已增加多空提示，但不改模型结构 |
| Review index decimal precision/range (desktop accepts numeric values with 0.1 step and sync sends numeric values) | 剩余结构差异：iOS 本地仍使用 `Int`，本轮不改 SwiftData 属性类型；同步层已改为接收数值并按四舍五入落库，避免整批同步因小数值解码失败 |
| Mistake course fallback filters for old mistakes without a linked question | 部分；type/status/addedBy 可用，classic/difficulty/source/tag 需要关联题库题目 |
| Pre-parity iOS settlement-added mistakes stored as `addedByRaw = "self-test"` | 数据迁移限制：无法可靠区分“自测自动收录”和“结算页手动加入”，旧记录继续显示为“自测自动”；新记录按桌面端写入 `settlement` |
