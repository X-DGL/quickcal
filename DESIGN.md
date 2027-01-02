# 设计说明与 AI 使用披露

## 1. 目标与边界

**一句话目标**：用一句中文口语写日程，把它变成结构化的时间 + 重复规则（RRULE）+ 可直接导入手机日历的 `.ics`；同时能反向读取 `.ics`、展开重复规则做议程视图。

> 定位是经过一次全量查重后调整的：`docs/查重报告.md` 记录 mooncakes 注册表 4,795 个模块中已有 `moon-ical` 等 8 个 ICS/RRULE 实现、以及 `zhdate` 中文日期解析，但**「中文口语（含重复词）→ 日程 → .ics」这段没人做**。因此本项目的申报重心在 `quick.mbt`，ICS/RRULE 层是支撑它与差异化的基础。

**为什么是 v0.1 这些功能**

| 做 | 理由 |
|---|---|
| 中文口语解析（重复前缀 + 日期前缀 + 时段时刻 + 标题切分） | 差异化核心：用户只写「每周一 9:00 健身」，不写 RRULE / VEVENT 文本 |
| VEVENT + RRULE(DAILY/WEEKLY/MONTHLY/YEARLY) | 口语里的「每天/每周X/每月N号/每年N月N日」映射到标准 RRULE，覆盖日常日程 95% 的写法 |
| COUNT / UNTIL / INTERVAL / BYDAY / BYMONTHDAY | RFC 5545 里最常用且语义明确的限制项；都能用日期算术严格测试 |
| VALARM/TRIGGER 相对时长 | 「提前 15 分钟」「提前 1 天」是日程里最需要被读取的提醒信息 |
| DURATION | 很多客户端（如 Google Calendar 导出的部分事件）用 DTSTART + DURATION 而不是 DTEND；与 TRIGGER 共用同一套 ISO 8601 时长解析 |
| 入口校验 BEGIN:VCALENDAR | 坏输入明确报错，而不是静默返回 0 个事件导致调用方误以为「日历是空的」 |
| 解析 → 模型 → 序列化 往返 | 往返一致是最便宜的正确性证据，也方便调用方修改后写回 |
| 错误返回 `Result[T, String]` | 库不应该因为一条坏数据 panic；错误要能定位到具体字段和原因 |

**刻意不做**

- VTIMEZONE 展开、夏令时：需要 IANA 时区库；v0.1 明确把 `TZID` 当墙钟时间，不假装支持。
- `RECURRENCE-ID` 改期实例、`RDATE` 追加实例：会让「某一天有哪些日程」的语义复杂一个量级，留给后续版本（`EXDATE` 例外日期已在 0.1.7 支持）。
- `BYSETPOS`、`BYHOUR`/`BYMINUTE`、`BYYEARDAY`/`BYWEEKNO`：低频且语义与展开实现容易出错，宁可不支持并明确报错（`MONTHLY` 的 `BYDAY` 带序号 `2TU`/`-1FR` 与 `BYMONTHDAY`∩`BYDAY` 已在 0.1.4 支持）。
- VTODO / VJOURNAL / VFREEBUSY。

## 2. 模块划分

```
date.mbt   —— 不依赖任何包：Date、闰年、days_from_civil / civil_from_days、星期、解析格式化
festival.mbt —— 依赖 date：农历年份数据表（1900–2099）、solar_to_lunar / lunar_to_solar、阳历/阴历节日表与查询
util.mbt   —— 私有字符串工具（split / trim / 整数解析）
rrule.mbt  —— 依赖 date：Freq / Rrule / parse / to_value / expand
ics.mbt    —— 依赖 date + rrule + util + core/env：解折折行、转义、内容行、Time/Event/Calendar、parse_ics / to_ics
quick.mbt  —— 依赖 date + rrule + ics：中文口语 parse_quick_add → QuickEvent → to_rrule / to_event / quick_to_ics
cmd/main   —— 依赖库 + core/env + x/fs：quickcal CLI（quick / check / events / agenda / version）
```

