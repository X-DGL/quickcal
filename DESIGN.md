# 设计说明与 AI 使用披露

## 1. 目标与边界

**一句话目标**：把 `.ics` 文件读成结构化日程，并把重复规则展开成具体日期；需要时再把日程写回合法的 `.ics`。

**为什么是 v0.1 这些功能**

| 做 | 理由 |
|---|---|
| VEVENT + RRULE(DAILY/WEEKLY/MONTHLY/YEARLY) | 覆盖日常日程 95% 的写法：每天吃药、每周健身、每月交租、每年生日 |
| COUNT / UNTIL / INTERVAL / BYDAY / BYMONTHDAY | RFC 5545 里最常用且语义明确的限制项；都能用日期算术严格测试 |
| VALARM/TRIGGER 相对时长 | 「提前 15 分钟」「提前 1 天」是日程里最需要被读取的提醒信息 |
| DURATION | 很多客户端（如 Google Calendar 导出的部分事件）用 DTSTART + DURATION 而不是 DTEND；与 TRIGGER 共用同一套 ISO 8601 时长解析 |
| 入口校验 BEGIN:VCALENDAR | 坏输入明确报错，而不是静默返回 0 个事件导致调用方误以为「日历是空的」 |
| 解析 → 模型 → 序列化 往返 | 往返一致是最便宜的正确性证据，也方便调用方修改后写回 |
| 错误返回 `Result[T, String]` | 库不应该因为一条坏数据 panic；错误要能定位到具体字段和原因 |

**刻意不做**

- VTIMEZONE 展开、夏令时：需要 IANA 时区库；v0.1 明确把 `TZID` 当墙钟时间，不假装支持。
- `RECURRENCE-ID` 改期实例、`RDATE`/`EXDATE`：会让「某一天有哪些日程」的语义复杂一个量级，留给 0.2。
- `BYDAY=2TU`、`BYSETPOS`：低频且容易实现错，宁可不支持并明确报错。
- VTODO / VJOURNAL / VFREEBUSY。

## 2. 模块划分

```
date.mbt   —— 不依赖任何包：Date、闰年、days_from_civil / civil_from_days、星期、解析格式化
util.mbt   —— 私有字符串工具（split / trim / 整数解析）
rrule.mbt  —— 依赖 date：Freq / Rrule / parse / to_value / expand
ics.mbt    —— 依赖 date + rrule + util + core/env：解折折行、转义、内容行、Time/Event/Calendar、parse_ics / to_ics
cmd/main   —— 依赖库 + core/env + x/fs：命令行
```

依赖是单向的：`date ← rrule ← ics ← cmd`。核心逻辑（date / rrule / ics）不发 IO、不读系统时间（唯一例外是序列化时用 `@env.now()` 生成 `DTSTAMP`，且不影响解析结果）。

## 3. 关键设计决策

1. **日期用 (year, month, day) 三个 Int，不用 Unix 时间戳。**
   日程的「12 月 26 日」是日历概念，不是时间点；转时间戳会引入时区歧义和夏令时坑。
2. **to_days 用 Howard Hinnant 的 civil 算法**，对 1970 前后所有年份成立，避免手写月份表在闰年上出错；测试里用 60 年逐日往返（21915 天）验证。
3. **星期编号沿用 0=周日 … 6=周六**（与 `Date::weekday` 一致，`% 7` 直接得 0）；RRULE 的周起点按 `WKST=MO` 处理，把 BYDAY 映射成「周一=0 … 周日=6」再排序。
4. **COUNT 从 DTSTART 起算**，即使窗口 `from` 晚于 DTSTART，前面的发生也占计数——这是 RFC 的语义，也是实现里最容易偷懒错的地方（有专门测试）。
5. **MONTHLY/YEARLY 遇到不存在的日号直接跳过**（1 月 31 日 → 3 月 31 日 → 5 月 31 日；2 月 29 日只在闰年发生），不做「向月末收敛」，与 RFC 的「无效日期忽略」一致。
6. **解析容错分层**：结构错误（缺 DTSTART、非法日期、非法 RRULE）返回 `Err`；未知属性、未知参数、未知 RRULE 关键字（如 `WKST`）宽容忽略；已知但未实现的 RRULE 关键字（`BYMONTH` 等）明确报错，避免静默产生错误结果。
7. **折行按 UTF-8 字节数（≤75）而不是字符数**，中文日程描述不会生成超长物理行；续行以一个空格开头。
8. **CLI 默认 `--from` 取 UTC 今天**，与库的「无时区墙钟」立场一致，避免在文档里暗示库处理了本地时区。
9. **Valarm 多闹钟只取第一个 TRIGGER**，`-1` 表示无提醒；`0` 表示准时或绝对时间触发器。
10. **DURATION 与 VALARM/TRIGGER 共用一个带符号时长解析器** `parse_duration_minutes`（`P[nW][nD][T[nH][nM][nS]]`）；DTEND 优先于 DURATION，全量解析为空（`P`、`PT`）拒绝而不是当成 0。
11. **导出的兜底 UID 用「时间戳 + 事件序号」**，同一秒导出多个无 UID 事件不会互相撞 UID。
12. **`parse_ics` 要求出现 `BEGIN:VCALENDAR`**；只有零散 VEVENT 片段的文本会被拒绝，避免把任意文本解析成「空日历」成功。

