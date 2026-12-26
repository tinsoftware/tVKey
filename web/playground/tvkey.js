// tVKey cho web: gọi lõi WebAssembly và gắn vào <textarea> / <input>.
// Chạy hoàn toàn trên trình duyệt, không gửi và không ghi lại phím gõ.

export const OPTION = { method: 0, modernTone: 1, spellCheck: 2, restoreInvalid: 3, freeMarking: 4, slangInitials: 5, decomposed: 6, macros: 7 };
export const METHOD = { telex: 0, simpleTelex: 1, vni: 2, viqr: 3 };

export const CHARSET = { unicode: 0, decomposed: 1, tcvn3: 2, vni: 3, viqr: 4, mojibake: 5, plain: 6 };

const LETTER = /[\p{L}\p{M}]/u;

export class TVKey {
  static async load(bytes) {
    const { instance } = await WebAssembly.instantiate(bytes, {});
    return new TVKey(instance.exports);
  }

  constructor(x) {
    this.x = x;
    this.e = x.tvk_new();
    this.enabled = true;
  }

  // Vùng nhớ WASM có thể đổi chỗ khi lớn lên nên luôn lấy lại buffer.
  read(ptr, len) {
    return new TextDecoder().decode(new Uint8Array(this.x.memory.buffer, ptr, len));
  }

  withText(s, fn) {
    const b = new TextEncoder().encode(s);
    const p = this.x.tvk_alloc(b.length);
    new Uint8Array(this.x.memory.buffer, p, b.length).set(b);
    try {
      return fn(p, b.length);
    } finally {
      this.x.tvk_dealloc(p, b.length);
    }
  }

  set(name, value) {
    return this.x.tvk_set_option(this.e, OPTION[name], Number(value)) === 1;
  }

  setMacros(entries) {
    this.x.tvk_clear_macros(this.e);
    for (const [k, v] of entries) {
      if (k) this.withText(k, (kp, kl) => this.withText(v, (vp, vl) => this.x.tvk_set_macro(this.e, kp, kl, vp, vl)));
    }
  }

  reset() {
    this.x.tvk_reset(this.e);
  }

  loadWord(word) {
    return this.withText(word, (p, l) => this.x.tvk_load_word(this.e, p, l)) === 1;
  }

  edit(pass) {
    const len = this.x.tvk_edit_insert_len(this.e);
    return { del: this.x.tvk_edit_delete(this.e), text: len ? this.read(this.x.tvk_edit_insert(this.e), len) : '', pass: pass === 1 };
  }

  key(ch) {
    return this.edit(this.x.tvk_key(this.e, ch.codePointAt(0)));
  }

  backspace() {
    return this.edit(this.x.tvk_backspace(this.e));
  }

  // Gõ cả chuỗi phím từ đầu, trả về chữ thu được.
  type(keys) {
    this.reset();
    let out = [];
    for (const c of keys) {
      const e = this.key(c);
      out.splice(out.length - e.del, e.del, ...e.text);
      if (e.pass) out.push(c);
    }
    this.reset();
    return out.join('');
  }

  result() {
    return this.read(this.x.tvk_result(this.e), this.x.tvk_result_len(this.e));
  }

  detectCharset(text) {
    return this.withText(text, (p, l) => this.x.tvk_detect_charset(p, l));
  }

  convert(text, from, to) {
    return this.withText(text, (p, l) => (this.x.tvk_convert(this.e, p, l, from, to) ? this.result() : text));
  }

  // Cứu chữ quên bật bộ gõ: "tieengs vieetj" → "tiếng việt".
  rescue(text) {
    return this.withText(text, (p, l) => (this.x.tvk_rescue(this.e, p, l) ? this.result() : text));
  }

  // Địa chỉ cũ → mới, mỗi dòng một địa chỉ. status: 0 trống, 1 đã đổi, 2 cần xem lại, 3 vốn đã mới, 4 không đổi được.
  address(text) {
    return this.lines(this.withText(text, (p, l) => this.x.tvk_address(this.e, p, l)));
  }

  // Làm sạch danh sách. kind, flags: xem tvk_clean trong tvkey.h. status 3: vốn đã sạch.
  clean(text, kind = 0, flags = 0) {
    return this.lines(this.withText(text, (p, l) => this.x.tvk_clean(this.e, p, l, kind, flags)));
  }

  lines(n) {
    if (!n) return [];
    return this.result().split('\n').slice(0, n).map((line) => {
      // chữ có thể chứa TAB (nhiều cột)
      const a = line.indexOf('\t'), z = line.lastIndexOf('\t');
      return { status: Number(line.slice(0, a)), text: line.slice(a + 1, z), note: line.slice(z + 1) };
    });
  }