依赖是单向的：`date ← rrule ← ics ← quick ← cmd`。核心逻辑（date / rrule / ics）不发 IO、不读系统时间（唯一例外是序列化时用 `@env.now()` 生成 `DTSTAMP`，且不影响解析结果）。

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
13. **中文口语语法固定为前缀顺序**：`[重复前缀] [日期前缀] ……标题（时间可出现在任意位置）`。不做整句 NLP，因为定时任务/记日程的句子 90% 是这个形状；固定语法让解析结果可预测、测试可枚举。
14. **重复前缀直接锚定到「今天或之后第一次满足条件的那天」**：`每月15号` 在 12-26 输入 → 2026-12-26 已过，锚到 2027-01-15；`每周一` → 下一个周一；`每年10月1日` → 明年。这样 `to_rrule()` 只需把锚定日写进 `DTSTART`，展开结果永远在未来，CLI 无需再过滤历史。
15. **非法片段不猜、不报错**：`2月30日 开会`、`25点 加班` 不满足合法性时**不消费**该片段，整句退化为标题、默认今天全天。记日程场景里「宁可当普通待办，也不能悄悄改时间」；与 `zhdate` 的严格报错策略相反，是产品取向的差异。
16. **闰日顺延**：`2月29日` 在非闰年输入时向后找最近闰年（最多 8 年），而不是报错或落到 2 月 28 日。
17. **标题切分**：去掉日期/时间片段后，折叠连续空白、去掉首尾标点（`，、：；-—` 等）；空标题兜底「新日程」。中文没有词边界，**不做分词**——把剩下的都当标题，这对「开会」「项目评审」这类标题最稳。
18. **中文数字与阿拉伯数字等价**：`三点半`、`每月十五号`、`每年十月一日` 与 `3点半`、`每月15号`、`每年10月1日` 解析结果一致，可混用；覆盖「〇零一…九」「两」及大写「壹…玖」，以及「十 / 十几 / 几十 / 几十几」。在原有 `q_digits` 旁加一个仅 0..99 的中文数字词法 `q_cn_number`，统一入口 `q_number` 优先走阿拉伯数字、失败再试中文，因此不改变任何既有输入的行为；不做「三十五号」之外的更大数值（日程里月/日/时/分都不会超过 99）。
19. **时间区间与时长**：区间分隔符支持 `到/至/-/~/～/—/－`；第二段没写时段时沿用前段时段（`下午3点到5点` → 17:00 结束），若沿用后仍不晚于开始时间则按次日原小时（`晚上11点到1点` → 次日 01:00，2 小时）。没写区间时可带时长后缀 `2小时`、`1个半小时`、`40分钟`、`半小时`、`1小时30分钟`，未指定时定时日程仍默认 60 分钟。`N天` 只用于「提前N天」提醒，不作为事件时长——否则坏日期 `2月30日` 里的「30日」会被误吞成 30 天。
20. **每 N 间隔**：`每N天/周/个月/年`（`每隔` 同义，数字可中文）映射到 RRULE 的 `INTERVAL`；`每两周 周一` 锚定下一个周一并写 `BYDAY`，`每3个月 15号` 锚定下一个 15 号并写 `BYMONTHDAY`，没写具体日号时锚定今天。间隔限制在 1..99。
21. **偏移日期**：`N天后/周后/个月后/年后` 直接对今天做偏移，按月加减在目标月没有该日时收敛到月末（1 月 31 日 + 1 个月 → 2 月 28/29 日）；`下个月N号` 从下个月开始找第一个有该日号的月份；`月底/本月底/下个月底` 取对应月份最后一天。
22. **提前提醒**：`提前N分钟/小时/天/半小时[提醒]` 可出现在句首或句尾，扫描顺序在日期、时间之前，先剥离再解析其余内容，避免「提前15分钟」里的「15分钟」被当成事件时长；`to_event()` 写入 `alarm_minutes`，导出 `.ics` 时生成 `VALARM`/`TRIGGER`。
23. **CLI `--out <file>`**：把一句话生成的 `.ics` 直接写文件（`@fs.write_string_to_file`），省掉手动重定向；`quick` 的输出在有区间/时长/提醒时多显示「时长」「提醒」两行。
24. **RRULE 展开按窗口跳跃**：查询 `[from, to]` 远离 DTSTART 时不再从起始日逐项推演。DAILY 直接算首个 `>= from` 的迭代下标 `ceil((from-start)/interval)`；WEEKLY 按「该周最晚候选 `>= from`」算出周序号；MONTHLY/YEARLY 在无 COUNT 时直接跳到 `from` 所在月/年。被跳过的发生仍按算术补齐 COUNT（第 0 周/月里早于 DTSTART 的候选不计入），`UNTIL < from` 直接返回空。`steps` 上限仍按原绝对序号截断，语义与逐项推演一致（新增等价性测试覆盖 COUNT/UNTIL/INTERVAL/BYDAY/跨年）。
25. **字符串工具零拷贝快速路径**：`trim_ascii` 定位首尾非空白后直接切片（无需裁剪返回原串）；`upper_ascii` 无小写字母时返回原串；`fold_line` 先用 UTF-16 码元估算 UTF-8 字节数（代理对按 4 字节、跳过低代理），整行 ≤75 字节原样返回；`escape_text` / `unescape_text` 无特殊字符时原样返回。语义与慢路径完全一致（含 emoji 折行往返测试）。
26. **`unfold_lines` 按 UTF-16 码元下标切片**：未折行的普通行直接 `text[start:end].to_owned()` 复制一次，只有折行（CRLF+空格/Tab 续行）才进 `StringBuilder` 拼接；替代原先「整段转字符数组 + 逐字符写缓冲」。
27. **`parse_content_line` 在 `StringView` 上扫描**：引号内 `;`/`:` 的规则不变，但 name/value/参数键值直接从原行切片（小写才转大写），不再转 `Array[Char]`、不再为每段建 `StringBuilder`；`parse_time_value` 按码元下标直读并接受小写 `t`/`z`。
28. **`parse_ics` 不整行大写 + 序列化直写缓冲**：逐行用 `equal_ignore_ascii_case` 识别 `BEGIN/END` 标记，省掉每行一份大写副本；`format_time` / `utc_stamp_from_ms` 用 `write_pad2` 直接写 `StringBuilder`，消除多次 `pad2`/`+` 拼接临时串。
29. **第二轮热路径收敛**：`Calendar::to_ics` 改为单个预分配容量的 `StringBuilder` + `emit_kv` / `emit_time_line`（短行直接写前缀与值、不拼接不折行；时间值直接写日期/时间数字；仅整行可能超 75 字节时才走 `fold_line` 慢路径，`TRIGGER` 固定行直接写）；`build_event` 一次遍历归类 8 个关心属性（同名取第一个）；`escape_text` / `unescape_text` 需要转义/反转义时也按码元下标分段写原串切片（保留 emoji 代理对）；`parse_duration_minutes` / `parse_trigger_minutes` 改为在裁剪串上按码元大小写无关扫描，不再复制大写串与字符数组；`Calendar::to_ics` 按事件数预分配容量减少扩容拷贝。
30. **CLI `check` / `version`**：`check <file.ics>` 复用 `parse_ics` 校验文件并打印日程总数、重复 / 带提醒 / 全天统计与 PRODID，解析失败退出码 1；`version` / `--version` / `-V` 与帮助头部共用 `quickcal_version()` 单一版本来源（与 `moon.mod` 同步）；`help` 文本同步列出全部子命令。
31. **MONTHLY `BYDAY`（含序号）与中文序数重复**：`Rrule` 增加 `byday_nth : Array[(Int32, Int32)]`（序号 ±1..±5, 星期 0..6）。解析 `BYDAY=2TU` / `-1FR` / `+1FR` / 小写（`parse_byday_item`），非 `MONTHLY` 带序号明确报错（`BYDAY 带序号目前仅支持 FREQ=MONTHLY`）。`MONTHLY` 展开支持：普通 `BYDAY`（当月所有匹配星期）、带序号 `BYDAY`（当月第 N 个 / 倒数第 N 个，该月无此序号则跳过，`month_nth_weekday` 计算）、`BYMONTHDAY` 与 `BYDAY` 取交集，当月候选日号排序去重（`sort_dedupe_ints`）后沿用原有 COUNT / UNTIL / 窗口逻辑。中文口语新增 `每月第N个周X` / `每月最后一个周X` / `每N个月第N个周X` / `每N个月最后一个周X`（`q_try_monthly_nth` 先于普通重复前缀解析），锚定今天或之后首次符合日期；`QuickEvent` 增加 `monthly_ord` / `monthly_weekday`，`to_rrule` 输出 `FREQ=MONTHLY;BYDAY=2TU` / `-1FR` / `INTERVAL=2;BYDAY=1MO` 等。
32. **农历换算与节日**：新增 `festival.mbt`，内置 1900–2099 共 200 个农历年的压缩年份表（每年一个 Int32：bit 0..3 闰月月份、bit 4..15 十二个月大小月、bit 16 闰月大小），提供 `solar_to_lunar` / `lunar_to_solar`（含闰月与合法性校验，公历范围 1900-01-31 至 2100-02-08）。年份数据参考 MIT 许可的 LunarCalendar 年份表，并逐日对照香港天文台公农历对照表校验，修正 2057 / 2089 / 2097 三个临界年（各交换相邻两个月的大小月，年总天数不变），全部 73,058 天与对照表 0 差异。节日表分两类：阳历固定日期 14 个（元旦、情人节、妇女节、植树节、愚人节、劳动节、青年节、儿童节、建党节、建军节、教师节、国庆节、平安夜、圣诞节）与阴历 9 个固定日期（春节、元宵节、龙抬头、端午节、七夕节、中秋节、重阳节、腊八节、小年）+ 除夕（腊月最后一天，按实际月长计算）；提供 45 条别名（`中秋`/`端午`/`国庆`/`五一`/`过年`/`年三十` 等）、`match_festival_prefix` 最长前缀匹配、`festivals_on` / `festival_label` / `festival_next` / `festivals_in_year`。口语解析在 `q_parse_date` 开头尝试节日前缀，锚定今天或之后下一次节日；`quick` 输出显示「节日: …」，`agenda` 日期标题追加「· 节日」，新增 `quickcal festival [YYYY]` 列出全年节日。农历节日只按非闰月计算；二十四节气（清明/冬至等）未支持。
33. **CLI 界面打磨与项目自查**：统一重复文案（`INTERVAL>1` 显示「每 N 天/周/个月/年」，修正原「每月·每 2 次」）；提醒 0 分钟显示「准时」；`festival` 按中文显示宽度对齐并给出阳历/阴历分类计数；`agenda` 在日期标题标注节日并在末尾汇总区间内全部节日（即使当天无日程）；帮助文本补充默认值、农历范围与退出码说明；`q_try_festival` 增加首字集合快速过滤避免普通句子构造字符串。自查另补 3 个测试（常用日期前缀与四类 RRULE、RRULE 解析错误/宽容/边界、农历范围边界），测试 43→46 个 / 断言 397→438，`moon coverage analyze -p X-DGL/quickcal` 未覆盖行 124→100；25 项 CLI 冒烟全部通过，详见 `docs/自查报告.md`。
34. **YEARLY `BYMONTH`/`BYDAY` 与 `EXDATE` 例外日期**：`Rrule` 增加 `bymonth : Array[Int32]`（1..12），解析 `BYMONTH` 逗号列表（去重排序，非法值报错），当前限制为 `YEARLY`/`MONTHLY`（其他频率报「BYMONTH 目前仅支持 FREQ=YEARLY / MONTHLY」），`to_value` 在 UNTIL 之后、BYDAY 之前输出；`byday_nth` 的允许频率放宽到 `MONTHLY`/`YEARLY`。抽出 `month_candidates(y, m, start_day, bymonthday, byday, byday_nth)` 统一月内候选（BYMONTHDAY 与 BYDAY 交集 / 普通 BYDAY / 带序号 BYDAY / 默认 DTSTART 日号），`MONTHLY` 与带 `BYMONTH` 的 `YEARLY` 共用，`MONTHLY` 支持 `BYMONTH` 过滤月份；`YEARLY` 在无 `BYMONTH`、无 `BYMONTHDAY` 而只有 `BYDAY` 时按「年内所有匹配星期 / 年内第 N 个或倒数第 N 个星期几」展开（`year_byday_dates`），其余 `YEARLY` 按 `BYMONTH`（缺省 DTSTART 月份）逐月取候选，同年跨月日期排序去重后沿用 COUNT/UNTIL/窗口逻辑，年份跳跃优化保留。`Event` 增加 `exdates : Array[Date]`：`build_event` 在单次遍历中收集 `EXDATE`（可多行、逗号多值，DATE/DATE-TIME 均取日期部分并去重，非法值报 `EXDATE: ...`）；`dates_between` 过滤掉例外日期（对重复与单次日程都生效）；`to_ics` 在 RRULE 之后输出 `EXDATE:YYYYMMDD,YYYYMMDD`（走 `emit_kv` 自动折行），支持往返。中文口语未新增语法（`BYMONTH`/`EXDATE` 主要服务 `.ics` 互操作）。

