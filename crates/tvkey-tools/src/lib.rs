//! Công cụ văn bản chạy cạnh máy gõ. Như lõi: không mạng, không tệp, không đồng hồ (ngày hôm nay do vỏ truyền vào).
#![forbid(unsafe_code)]

pub mod address;
pub mod charset;
pub mod clean;
pub mod lunar;
pub mod money;
mod rescue;
pub mod spell;
mod suggest;

pub use rescue::rescue;
pub use suggest::{suggest, Suggestion};
