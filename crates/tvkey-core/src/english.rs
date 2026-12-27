//! Từ tiếng Anh có phím dấu gõ đúp ("error", "pass"): Telex hiểu lần gõ thứ hai là huỷ dấu nên mất một chữ.
//!
//! Chỉ ghi những từ mà phần còn lại không phải từ người dùng cố ý gõ. Ví dụ KHÔNG ghi "off", "ass", "hiss":
//! gõ đúp chính là cách để ra "of", "as", "his".

const WORDS: &str = "access accessory across address affect aggress annoy array arrest arrive arrow assault assemble assembly \
assert assess asset assign assist associate assume assure barrel barrier bless boss buffer buffet business carrier \
carry cherry chess class classic classify classroom coefficient coffee cliff compress concurrent confess correct \
correlate correspond corresponding correspondence corrupt cross currency current curry deficient differ difference \
different difficult difficulty discuss diffuse dismiss dress effect effective efficient efficiency effort embarrass \
error essay essence essential excess express fairness ferry fitness fluffy fuss glass glossary grass guess harass \
horrible horror illness impress impression irrefutable irrelevant irregular issue issuer jefferson kerry kiss larry \
less lesson loss losses lossless mass massage massive merry mess message messenger mirror miss missile mission \
mississippi mississauga narrow necessary necessarily necessity obsess occur offend offense offer office officer \
official offline offset offshore offspring paragraph pass passage passenger passion passive passport password \
percussion permission possess possession possible possibly possibility press pressure process processor profession \
professional professor profess progress puff purr quarrel recess recurrence recurring recurrent refer reference \
referral referred regress reissue resurrect russia russian scissors session sheriff sorry staff stiff stress stuff \
success successful succession suffer sufficient suffix suggest surrender surround terrible terrific territory \
terror tariff traffic toss transmission tissue transferred transferring undress unnecessary versus vessel warrant \
warranty warrior worry wireless witness wellness writeoff fossil gossip messy bossy glassy tennessee embassy ambassador \
assassin cassette compass bass brass gross moss dessert aggressive aggression commission committee discussion \
depress depression expression classical massachusetts assertion assumption resurrection assessment assortment \
lists tests uses posts costs hosts guests rests exists artists assists requests suggests cases bases roses \
houses causes users courses nurses purses horses verses offers refers prefers differs suffers reverse resource \
exercises sources surfers issues sensors sessions servers";

const ENDINGS: [&str; 22] = [
    "s", "es", "d", "ed", "ing", "ly", "er", "ers", "or", "ors", "able", "al", "ally", "ment", "ments", "ness", "ion",
    "ions", "ity", "ful", "ies", "ied",
];

/// `raw`: các phím đã gõ.
pub(crate) fn known(raw: &str) -> bool {
    if raw.len() < 4 || !raw.bytes().all(|b| b.is_ascii_alphabetic()) {
        return false;
    }
    let raw = raw.to_ascii_lowercase();
    let has = |w: &str| WORDS.split_ascii_whitespace().any(|x| x == w);
    has(&raw)
        || ENDINGS.iter().any(|e| {
            raw.strip_suffix(e).filter(|s| s.len() >= 4).is_some_and(|s| {
                // assume → assuming, carry → carries
                let ending_in = |c: &str| {
                    let mut w = alloc::string::String::from(s);
                    w.push_str(c);
                    has(&w)
                };
                has(s) || (e.starts_with(['i', 'e', 'a']) && ending_in("e")) || (e.starts_with("ie") && ending_in("y"))
            })
        })
}