## 4. AI 使用披露

本项目按赛事章程允许的方式使用 AI 工具（WorkBuddy / DeepSeek 系列模型）辅助，作者对目标、范围、质量与最终代码负责。

| 环节 | AI 参与 | 作者把关方式 |
|---|---|---|
| 选题与范围裁剪 | AI 调研往期项目与 mooncakes 生态后给出候选与边界建议 | 作者确认「只做 ICS + RRULE，不做时区」的边界 |
| 代码编写 | AI 生成 date/rrule/ics/util 初版 | 编译通过、18 个测试全过、`moon check --deny-warn` 零告警、逐段审阅算法（COUNT 语义、闰年、折行字节数） |
| 测试编写 | AI 依据 JS 原型 `schedule/core.js` 的 45 个测试改写为 MoonBit 快照测试 | 运行核对；对 3 处失败逐一断定是预期值写错还是实现错误（to_days 基准值、Option 打印、TRIGGER 垃圾输入），修正后 18/18 |
| 文档 | AI 起草 README / DESIGN / 查重报告 | 作者校对命令输出、截图可复现 |
| 查重与定位调整 | AI 扫描 `~/.moon/registry/index` 全量 4,802 个模块索引，发现 `moon-ical` 等 8 个 ICS/RRULE 实现与 `zhdate`，原定位重叠 | 作者确认把项目重心改为「中文口语 → 日程 → .ics」，旧 `ical` 专注点降级为基础层；全过程写入 `docs/查重报告.md` |
| 后续功能完善 | AI 按路线图补充中文数字、时间区间与时长、每 N 间隔、偏移日期、提前提醒与 CLI `--out`，并同步测试与文档 | 逐项运行 `moon test`（三后端 34/34）、`moon check --deny-warn`、`moon fmt` 与 CLI 实测，核对 README/DESIGN/验收表的数字一致 |
| 性能优化 | AI 分析热路径并实现 RRULE 窗口跳跃、字符串零拷贝快速路径、`StringView` 解析、减少序列化临时字符串，新增 `moon bench` 基准 | 对比优化前后基准（`docs/bench.txt`），补等价性/边界测试，三后端测试 36/36（现为 48/48）与 `moon check --deny-warn` 通过 |
| 农历与节日 | AI 实现农历年份表解码、公农历换算与阳历/阴历节日表，接入口语解析与 CLI | 以独立农历库与香港天文台对照表交叉校验（73,058 天 0 差异）；新增 3 个农历/节日测试与口语节日测试；三后端 48/48 通过 |

