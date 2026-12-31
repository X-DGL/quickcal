// 小工具：字符串切分 / 去空白 / ASCII 大小写 / 整数解析。
// 只依赖标准库，不引入任何外部包。

///|
fn is_space_u(u : Int32) -> Bool {
  u == 32 || u == 9 || u == 13 || u == 10
}

///|
/// 去除首尾 ASCII 空白。无需裁剪时直接返回原字符串（零拷贝）。
fn trim_ascii(s : String) -> String {
  let cu = s.code_units()
  let n = cu.length()
  let mut a = 0
  while a < n && is_space_u(cu[a].to_int()) {
    a += 1
  }
  let mut b = n
  while b > a && is_space_u(cu[b - 1].to_int()) {
    b -= 1
  }
  if a == 0 && b == n {
    s
  } else {
    s[a:b].to_owned()
  }
}

///|
/// ASCII 大写。没有小写字母时直接返回原字符串（零拷贝）。
fn upper_ascii(s : String) -> String {
  let cu = s.code_units()
  let n = cu.length()
  let mut has_lower = false
  let mut i = 0
  while i < n {
    let u = cu[i].to_int()
    if u >= 97 && u <= 122 {
      has_lower = true
      break
    }
    i += 1
  }
  if !has_lower {
    return s
  }
  let sb = StringBuilder()
  for c in s.to_array() {
    if c >= 'a' && c <= 'z' {
      sb.write((c.to_int() - 32).unsafe_to_char())
    } else {
      sb.write(c)
    }
  }
  sb.to_string()
}

///|
fn is_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
/// 按单个分隔符切分，保留空段（"a;;b" -> ["a","","b"]）。
fn str_split(s : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let mut sb = StringBuilder()
  for c in s.to_array() {
    if c == sep {
      out.push(sb.to_string())
      sb = StringBuilder()
    } else {
      sb.write(c)
    }
  }
  out.push(sb.to_string())
  out
}

///|
/// 在第一个 sep 处切成两段；没有 sep 返回 None。
fn split_once(s : String, sep : Char) -> (String, String)? {
  let cs = s.to_array()
  let n = cs.length()
  let mut i = 0
  while i < n && cs[i] != sep {
    i += 1
  }
  if i >= n {
    return None
  }
  let left = StringBuilder()
  let mut j = 0
  while j < i {
    left.write(cs[j])
    j += 1
  }
  let right = StringBuilder()
  j = i + 1
  while j < n {
    right.write(cs[j])
    j += 1
  }
  Some((left.to_string(), right.to_string()))
}

///|
/// 解析十进制整数（可带前导 +/-），失败返回 None。
fn parse_int_opt(s : String) -> Int32? {
  let cs = s.to_array()
  let n = cs.length()
  if n == 0 {
    return None
  }
  let mut i = 0
  let mut neg = false
  if cs[0] == '-' {
    neg = true
    i = 1
  } else if cs[0] == '+' {
    i = 1
  }
  if i >= n {
    return None
  }
  let mut acc = 0
  while i < n {
    if !is_digit(cs[i]) {
      return None
    }
    acc = acc * 10 + (cs[i].to_int() - '0'.to_int())
    i += 1
  }
  Some(if neg { -acc } else { acc })
}
