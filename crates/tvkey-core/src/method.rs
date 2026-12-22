//! Kiểu gõ: phím nào làm việc gì. Thêm kiểu gõ mới chỉ cần thêm bảng ở đây.

use crate::chars::{Mark, Tone};

#[derive(Clone, Copy, PartialEq, Eq, Debug, Default)]
pub enum Method {
    #[default]
    Telex = 0,
    /// Như Telex nhưng w đứng riêng vẫn là w.
    SimpleTelex = 1,
    Vni = 2,
    Viqr = 3,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(crate) enum Action {
    Tone(Tone),
    ClearTone,
    /// Mũ cho a / e / o; có chữ thì chỉ áp cho đúng chữ đó (Telex).
    Circ(Option<char>),
    Horn,
    Breve,
    /// Phím w của Telex: trăng cho a, móc cho o / u. `true`: đứng riêng thành ư.
    W(bool),
    Stroke,
    /// Phím kế tiếp giữ nguyên (VIQR `\`).
    Literal,
}

impl Method {
    pub fn from_id(id: u32) -> Option<Self> {
        [Self::Telex, Self::SimpleTelex, Self::Vni, Self::Viqr].get(id as usize).copied()
    }

    pub(crate) fn action(self, key: char) -> Option<Action> {
        use Action::*;
        Some(match self {
            Self::Telex | Self::SimpleTelex => match key {
                's' => Tone(self::Tone::Acute),
                'f' => Tone(self::Tone::Grave),
                'r' => Tone(self::Tone::Hook),
                'x' => Tone(self::Tone::Tilde),
                'j' => Tone(self::Tone::Dot),
                'z' => ClearTone,
                'a' | 'e' | 'o' => Circ(Some(key)),
                'w' => W(self == Self::Telex),
                'd' => Stroke,
                _ => return None,
            },
            Self::Vni => match key {
                '1' => Tone(self::Tone::Acute),
                '2' => Tone(self::Tone::Grave),
                '3' => Tone(self::Tone::Hook),
                '4' => Tone(self::Tone::Tilde),
                '5' => Tone(self::Tone::Dot),
                '0' => ClearTone,
                '6' => Circ(None),
                '7' => Horn,
                '8' => Breve,
                '9' => Stroke,
                _ => return None,
            },
            Self::Viqr => match key {
                '\'' => Tone(self::Tone::Acute),
                '`' => Tone(self::Tone::Grave),
                '?' => Tone(self::Tone::Hook),
                '~' => Tone(self::Tone::Tilde),
                '.' => Tone(self::Tone::Dot),
                '^' => Circ(None),
                '+' | '*' => Horn,
                '(' => Breve,
                'd' => Stroke,
                '\\' => Literal,
                _ => return None,
            },
        })
    }

    /// Phím chuẩn để gõ ra một dấu phụ – dùng khi cần dựng lại chuỗi phím gốc.
    pub(crate) fn mark_key(self, base: char, mark: Mark) -> Option<char> {
        Some(match (self, mark) {
            (_, Mark::None) => return None,
            (Self::Telex | Self::SimpleTelex, Mark::Circ) => base,
            (Self::Telex | Self::SimpleTelex, Mark::Stroke) | (Self::Viqr, Mark::Stroke) => 'd',
            (Self::Telex | Self::SimpleTelex, _) => 'w',
            (Self::Vni, Mark::Circ) => '6',
            (Self::Vni, Mark::Horn) => '7',
            (Self::Vni, Mark::Breve) => '8',
            (Self::Vni, Mark::Stroke) => '9',
            (Self::Viqr, Mark::Circ) => '^',
            (Self::Viqr, Mark::Horn) => '+',
            (Self::Viqr, Mark::Breve) => '(',
        })
    }

    pub(crate) fn tone_key(self, tone: Tone) -> Option<char> {
        let row = match self {
            Self::Telex | Self::SimpleTelex => "sfrxj",
            Self::Vni => "12345",
            Self::Viqr => "'`?~.",
        };
        (tone as usize).checked_sub(1).and_then(|i| row.chars().nth(i))
    }
}
