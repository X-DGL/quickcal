# X-DGL/ical

用 MoonBit 编写的 **iCalendar（RFC 5545）解析 / 序列化 / RRULE 重复规则展开** 库，附带一个可直接使用的命令行议程工具 `ical`。

[![license](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)
[![tests](https://img.shields.io/badge/moon%20test-20%20passed-brightgreen.svg)](#测试)

```text
$ moon run cmd/main -- agenda sample/birthday-week.ics --from 2026-12-26 --days 10

议程 2026-12-26 → 2027-01-04（5 个日程参与展开）

2026-12-26 周六
  19:30-20:30  健身  ↻ 每周

2026-12-28 周一
  09:30-10:30  项目周会, 同步进度  ↻ 每周
  19:30-20:30  健身  ↻ 每周

2026-12-29 周二
  全天          妈妈生日  ↻ 每年

2026-12-30 周三
  19:30-20:30  健身  ↻ 每周
...
共 9 条发生记录
```

## 为什么做这个

几乎所有手机和电脑日历、会议邀请、排班系统都在用 `.ics` 文件互通。MoonBit 生态里已有日期与 cron 工具（如 `moonbitstack/moondate`）、Org-mode 解析器，但缺少一个把 **ICS 文件读进来、把「每周一 9:30 开会」这类重复规则展开成具体日期** 的库。

本项目只做这一件事，并且做完整：纯 MoonBit、核心库零第三方依赖、错误信息可读、测试可复现。

## 特性

- **解析 `.ics`**：解折折叠行（CRLF/LF + 空格/Tab）、属性与参数（含引号参数里的 `;` `:`）、文本反转义、DATE / DATE-TIME（含 `Z`）
- **重复规则**：`FREQ=DAILY|WEEKLY|MONTHLY|YEARLY`、`INTERVAL`、`COUNT`、`UNTIL`、`BYDAY`、`BYMONTHDAY`，按 `[from, to]` 区间展开
- **结束时间**：`DTEND` 或 `DURATION`（`PT1H30M`、`P3D`…），缺省时定时日程默认 1 小时、全天日程默认次日
- **闹钟**：读取 `VALARM / TRIGGER`（`-PT15M`、`-P1D`、`-PT1H30M`、`-P1W`…），换算成「提前 N 分钟」
- **入口校验**：缺少 `BEGIN:VCALENDAR` 的文本直接报错，不静默返回空日历
- **序列化**：生成合法的 `VCALENDAR`，文本转义、75 字节折行、CRLF 换行、`DTSTAMP` 自动生成
- **错误处理**：`Result[T, String]` 返回可读错误（如 `DTSTART: 时间值日期不存在: 20260230`），不 panic
- **CLI**：`ical events` 列出全部日程，`ical agenda` 按天展开议程
- **测试**：20 个测试、155 处断言，覆盖跨年 / 闰年 / 每月 31 号 / 2 月 29 日 / 折行 / 转义 / DURATION / 往返；`wasm-gc` 与 `js` 双后端各 20/20 通过

## 安装

发布到 mooncakes.io 后：

```bash
moon add X-DGL/ical@0.1.0
```

或直接从仓库引用：

```bash
moon add https://github.com/X-DGL/ical.git
```

## 库用法

```moonbit
match @ical.parse_ics(ics_text) {
  Ok(cal) => {
    for ev in cal.events {
      println(ev.summary + " @ " + ev.start.date.to_iso())
      // 展开未来一个月内的发生日期
      let from = @ical.parse_iso_date("2026-12-26").unwrap()
      let to = from.add_days(30)
      for d in ev.dates_between(from, to) {
        println("  " + d.to_iso())
      }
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

从零构造并导出 `.ics`：

```moonbit
let cal : @ical.Calendar = {
  prodid: "-//my-app//CN",
  events: [
    {
      uid: "meeting-1",
      summary: "周会",
      description: "带电脑",
      location: "会议室 A",
      start: { date: start, hour: 9, minute: 30, second: 0, utc: false },
      end: Some({ date: start, hour: 10, minute: 30, second: 0, utc: false }),
      rrule: Some(@ical.Rrule::parse("FREQ=WEEKLY;BYDAY=MO").unwrap()),
      alarm_minutes: 15,
    },
  ],
}
println(cal.to_ics())
```

## CLI

```bash
# 开发期直接运行
moon run --target wasm-gc cmd/main -- events sample/birthday-week.ics
moon run --target wasm-gc cmd/main -- agenda sample/birthday-week.ics --from 2026-12-26 --days 10
```

| 命令 | 说明 |
|---|---|
| `ical events <file.ics>` | 列出全部日程：起始时间、时长、标题、重复规则、提醒 |
| `ical agenda <file.ics> [--from YYYY-MM-DD] [--days N]` | 按天展开议程；默认 `from`=今天（UTC），`days`=7 |
| `ical help` | 帮助 |

CLI 通过 `moonbitlang/x/fs` 读文件，因此构建目标用 `wasm-gc`（`moon run` 会自动调用内置 `moonrun`，无需本机 C 编译器）；核心库本身不依赖 `moonbitlang/x`。

## 测试

```bash
moon test                              # 20 passed, 0 failed
moon test --target wasm-gc            # 20 passed, 0 failed
moon test --target js                 # 20 passed, 0 failed
moon check --deny-warn                 # 零告警
moon fmt && git diff --exit-code       # 无格式差异
```

覆盖点：

| 模块 | 用例 |
|---|---|
| 日期 | 星期与基准日、跨年 / 闰年加减、60 年逐日往返（21915 天）、ISO 与 basic 格式解析、非法日期拒绝 |
| RRULE 解析 | 字段读取、字段顺序归一、缺少 FREQ、非法 FREQ/INTERVAL/BYDAY、未支持 BYMONTH 的明确报错 |
| RRULE 展开 | DAILY（COUNT 从 DTSTART 起算、窗口截断不影响计数）、WEEKLY（BYDAY、间隔 2 周、DTSTART 当周早于起始日不计数）、MONTHLY（31 号跳过小月、BYMONTHDAY 多值）、YEARLY（2 月 29 日只在闰年） |
| ICS 解析 | 解折（空格 / Tab 续行）、参数引号内的分号与冒号、文本转义往返、时间值（UTC / 本地 / 无秒 / DATE / 非法值）、TRIGGER（分钟 / 小时 / 天 / 周 / 绝对时间 / 垃圾输入） |
| ICS 序列化 | 折行后每行 ≤ 75 UTF-8 字节、转义往返、默认结束时间（1 小时 / 次日）、缺 UID 时导出仍唯一、再次序列化结构稳定 |
| DURATION | `PT2H` 跨日推导结束时间、`P3D` 全天、`-PT1H30M` 符号、`P`/`PT`/`PP` 非法输入拒绝 |
| 错误处理 | 缺 VCALENDAR、缺 DTSTART、2 月 30 日、非法 RRULE / DURATION 都返回精确错误字符串 |

## 支持范围

| 已支持 | 暂不支持（明确声明，避免误用） |
|---|---|
| VEVENT、VALARM、RRULE 四类频率、DTSTART/DTEND/DURATION/SUMMARY/DESCRIPTION/LOCATION/UID | VTIMEZONE 展开（`TZID` 参数被忽略，按本地墙钟时间处理） |
| DATE 与 DATE-TIME（浮动 / `Z`） | `RECURRENCE-ID` 例外实例、`RDATE`/`EXDATE` |
| BYDAY（如 `MO,WE,FR`）、BYMONTHDAY | `BYDAY` 带序号（`2TU`、`-1FR`）、`BYSETPOS`、`BYMONTH`/`BYYEARDAY`/`BYWEEKNO` |
| `VALARM/TRIGGER` 相对时长 | `VTODO`、`VJOURNAL`、`VFREEBUSY` |
| 全量解析后重建 | 保留原始属性顺序 / 未知属性（未知属性在解析时被忽略，不进入模型） |

> 时区是 iCalendar 里最复杂的部分（IANA 时区数据库 + 夏令时规则）。v0.1 有意只做到「墙钟时间」，把它写进限制里，而不是假装支持。

## 项目结构

```
ical/
├── date.mbt            # 公历日期运算：civil <-> days、星期、闰年、ISO/basic 解析
├── util.mbt            # 字符串切分、trim、大小写、整数解析
├── rrule.mbt           # RRULE 解析、序列化、区间展开
├── ics.mbt             # 解折/折行、转义、内容行解析、VEVENT/VALARM、Calendar 序列化
├── ical_wbtest.mbt     # 白盒单元测试（20 个 / 155 处断言）
├── cmd/main/main.mbt   # ical CLI：events / agenda
├── sample/             # 示例 .ics
├── DESIGN.md           # 设计决策、AI 使用披露、验证记录
├── docs/               # 查重报告、验收对照表、CLI 演示输出（demo-*.txt）
└── .github/workflows/  # CI：check --deny-warn + fmt + test(all targets, debug & release)
```

## 实现参考与许可证

- 规范：[RFC 5545 — Internet Calendaring and MIME Content Types](https://datatracker.ietf.org/doc/html/rfc5545)（文档参考，未复制任何代码）
- 日期换算采用 Howard Hinnant 的 `civil_from_days` / `days_from_civil` 算法
- 仓库内的 JSON 原型（`schedule/core.js`，同作者）只用于对照行为，本项目为 MoonBit 原生重写
- 许可证：[Apache-2.0](LICENSE)