  // Gợi ý số tiền thành chữ, ngày âm lịch cho phần chữ trước con trỏ.
  suggest(before, date = new Date()) {
    const today = date.getFullYear() * 10000 + (date.getMonth() + 1) * 100 + date.getDate();
    const n = this.withText(before, (p, l) => this.x.tvk_suggest(this.e, p, l, today));
    if (!n) return [];
    return this.result().trimEnd().split('\n').map((line) => {
      const [del, insert, note] = line.split('\t');
      return { del: Number(del), insert, note: note ?? '' };
    });
  }

  // Gắn bộ gõ vào ô nhập. Trả về hàm để tháo ra.
  attach(el) {
    let at = -1; // vị trí con trỏ mà máy gõ đang giữ đúng trạng thái; -1: không rõ
    let busy = false;
    let composeFrom = -1;

    const replace = (from, to, text) => {
      if (from === to && !text) return; // lệnh xoá với vùng rỗng sẽ ăn mất một ký tự
      busy = true;
      el.setSelectionRange(from, to);
      // execCommand giữ được hoàn tác (Ctrl+Z) của trình duyệt.
      const done = text ? document.execCommand('insertText', false, text) : document.execCommand('delete');
      if (!done) {
        el.setRangeText(text, from, to, 'end');
        el.dispatchEvent(new Event('input', { bubbles: true }));
      }
      busy = false;
    };

    // Con trỏ vừa nhảy chỗ khác: nạp từ đứng ngay trước nó để sửa dấu được.
    const follow = () => {
      if (at === el.selectionStart) return;
      this.reset();
      const v = el.value, end = el.selectionStart;
      if (LETTER.test(v[end] ?? '')) return;
      let start = end;
      while (start > 0 && end - start < 32 && LETTER.test(v[start - 1])) start--;
      if (start < end) this.loadWord(v.slice(start, end));
    };

    const apply = (ev, edit, ch) => {
      if (edit.pass && !edit.del && !edit.text) return; // trình duyệt tự xử lý
      ev.preventDefault();
      const end = el.selectionStart;
      // mọi ký tự lõi xoá đều nằm trong BMP nên 1 ký tự = 1 đơn vị UTF-16
      replace(end - edit.del, end, edit.text + (edit.pass ? ch : ''));
      at = el.selectionStart;
    };

    const before = (ev) => {
      if (busy || !this.enabled || ev.isComposing) return;
      if (el.selectionStart !== el.selectionEnd) {
        at = -1;
        if (ev.inputType !== 'insertText' || !ev.data) return;
        replace(el.selectionStart, el.selectionEnd, '');
      }
      const isText = ev.inputType === 'insertText' && ev.data && [...ev.data].length === 1;
      const isBreak = ev.inputType === 'insertLineBreak' || ev.inputType === 'insertParagraph';
      if (isText || (isBreak && el.tagName === 'TEXTAREA')) {
        follow();
        const ch = isText ? ev.data : '\n';
        apply(ev, this.key(ch), ch);
      } else if (ev.inputType === 'deleteContentBackward') {
        follow();
        apply(ev, this.backspace(), '');
      } else {
        at = -1;
      }
    };
    const after = (ev) => {
      if (busy || ev.isComposing) return;
      at = /^(insertText|insertLineBreak|insertParagraph|deleteContentBackward)$/.test(ev.inputType ?? '') ? el.selectionStart : -1;
    };
    // Bàn phím Android soạn cả từ rồi mới gửi: chuyển dấu khi từ được chốt.
    const composeStart = () => { composeFrom = el.selectionStart; };
    const composeEnd = (ev) => {
      at = -1;
      if (!this.enabled || !ev.data || composeFrom < 0) return;
      const to = el.selectionStart, from = to - ev.data.length;
      const out = /^[\x21-\x7e]+$/.test(ev.data) ? this.type(ev.data) : ev.data;
      if (out !== ev.data && el.value.slice(from, to) === ev.data) replace(from, to, out);
    };
    const lost = () => { at = -1; };

    el.addEventListener('beforeinput', before);
    el.addEventListener('input', after);
    el.addEventListener('compositionstart', composeStart);
    el.addEventListener('compositionend', composeEnd);
    el.addEventListener('blur', lost);
    return () => {
      el.removeEventListener('beforeinput', before);
      el.removeEventListener('input', after);
      el.removeEventListener('compositionstart', composeStart);
      el.removeEventListener('compositionend', composeEnd);
      el.removeEventListener('blur', lost);
    };
  }
}
