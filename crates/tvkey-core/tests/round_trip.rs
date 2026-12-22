//! Gõ lại từng âm tiết theo nhiều thứ tự phím; mọi cách đều phải ra đúng chữ.

use tvkey_core::{decompose, is_vietnamese_syllable, Engine, Mark, Method, Options, Tone};

const WORDS: &str = "bác cách mài làm bàn hàng nhanh báo tháp cát tàu máy mặc đắk nằm khăn thẳng gặp cắt bậc đầm \
cần nâng thập đất đầu mấy em kén xẻng kẹo dép mẹt bê ếch đêm nến bệnh xếp hết đều đi kìa thích tìm nhìn tính kịp mít \
chịu biếc điểm hiền tiếng thiệp viết chiều yếm yến yểng yết yếu có học nói nóm còn sóng họp hót họa toạc hoạch ngoài \
ngoạm toàn hoảng hoành ngoáo ngoạp hoạt xoáy hoặc hoắm xoắn hoẵng ngoắt khỏe hoẻn ngoéo khoét số gốc hối hôm bốn \
không hộp tốt mở đợi cơm hơn lớp thớt thú của khúc cúi chúm chun hũng cúp hút khuân khuâng khuất nguẩy huệ nguệch \
huênh thủy khuya huých huỳnh huýt khuỵu tuyến tuyết cuốc cuối nhuốm muốn xuống tuột tư mưa mức gửi hừm bứng mứt hưu \
nước người ướm vườn đường cướp mượt hươu ý kỹ quý quà quăng quân quen quê quốc quyển quỳnh quýt quờ gì gìn giếng già \
giữa giường nghiêng nghỉ ngoằn trượng phượng thuở thưởng đẳng chuyển ngữ";

fn typed(method: Method, keys: &str) -> String {
    let mut e = Engine::new(Options { method, ..Options::default() });
    let mut out = String::new();
    for c in keys.chars() {
        let ed = e.key(c);
        for _ in 0..ed.delete {
            out.pop();
        }
        out.push_str(&ed.insert);
        if ed.pass {
            out.push(c);
        }
    }
    out
}

#[test]
fn every_key_order_gives_the_same_word() {
    for word in WORDS.split_whitespace() {
        assert!(is_vietnamese_syllable(word), "không nhận: {word}");
        for (method, tones, vni) in [(Method::Telex, "sfrxj", false), (Method::Vni, "12345", true)] {
            let (mut plain, mut inline, mut marks, mut tone) = (String::new(), String::new(), String::new(), None);
            for c in word.chars() {
                let (base, mark, t, _) = decompose(c);
                let key = match (mark, vni) {
                    (Mark::None, _) => None,
                    (Mark::Circ, false) => Some(base),
                    (Mark::Stroke, false) => Some('d'),
                    (_, false) => Some('w'),
                    (Mark::Circ, true) => Some('6'),
                    (Mark::Horn, true) => Some('7'),
                    (Mark::Breve, true) => Some('8'),
                    (Mark::Stroke, true) => Some('9'),
                };
                plain.push(base);
                inline.push(base);
                if let Some(k) = key {
                    inline.push(k);
                    if !marks.contains(k) {
                        marks.push(k);
                    }
                }
                if t != Tone::None {
                    tone = tones.chars().nth(t as usize - 1);
                }
            }
            let tone: String = tone.into_iter().collect();
            // dấu ngay sau chữ · mọi dấu ở cuối · dấu thanh trước dấu phụ
            for keys in [format!("{inline}{tone} "), format!("{plain}{marks}{tone} "), format!("{plain}{tone}{marks} ")]
            {
                assert_eq!(typed(method, &keys).trim_end(), word, "{method:?}: {keys}");
            }
        }
    }
}
