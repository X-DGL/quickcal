# X-DGL/quickcal

**用一句中文记日程**：输入 `"每周一 9:00 健身"`、`"每月15号 交房租"`、`"明天下午3点 开会"`，得到结构化的**标题 + 日期时间 + 重复规则（RRULE）+ 下一次发生时间**，并可一键输出**能直接导入手机日历的 `.ics`**。

纯 MoonBit 实现，核心库零第三方依赖；附带 `quickcal` 命令行工具和 ICS 议程查看。

[![license](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)
[![tests](https://img.shields.io/badge/moon%20test-48%20passed-brightgreen.svg)](#测试)
[![CI](https://github.com/X-DGL/quickcal/actions/workflows/stable_check.yml/badge.svg)](https://github.com/X-DGL/quickcal/actions/workflows/stable_check.yml)
[![mooncakes](https://img.shields.io/badge/mooncakes.io-X--DGL%2Fquickcal-orange.svg)](https://mooncakes.io/docs/X-DGL/quickcal)

```text
$ moon run --target wasm-gc cmd/main -- quick "每周一 9:00 健身" --today 2026-12-26 --count 3 --ics

输入: 每周一 9:00 健身
标题: 健身
开始: 2026-12-28 周一 09:00（今天=2026-12-26）
重复: 每周（RRULE: FREQ=WEEKLY;BYDAY=MO）
未来 3 次:
  1. 2026-12-28 周一 09:00
  2. 2027-01-04 周一 09:00
  3. 2027-01-11 周一 09:00

BEGIN:VCALENDAR
VERSION:2.0
PRODID:-//X-DGL//quickcal//CN
CALSCALE:GREGORIAN
BEGIN:VEVENT
UID:quickcal-20261225T190434Z-0
DTSTAMP:20261225T190434Z
DTSTART:20261228T090000
DTEND:20261228T100000
SUMMARY:健身
RRULE:FREQ=WEEKLY;BYDAY=MO
END:VEVENT
END:VCALENDAR
```

## 它解决什么问题

手机日历都支持 `.ics`，但让人手写 RFC 5545 文本并不现实；而中文里的日程口语（「明天下午三点」「每周一上午九点」「每月十五号」）也没有现成库能直接变成日历。

`quickcal` 打通这一段：**中文口语 → 结构化日程 → RRULE → VEVENT → `.ics`**，同时还能反向读取 `.ics`、把重复规则展开成具体日期做议程视图。

```
输入中文一句话
      │  quick.mbt   中文口语解析：重复前缀 / 日期前缀 / 时段+时刻 / 标题切分
      ▼
  QuickEvent { title, date, hour, minute, repeat, interval, duration_minutes, alarm_minutes }
      │  to_rrule() / to_event()
      ▼
  Rrule (RFC 5545)  ── expand() ──▶ 未来 N 次发生日期
      │  to_ics()      ▲ parse_ics()
      ▼                │
   可导入手机日历的 .ics  ◀── 读取别人发来的 .ics / 假期表 / 会议邀请
```

## 中文口语都能写什么

| 类别 | 示例 | 解析结果（今天 = 2026-12-26 周六） |
|---|---|---|
| 相对日 | `明天下午3点 开会` | 2026-12-27 15:00，标题「开会」 |
| 复合词 | `今晚8点半 看电影` / `明早7点 晨跑` | 2026-12-26 20:30 / 2026-12-27 07:00 |
| 星期 | `周日 上午10点 打球` / `下周三 下午2点 项目评审` / `下下周一 9:00 复盘` | 2026-12-27 10:00 / 2026-12-30 14:00 / 2027-01-04 09:00 |
| 绝对日期 | `2027-01-03 10:00 年度体检` / `1月1日 元旦放假` | 2027-01-03 10:00 / 2027-01-01 全天 |
| 每天 | `每天 7:30 背单词` | 今天起每天 07:30，`FREQ=DAILY` |
| 每周 | `每周一 9:00 健身` / `每周三 20:00 羽毛球` | 下一个周一起每周 09:00 / 下一个周三起每周 20:00 |
| 每月 | `每月15号 交房租` | 下一个 15 号起每月全天，`FREQ=MONTHLY;BYMONTHDAY=15` |
| 每月第 N 个周 X | `每月第二个周二 10:00 例会` / `每月最后一个周五 17:00 复盘` | 2027-01-12 10:00，`FREQ=MONTHLY;BYDAY=2TU` / 2027-01-29 17:00，`FREQ=MONTHLY;BYDAY=-1FR` |
| 月间隔 + 序号 | `每两个月第一个周一 9:00 双周会` / `每3个月最后一个周五 9:00 结算` | `FREQ=MONTHLY;INTERVAL=2;BYDAY=1MO` / `FREQ=MONTHLY;INTERVAL=3;BYDAY=-1FR` |
| 每年 | `每年10月1日 国庆` | 下一个 10 月 1 日起每年全天，`FREQ=YEARLY` |
| 每 N 间隔 | `每两天 浇花` / `每两周 周一 9:00 健身` / `每3个月 15号 交房租` | `FREQ=DAILY;INTERVAL=2` / `FREQ=WEEKLY;INTERVAL=2;BYDAY=MO` / `FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=15` |
| 偏移日期 | `三天后 交材料` / `两周后 复查` / `下个月15号 交房租` / `月底 交房租` | 2026-12-29 / 2027-01-09 / 2027-01-15 / 2026-12-31 |
| 节日（阴历/阳历） | `春节 10:00 拜年` / `中秋 18:00 团圆饭` / `国庆 10点 看阅兵` | 2027-02-06 10:00 / 2027-09-15 18:00 / 2027-10-01 10:00（锚定下一次该节日） |
| 时间区间 | `明天下午3点到5点 开会` / `9:00-10:30 培训` | 2026-12-27 15:00–17:00（2 小时）/ 09:00–10:30 |
| 时长 | `明天下午3点 开会 2小时` / `跑步 半小时` / `讨论 40分钟` | 结束 17:00 / 时长 30 分钟 / 40 分钟 |
| 提前提醒 | `提前15分钟 明天下午3点 开会` / `提前1天 后天 体检` | 导出 `.ics` 带 `VALARM`（`TRIGGER:-PT15M` / `-P1D`） |
| 只有标题 | `买牛奶` | 今天全天 |
| 中文数字 | `明天下午三点 开会` / `每月十五号 交房租` / `每年十月一日 国庆` | 2026-12-27 15:00 / 2027-01-15 全天、每月 / 2027-10-01 全天、每年 |
| 非法输入不猜 | `2月30日 开会` / `25点 加班` | 不消费非法片段，整句作为标题，今天全天 |

时段规则：`下午/傍晚/晚上 + 1..12` 转 24 小时制；`凌晨/早上/上午 12` 视为 0 点；`中午` 11 点前加 12；裸小时按字面。数字支持阿拉伯数字与中文数字（「三」「十」「十五」「二十三」，含大写「壹贰叁…」和「两」），两者可混用。重复前缀的锚定日期取「今天或之后第一次符合条件的那天」（`每月15号` 在 12-26 会锚到 1 月 15 日），保证展开结果都落在未来。

区间与时长：`3点到5点` 的第二段时间没写时段时会沿用前半段的时段（`下午3点到5点` → 15:00–17:00），跨午夜自动按次日计算（`晚上10点到凌晨1点` → 3 小时）；没写区间时可以带时长（`2小时`、`1个半小时`、`40分钟`、`半小时`），未指定时长时定时日程默认 1 小时。`提前N分钟/小时/天` 会写成 `.ics` 的 `VALARM` 提醒（`--ics`/`--out` 时一并输出），可放在句首或句尾。

序数重复：`每月第二个周二` / `每月第2个周三` / `每月最后一个周五` / `每两个月第一个周一` 会锚定到「今天或之后第一次符合条件的那天」，生成 `FREQ=MONTHLY;BYDAY=2TU` / `2WE` / `-1FR` / `INTERVAL=2;BYDAY=1MO`。序号支持第 1..5 个与「最后」（倒数第 1 个）；该月没有对应序号（如只有 4 个周一时的「第 5 个周一」）会自动跳过。

节日：内置阳历固定节日（元旦、情人节、妇女节、植树节、愚人节、劳动节、青年节、儿童节、建党节、建军节、教师节、国庆节、平安夜、圣诞节）与阴历传统节日（春节、元宵节、龙抬头、端午节、七夕节、中秋节、重阳节、腊八节、小年、除夕），支持常见别名（`中秋`、`端午`、`元宵`、`国庆`、`五一`、`六一`、`过年`、`年三十` 等）。农历换算覆盖 1900–2099（`solar_to_lunar` / `lunar_to_solar`，根据年份数据表逐日校验）；节日名可作为日期前缀锚定下一次出现。`quickcal festival 2026` 列出全年节日，`agenda` 会在日期标题上标注节日（如 `2027-01-01 周五 · 元旦`），`quick` 输出会显示「节日: …」。二十四节气（清明等）暂未支持。

## 与已有 MoonBit 包的关系

选题前对 mooncakes 注册表做了全量扫描（详见 [`docs/查重报告.md`](docs/查重报告.md)）：ICS/RRULE 已有 `moon-ical`、`moonrrule`、`mooncal`、`mooncalguard` 等实现，中文日期解析已有 `zhdate`。**两者之间没有人做**：`zhdate` 只产出日期/时间/区间，不解析重复表达、不切分标题、不生成 `.ics`；`moon-ical` 等只吃 `.ics`，不懂中文口语。本项目定位为这段空白，不宣称「生态首个 ICS 库」。

## 安装

环境要求：MoonBit 工具链 `moon 0.1.20261218`、`moonc >= 1.0.0-rc3`（本仓库在 `moonc v1.0.0-rc3+59b6157b9` 上验证）。

从 [mooncakes.io](https://mooncakes.io/docs/X-DGL/quickcal) 引用：

```bash
moon add X-DGL/quickcal
```

或从仓库源码使用（不需要本机 C 编译器，CLI 用 `wasm-gc` 目标运行）：

```bash
git clone https://github.com/X-DGL/quickcal.git
cd quickcal
moon test --target wasm-gc
moon run --target wasm-gc cmd/main -- quick "明天下午3点 开会" --today 2026-12-26 --ics
```

## 库用法

> 下列示例里的 `@ical` 是包别名（`import { "X-DGL/quickcal" @ical }`），按自己喜好命名即可。

一句话日程：

```moonbit
let today = @ical.parse_iso_date("2026-12-26").unwrap()
let q = @ical.parse_quick_add("每周一 9:00 健身", today)
// q.title = "健身", q.date = 2026-12-28, q.hour = 9, q.minute = 0, q.repeat = Weekly
let ics = @ical.quick_to_ics("每月15号 交房租", today)   // 直接得到单事件 .ics 文本
```

读取 `.ics` 并展开发生时序：

```moonbit
match @ical.parse_ics(ics_text) {
  Ok(cal) =>
    for ev in cal.events {
      let from = @ical.parse_iso_date("2026-12-26").unwrap()
      for d in ev.dates_between(from, from.add_days(30)) {
        println(ev.summary + "  " + d.to_iso())
      }
    }
  Err(e) => println("解析失败: " + e)
}
```

单独使用重复规则：

```moonbit
let rr = @ical.Rrule::parse("FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE,FR;COUNT=8").unwrap()
let start = @ical.parse_iso_date("2026-12-21").unwrap()
let dates = rr.expand(start, start, start.add_days(60))
```

## CLI

```bash
# 一句话 → 日程（+# .ics）
moon run --target wasm-gc cmd/main -- quick "每周一 9:00 健身" --today 2026-12-26 --count 3
moon run --target wasm-gc cmd/main -- quick "明天下午3点 开会" --today 2026-12-26 --ics
moon run --target wasm-gc cmd/main -- quick "明天下午3点到5点 开会 提前15分钟" --today 2026-12-26 --out meeting.ics

# 查看 .ics：校验 / 全部日程 / 按天议程
moon run --target wasm-gc cmd/main -- check sample/birthday-week.ics
moon run --target wasm-gc cmd/main -- events sample/birthday-week.ics
moon run --target wasm-gc cmd/main -- agenda sample/birthday-week.ics --from 2026-12-26 --days 10
moon run --target wasm-gc cmd/main -- festival 2026
moon run --target wasm-gc cmd/main -- version
```

| 命令 | 说明 |
|---|---|
| `quickcal quick <一句话> [--today YYYY-MM-DD] [--count N] [--ics] [--out file.ics]` | 解析口语日程、展开未来 N 次；`--ics` 输出 `.ics` 文本，`--out` 直接写入文件 |
| `quickcal check <file.ics>` | 校验 `.ics` 是否合法，输出日程数、重复 / 带提醒 / 全天统计；失败返回非零退出码 |
| `quickcal festival [YYYY]` | 列出某公历年全部节日（阳历 + 阴历，阴历按农历 1900–2099 换算）；默认今年 |
| `quickcal agenda <file.ics> [--from YYYY-MM-DD] [--days N]` | 按天展开议程并标注节日、末尾汇总区间内节日；默认 `from`=今天（UTC），`days`=7 |
| `quickcal events <file.ics>` | 列出全部日程：起始时间、时长、标题、重复规则、提醒 |
| `quickcal version`（或 `--version` / `-V`） | 显示版本号 |
| `quickcal help` | 帮助 |

CLI 通过 `moonbitlang/x/fs` 读文件，所以用 `wasm-gc` 目标运行（`moon run` 自带 `moonrun`，无需本机 C 编译器）；核心库本身不依赖 `moonbitlang/x`。输出实录见 [`docs/demo-quick.txt`](docs/demo-quick.txt)、[`docs/demo-events.txt`](docs/demo-events.txt)、[`docs/demo-agenda.txt`](docs/demo-agenda.txt)、[`docs/demo-check.txt`](docs/demo-check.txt)、[`docs/demo-festival.txt`](docs/demo-festival.txt)。

## 特性（ICS / RRULE 层）

- **解析 `.ics`**：解折折叠行（CRLF/LF + 空格/Tab）、属性与参数（含引号参数里的 `;` `:`）、文本反转义、DATE / DATE-TIME（含 `Z`）、`EXDATE` 例外日期（逗号多值 / 多行 / `VALUE=DATE`）
- **重复规则**：`FREQ=DAILY|WEEKLY|MONTHLY|YEARLY`、`INTERVAL`、`COUNT`、`UNTIL`、`BYMONTH`（`YEARLY`/`MONTHLY`）、`BYDAY`（普通与带序号 `2TU` / `-1FR`；`MONTHLY` 按月、`YEARLY` 可配合 `BYMONTH` 按月或单独按年内第 N 个星期）、`BYMONTHDAY`（与 `BYDAY` 取交集），按 `[from, to]` 区间展开
- **结束时间与闹钟**：`DTEND` 或 `DURATION`（`PT1H`、`P3D`…）；`VALARM/TRIGGER`（`-PT15M`、`-P1D`、`-PT1H30M`、`-P1W`…）换算成「提前 N 分钟」
- **序列化**：生成合法 `VCALENDAR`，文本转义、75 字节折行、CRLF、`DTSTAMP` 自动生成、缺 UID 时兜底唯一、保留 `EXDATE` 例外日期
- **错误处理**：`Result[T, String]` 返回可读错误（`DTSTART: 时间值日期不存在: 20260230`），不 panic
- **农历与节日**：`solar_to_lunar` / `lunar_to_solar`（1900–2099，含闰月）、`festivals_on` / `festival_label` / `festival_next` / `festivals_in_year`（阳历 + 阴历节日，含除夕与常见别名）

## 测试

```bash
moon test                      # 48 passed, 0 failed（466 处断言）
moon test --target wasm-gc     # 48 passed
moon test --target js          # 48 passed
moon check --deny-warn         # 零告警
moon fmt && git diff --exit-code   # 无差异
moon bench --release --target wasm-gc   # 性能基准（见下）
```

| 模块 | 用例 |
|---|---|
| 中文口语（18 个测试 / 158 断言） | 相对日 + 时段、复合词（今晚/明早）、星期与下周/下下周/本周、ISO 与 `N月N日` 跨年、`每天/每周X/每月N号/每年N月N日` 锚定日期、标题空白与标点清理、四类重复转 RRULE、一句话生成 `.ics` 回读、非法日期/时刻/空输入降级、中文数字（时刻/月日/重复前缀/混用）、时间区间与时长、每 N 天/周/月/年、偏移日期与月底、提前提醒、每月第 N 个周 X / 最后一个周 X、节日（阴历/阳历及别名） |
| 日期（4 个） | 基准日、跨年/闰年、60 年逐日往返 21915 天、ISO/basic 解析 |
| RRULE（8 个） | 解析与错误信息、DAILY、WEEKLY、MONTHLY（31 号跳小月）、YEARLY（2 月 29 日只在闰年）、窗口跳跃等价性（COUNT/UNTIL/INTERVAL/BYDAY 远期查询）、MONTHLY BYDAY（普通/带序号 2TU、-1FR/与 BYMONTHDAY 交集）、YEARLY BYMONTH/BYDAY（月份过滤、年内第 N 个/最后一个星期、COUNT） |
| ICS（13 个） | 解折/折行（≤75 字节）、转义往返、参数引号、时间值、TRIGGER、DURATION 跨日/全天、完整样例解析、错误输入、序列化往返、兜底 UID、单次日程窗口、快速路径边界（emoji 折行 / 小写输入）、EXDATE 例外日期（多值/多行/VALUE=DATE/往返/非法报错） |
| 农历与节日（4 个 / 69 断言） | 公农历换算已知日期与闰月（2023 闰二月、2025 闰六月）、1900-01-31 至 2100-02-08 共 73058 天全量往返、HKO 修正临界年（2057/2089/2097）、范围与非法输入、节日识别/别名/下一次日期、全年节日列表排序 |

## 性能

基准命令：`moon bench --release --target wasm-gc`（基准文件 `quickcal_bench_test.mbt`，原始数据见 [`docs/bench.txt`](docs/bench.txt)，本机 Windows，2026-12-31）。

| 场景 | 优化前 | 优化后 | 加速 |
|---|---|---|---|
| RRULE `FREQ=DAILY` 2000→2026 全年 | 10.03 µs | 3.45 µs | 2.9× |
| RRULE `FREQ=WEEKLY;BYDAY=MO,WE,FR` 2010→2026-12 | 3.03 µs | 205 ns | 14.8× |
| RRULE `FREQ=MONTHLY;BYMONTHDAY=15` 1990→2026 | 3.83 µs | 266 ns | 14.4× |
| RRULE `FREQ=YEARLY` 1990→2026-12 | 308 ns | 35 ns | 8.8× |
| RRULE `FREQ=DAILY;COUNT=100000` 远期窗口 | 11.88 µs | 3.60 µs | 3.3× |
| `parse_ics` 500 个日程（约 130 KB） | 18.79 ms | 1.76 ms | **10.7×** |
| `Calendar::to_ics` 500 个日程 | 23.95 ms | 3.05 ms | **7.9×** |
| `unfold_lines` / `parse_content_line` / `parse_time_value` | 3.51 ms / 1.64 ms / 1.77 ms | 0.35 ms / 0.18 ms / 0.063 ms | 10.1× / 9.2× / 28.3× |
| `fold_line` / `escape_text` | 888 µs / 846 µs | 31 µs / 38 µs | 28.3× / 22.4× |

主要手段：① RRULE 展开直接跳到查询窗口起点（DAILY 算术下标、WEEKLY 按周定位、MONTHLY/YEARLY 无 COUNT 时按年月定位），不再从 DTSTART 逐项推演；② `trim_ascii` / `upper_ascii` / `fold_line` / `escape_text` / `unescape_text` 在"无需改动"时零拷贝返回原串，需要转义/反转义时按码元下标分段写原串切片；③ `unfold_lines` 对未折行直接按 UTF-16 码元下标切片；④ `parse_content_line` 在 `StringView` 上扫描切片，不转字符数组；⑤ `parse_ics` 逐行改用不分配的大小写无关比较，`build_event` 一次遍历归类属性，`parse_time_value` / 时长解析按码元下标直读；⑥ `Calendar::to_ics` 直接写入预分配容量的 `StringBuilder`（短行不拼接不折行、时间值直写，长行才走折行慢路径），`utc_stamp_from_ms` 直接写缓冲。

## 支持范围

| 已支持 | 暂不支持（明确声明） |
|---|---|
| 中文口语：重复前缀（每天/每周X/每月N号/每年N月N日/每 N 天周月年）、日期前缀（含 N天后/两周后/下个月N号/月底）、时段+时刻、中文数字（「三点半」「十五号」含大写与「两」）、时间区间与时长、提前提醒、标题切分 | 农历/节气（可配合 `tyme4mb`）；英文口语（可配合 `dateutil`）；更多模糊偏移（「过几天」「月底前」） |
| VEVENT、VALARM、RRULE 四类频率、DTSTART/DTEND/DURATION/SUMMARY/DESCRIPTION/LOCATION/UID、`EXDATE` 例外日期 | VTIMEZONE 展开（`TZID` 被忽略，按墙钟时间）；`RECURRENCE-ID` 改期实例、`RDATE` 追加实例 |
| `BYDAY`（普通与带序号；`MONTHLY` 按月、`YEARLY` 可配合 `BYMONTH` 或单独按年内序号）、`BYMONTHDAY`（含与 `BYDAY` 交集）、`BYMONTH`（`YEARLY`/`MONTHLY`） | `BYMONTH` 用于 `DAILY`/`WEEKLY`；`BYSETPOS`、`BYHOUR`/`BYMINUTE`、`BYYEARDAY`/`BYWEEKNO`；`VTODO`/`VJOURNAL` |
| 农历换算 1900–2099（含闰月）、阳历/阴历固定节日（正月初一春节…除夕；10 月 1 日国庆节…）与常见别名 | 二十四节气（如清明/冬至，需天文节气计算）；农历 1900 年前 / 2099 年后；农历节日只按非闰月计算 |

## 项目结构

```
quickcal/（本地目录名 ical/，模块名 X-DGL/quickcal）
├── quick.mbt           # 中文口语日程解析 → QuickEvent → RRULE / Event / .ics
├── date.mbt            # 公历日期运算：civil <-> days、星期、闰年、ISO/basic 解析
├── festival.mbt        # 农历换算（1900–2099）与阳历/阴历节日表、节日查询
├── util.mbt            # 字符串切分、trim、大小写、整数解析
├── rrule.mbt           # RRULE 解析、序列化、区间展开
├── ics.mbt             # 解折/折行、转义、内容行、VEVENT/VALARM/DURATION、Calendar 序列化
├── quick_wbtest.mbt    # 中文口语测试（18 个）
├── ical_wbtest.mbt     # ICS/RRULE/日期测试（26 个）
├── festival_wbtest.mbt # 农历与节日测试（4 个）
├── quickcal_bench_test.mbt # 性能基准（moon bench）
├── cmd/main/main.mbt   # quickcal CLI：quick / check / festival / events / agenda / version
├── sample/             # 示例 .ics
├── docs/               # 查重报告（全量扫描）、验收对照表、自查报告、CLI 演示实录、性能基准（bench.txt）、节日实录（demo-festival.txt）
├── DESIGN.md           # 设计决策、AI 使用披露、验证记录
└── .github/workflows/  # CI：check --deny-warn + fmt + build(all targets) + test(all targets, debug & release)
```

## 实现参考与许可证

- 规范：RFC 5545（iCalendar，文档参考，未复制代码）
- 日期换算：Howard Hinnant 的 `civil_from_days` / `days_from_civil` 算法
- 农历数据：年份表参考 MIT 许可的 [LunarCalendar](https://github.com/wolfhong/LunarCalendar) 年份数据（仅作事实数据参考，压缩编码与换算逻辑为本项目原创），并对照香港天文台公农历对照表核对、修正 2057/2089/2097 三个临界年
- 行为对照：同作者 JS 原型 `schedule/core.js`（含 45 个 Node 测试，含中文口语解析），本项目为 MoonBit 原生重写
- 许可证：[Apache-2.0](LICENSE)