## 4. AI 使用披露

本项目按赛事章程允许的方式使用 AI 工具（WorkBuddy / DeepSeek 系列模型）辅助，作者对目标、范围、质量与最终代码负责。

| 环节 | AI 参与 | 作者把关方式 |
|---|---|---|
| 选题与范围裁剪 | AI 调研往期项目与 mooncakes 生态后给出候选与边界建议 | 作者确认「只做 ICS + RRULE，不做时区」的边界 |
| 代码编写 | AI 生成 date/rrule/ics/util 初版 | 编译通过、18 个测试全过、`moon check --deny-warn` 零告警、逐段审阅算法（COUNT 语义、闰年、折行字节数） |
| 测试编写 | AI 依据 JS 原型 `schedule/core.js` 的 45 个测试改写为 MoonBit 快照测试 | 运行核对；对 3 处失败逐一断定是预期值写错还是实现错误（to_days 基准值、Option 打印、TRIGGER 垃圾输入），修正后 18/18 |
| 文档 | AI 起草 README / DESIGN / 查重报告 | 作者校对命令输出、截图可复现 |

**AI 没有做的事**：没有从网上下载或复制第三方 iCalendar 实现；没有引入除 `moonbitlang/core`、`moonbitlang/x/fs`（仅 CLI 读文件）以外的依赖。API 参考自 RFC 5545 文档。

## 5. 验证记录（2026-12-26，本机 Windows + moon 0.1.20261218 / core 1.0.0-rc3）

```
$ moon test
Total tests: 20, passed: 20, failed: 0.

$ moon test --target wasm-gc / --target js
各 20 passed, 0 failed（20 个测试 / 155 处断言）

$ moon check --deny-warn
Finished. moon: ran 6 tasks, now up to date

$ moon fmt && git diff --exit-code
（无差异）

$ moon run --target wasm-gc cmd/main -- agenda sample/birthday-week.ics --from 2026-12-26 --days 10
议程 2026-12-26 → 2027-01-04（5 个日程参与展开）
2026-12-26 周六  19:30-20:30  健身  ↻ 每周
2026-12-28 周一  09:30-10:30  项目周会, 同步进度  ↻ 每周 / 19:30-20:30 健身
2026-12-29 周二  全天 妈妈生日 ↻ 每年
2026-12-30 周三  19:30-20:30 健身
2027-01-01 周五  全天 元旦假期
2027-01-02 周六  19:30-20:30 健身
2027-01-04 周一  项目周会 + 健身
共 9 条发生记录
```

## 6. 已知限制与路线图

- 0.2：`EXDATE` / `RECURRENCE-ID`（改期）、`BYDAY` 序号（`2TU`、`-1FR`）、`BYMONTH`、多 VALARM 全部保留
- 0.3：`VTIMEZONE` + IANA 时区数据（或独立 `tz` 包）
- 0.4：`VTODO`、自由忙闲查询、`ical check` 校验子命令
- 性能：大文件（万级 VEVENT）的一次性解析与按天索引；当前 `dates_between` 每次从 DTSTART 顺序推演，适合个人日历规模