**AI 没有做的事**：没有从网上下载或复制第三方 iCalendar 实现；没有引入除 `moonbitlang/core`、`moonbitlang/x/fs`（仅 CLI 读文件）以外的依赖。API 参考自 RFC 5545 文档。

## 5. 验证记录（2026-12-26 ~ 31，本机 Windows + moon 0.1.20261218 / core 1.0.0-rc3）

```
$ moon test
Total tests: 48, passed: 48, failed: 0.（48 个测试 / 466 处断言）

$ moon test --target wasm-gc / --target js
各 48 passed, 0 failed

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

$ moon run --target wasm-gc cmd/main -- check sample/birthday-week.ics
检查通过: sample/birthday-week.ics
日程: 5（重复 4，带提醒 2，全天 3）
PRODID: -//X-DGL//quickcal sample//CN

$ moon bench --release --target wasm-gc
daily 2000 -> 2026 全年            3.45 µs ± 116.66 ns   （优化前 10.03 µs）
weekly MWF 2010 -> 2026-12     199.29 ns ±   5.53 ns   （优化前 3.03 µs）
monthly 15th 1990 -> 2026      259.65 ns ±   3.36 ns   （优化前 3.83 µs）
yearly 1990 -> 2026-12          35.12 ns ±   2.84 ns   （优化前 307.54 ns）
daily COUNT=100000 far window    3.45 µs ±  17.63 ns   （优化前 11.88 µs）
parse 500 events     1.76 ms ±  56.29 µs   （优化前 18.79 ms）
to_ics 500 events    3.05 ms ±  54.36 µs   （优化前 23.95 ms）
quick 1000 句    934.48 µs ±  23.65 µs

$ MOONCAKE_ALLOW_DIRECT=1 mooncake publish --dry-run
validating packaged zip: _build/publish/X-DGL-quickcal-0.1.7.zip
running moon check on extracted package ... Check passed
Server status: 202 Accepted

$ MOONCAKE_ALLOW_DIRECT=1 mooncake publish
Server status: 200 OK
→ https://mooncakes.io/docs/X-DGL/quickcal （X-DGL/quickcal@0.1.7，moon add 实测可拉取）
```

> 注：本机 `moon package` / `moon publish` 因 moon 调子进程 mooncake 时的管道问题报 `os error 231`，改用等价的 `MOONCAKE_ALLOW_DIRECT=1 mooncake publish` 完成发布。

## 6. 已知限制与路线图

- 0.2：`RECURRENCE-ID` 改期实例、`RDATE` 追加实例、多 VALARM、`过几天` 这类模糊偏移、二十四节气（清明/冬至等，需天文节气计算）（中文数字、偏移日期、区间、时长、每 N 间隔、提前提醒、`MONTHLY`/`YEARLY` 的 `BYDAY` 序号、`BYMONTH`、`EXDATE`、农历换算与固定节日已于 0.1 补齐）
- 0.3：`VTIMEZONE` + IANA 时区数据（或独立 `tz` 包）
- 0.4：`VTODO`、自由忙闲查询、`ical check` 校验子命令
- 性能：RRULE 窗口跳跃、解析/序列化热路径优化已于 0.1.1–0.1.3 完成（基准见 `docs/bench.txt`）；下一步可做万级 VEVENT 的按天索引与增量解析
