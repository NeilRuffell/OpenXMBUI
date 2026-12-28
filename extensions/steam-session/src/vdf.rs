//! Reads the text and binary files of Steam. Nothing is ever written.

use std::collections::BTreeMap;

#[derive(Debug, Clone, PartialEq)]
pub enum Value {
    Text(String),
    Number(u64),
    Map(BTreeMap<String, Value>),
}

impl Value {
    /// Find a value with a path of names, ignoring case like Steam does
    pub fn get(&self, path: &[&str]) -> Option<&Value> {
        let Some((name, rest)) = path.split_first() else {
            return Some(self);
        };
        let Value::Map(map) = self else {
            return None;
        };
        map.get(&name.to_lowercase())?.get(rest)
    }

    pub fn text(&self, path: &[&str]) -> &str {
        match self.get(path) {
            Some(Value::Text(text)) => text,
            _ => "",
        }
    }

    pub fn number(&self, path: &[&str]) -> u64 {
        match self.get(path) {
            Some(Value::Number(number)) => *number,
            Some(Value::Text(text)) => text.parse().unwrap_or(0),
            _ => 0,
        }
    }

    pub fn children(&self) -> impl Iterator<Item = (&String, &Value)> {
        let map = match self {
            Value::Map(map) => Some(map),
            _ => None,
        };
        map.into_iter().flatten()
    }
}

pub fn parse_text(text: &str) -> Value {
    let mut stack = vec![(String::new(), BTreeMap::new())];
    let mut key: Option<String> = None;
    let mut chars = text.chars().peekable();
    while let Some(c) = chars.next() {
        match c {
            '"' => {
                let mut token = String::new();
                while let Some(c) = chars.next() {
                    match c {
                        '"' => break,
                        '\\' => token.extend(chars.next().map(unescape)),
                        _ => token.push(c),
                    }
                }
                match key.take() {
                    Some(name) => {
                        let map = &mut stack.last_mut().unwrap().1;
                        map.insert(name, Value::Text(token));
                    }
                    None => key = Some(token.to_lowercase()),
                }
            }
            '{' => stack.push((key.take().unwrap_or_default(), BTreeMap::new())),
            '}' if stack.len() > 1 => {
                let (name, map) = stack.pop().unwrap();
                stack.last_mut().unwrap().1.insert(name, Value::Map(map));
            }
            _ => {}
        }
    }
    Value::Map(stack.swap_remove(0).1)
}

fn unescape(c: char) -> char {
    match c {
        'n' => '\n',
        't' => '\t',
        _ => c,
    }
}

/// Parse the format of `shortcuts.vdf`. Returns nothing if the file has unknown content.
pub fn parse_binary(data: &[u8]) -> Option<Value> {
    parse_map(&mut &data[..])
}

fn parse_map(data: &mut &[u8]) -> Option<Value> {
    let mut map = BTreeMap::new();
    while let Some((kind, rest)) = data.split_first() {
        *data = rest;
        if *kind == 8 {
            break;
        }
        let name = take_text(data)?.to_lowercase();
        let value = match kind {
            0 => parse_map(data)?,
            1 => Value::Text(take_text(data)?),
            2 => Value::Number(u32::from_le_bytes(take(data)?).into()),
            7 => Value::Number(u64::from_le_bytes(take(data)?)),
            _ => return None,
        };
        map.insert(name, value);
    }
    Some(Value::Map(map))
}

fn take<const N: usize>(data: &mut &[u8]) -> Option<[u8; N]> {
    let (bytes, rest) = data.split_first_chunk()?;
    *data = rest;
    Some(*bytes)
}

fn take_text(data: &mut &[u8]) -> Option<String> {
    let end = data.iter().position(|byte| *byte == 0)?;
    let text = String::from_utf8_lossy(&data[..end]).into_owned();
    *data = &data[end + 1..];
    Some(text)
}
