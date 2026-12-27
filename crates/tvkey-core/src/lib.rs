//! Lõi gõ tiếng Việt của tVKey.
//!
//! Lõi chỉ biết "phím vào → sửa gì ở cuối văn bản" ([`Edit`]). Không biết gì về hệ điều hành,
//! giao diện, mạng, tệp hay đồng hồ; không ghi nhật ký phím gõ.
#![no_std]
#![forbid(unsafe_code)]

extern crate alloc;

mod chars;
mod engine;
mod english;
mod method;
mod syllable;

pub use chars::{compose, decompose, nfc, nfd, strip_marks, Mark, Tone};
pub use engine::{Edit, Engine, Options};
pub use method::Method;
pub use syllable::{is_vietnamese_syllable, place_tone};
