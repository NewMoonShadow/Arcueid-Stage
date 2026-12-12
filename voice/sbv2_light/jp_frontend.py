"""Pure-Python Japanese JP-Extra frontend for Style-Bert-VITS2 ONNX (zero PyTorch/transformers)."""
from __future__ import annotations

import re
import unicodedata
from typing import Optional

import pyopenjtalk
from num2words import num2words

PUNCTUATIONS = ["!", "?", "…", ",", ".", "'", "-"]
PUNCTUATION_SYMBOLS = PUNCTUATIONS + ["SP", "UNK"]
PAD = "_"

ZH_SYMBOLS = [
    "E", "En", "a", "ai", "an", "ang", "ao", "b", "c", "ch", "d", "e", "ei",
    "en", "eng", "er", "f", "g", "h", "i", "i0", "ia", "ian", "iang", "iao",
    "ie", "in", "ing", "iong", "ir", "iu", "j", "k", "l", "m", "n", "o", "ong",
    "ou", "p", "q", "r", "s", "sh", "t", "u", "ua", "uai", "uan", "uang", "ui",
    "un", "uo", "v", "van", "ve", "vn", "w", "x", "y", "z", "zh", "AA", "EE", "OO",
]
JP_SYMBOLS = [
    "N", "a", "a:", "b", "by", "ch", "d", "dy", "e", "e:", "f", "g", "gy", "h",
    "hy", "i", "i:", "j", "k", "ky", "m", "my", "n", "ny", "o", "o:", "p", "py",
    "q", "r", "ry", "s", "sh", "t", "ts", "ty", "u", "u:", "w", "y", "z", "zy",
]
EN_SYMBOLS = [
    "aa", "ae", "ah", "ao", "aw", "ay", "b", "ch", "d", "dh", "eh", "er", "ey",
    "f", "g", "hh", "ih", "iy", "jh", "k", "l", "m", "n", "ng", "ow", "oy", "p",
    "r", "s", "sh", "t", "th", "uh", "uw", "V", "w", "y", "z", "zh",
]

NORMAL_SYMBOLS = sorted(set(ZH_SYMBOLS + JP_SYMBOLS + EN_SYMBOLS))
SYMBOLS = [PAD] + NORMAL_SYMBOLS + PUNCTUATION_SYMBOLS
SYMBOL_TO_ID = {s: i for i, s in enumerate(SYMBOLS)}
JP_LANGUAGE_ID = 1
JP_TONE_START = 6

_MORA_LIST: list[tuple[str, Optional[str], str]] = [
    ("ヴォ", "v", "o"), ("ヴェ", "v", "e"), ("ヴィ", "v", "i"), ("ヴァ", "v", "a"), ("ヴ", "v", "u"),
    ("ン", None, "N"), ("ワ", "w", "a"), ("ロ", "r", "o"), ("レ", "r", "e"), ("ル", "r", "u"),
    ("リョ", "ry", "o"), ("リュ", "ry", "u"), ("リャ", "ry", "a"), ("リェ", "ry", "e"), ("リ", "r", "i"),
    ("ラ", "r", "a"), ("ヨ", "y", "o"), ("ユ", "y", "u"), ("ヤ", "y", "a"), ("モ", "m", "o"),
    ("メ", "m", "e"), ("ム", "m", "u"), ("ミョ", "my", "o"), ("ミュ", "my", "u"), ("ミャ", "my", "a"),
    ("ミェ", "my", "e"), ("ミ", "m", "i"), ("マ", "m", "a"), ("ポ", "p", "o"), ("ボ", "b", "o"),
    ("ホ", "h", "o"), ("ペ", "p", "e"), ("ベ", "b", "e"), ("ヘ", "h", "e"), ("プ", "p", "u"),
    ("ブ", "b", "u"), ("フォ", "f", "o"), ("フェ", "f", "e"), ("フィ", "f", "i"), ("ファ", "f", "a"),
    ("フ", "f", "u"), ("ピョ", "py", "o"), ("ピュ", "py", "u"), ("ピャ", "py", "a"), ("ピェ", "py", "e"),
    ("ピ", "p", "i"), ("ビョ", "by", "o"), ("ビュ", "by", "u"), ("ビャ", "by", "a"), ("ビェ", "by", "e"),
    ("ビ", "b", "i"), ("ヒョ", "hy", "o"), ("ヒュ", "hy", "u"), ("ヒャ", "hy", "a"), ("ヒェ", "hy", "e"),
    ("ヒ", "h", "i"), ("パ", "p", "a"), ("バ", "b", "a"), ("ハ", "h", "a"), ("ノ", "n", "o"),
    ("ネ", "n", "e"), ("ヌ", "n", "u"), ("ニョ", "ny", "o"), ("ニュ", "ny", "u"), ("ニャ", "ny", "a"),
    ("ニェ", "ny", "e"), ("ニ", "n", "i"), ("ナ", "n", "a"), ("ドゥ", "d", "u"), ("ド", "d", "o"),
    ("トゥ", "t", "u"), ("ト", "t", "o"), ("デョ", "dy", "o"), ("デュ", "dy", "u"), ("デャ", "dy", "a"),
    ("ディ", "d", "i"), ("デ", "d", "e"), ("テョ", "ty", "o"), ("テュ", "ty", "u"), ("テャ", "ty", "a"),
    ("ティ", "t", "i"), ("テ", "t", "e"), ("ツォ", "ts", "o"), ("ツェ", "ts", "e"), ("ツィ", "ts", "i"),
    ("ツァ", "ts", "a"), ("ツ", "ts", "u"), ("ッ", None, "q"), ("チョ", "ch", "o"), ("チュ", "ch", "u"),
    ("チャ", "ch", "a"), ("チェ", "ch", "e"), ("チ", "ch", "i"), ("ダ", "d", "a"), ("タ", "t", "a"),
    ("ゾ", "z", "o"), ("ソ", "s", "o"), ("ゼ", "z", "e"), ("セ", "s", "e"), ("ズィ", "z", "i"),
    ("ズ", "z", "u"), ("スィ", "s", "i"), ("ス", "s", "u"), ("ジョ", "j", "o"), ("ジュ", "j", "u"),
    ("ジャ", "j", "a"), ("ジェ", "j", "e"), ("ジ", "j", "i"), ("ショ", "sh", "o"), ("シュ", "sh", "u"),
    ("シャ", "sh", "a"), ("シェ", "sh", "e"), ("シ", "sh", "i"), ("ザ", "z", "a"), ("サ", "s", "a"),
    ("ゴ", "g", "o"), ("コ", "k", "o"), ("ゲ", "g", "e"), ("ケ", "k", "e"), ("グヮ", "gw", "a"),
    ("グ", "g", "u"), ("クヮ", "kw", "a"), ("ク", "k", "u"), ("ギョ", "gy", "o"), ("ギュ", "gy", "u"),
    ("ギャ", "gy", "a"), ("ギェ", "gy", "e"), ("ギ", "g", "i"), ("キョ", "ky", "o"), ("キュ", "ky", "u"),
    ("キャ", "ky", "a"), ("キェ", "ky", "e"), ("キ", "k", "i"), ("ガ", "g", "a"), ("カ", "k", "a"),
    ("オ", None, "o"), ("エ", None, "e"), ("ウォ", "w", "o"), ("ウェ", "w", "e"), ("ウィ", "w", "i"),
    ("ウ", None, "u"), ("イェ", "y", "e"), ("イ", None, "i"), ("ア", None, "a"),
    ("ヴョ", "by", "o"), ("ヴュ", "by", "u"), ("ヴャ", "by", "a"), ("ヲ", None, "o"), ("ヱ", None, "e"),
    ("ヰ", None, "i"), ("ヮ", "w", "a"), ("ョ", "y", "o"), ("ュ", "y", "u"), ("ヅ", "z", "u"),
    ("ヂ", "j", "i"), ("ヶ", "k", "e"), ("ャ", "y", "a"), ("ォ", None, "o"), ("ェ", None, "e"),
    ("ゥ", None, "u"), ("ィ", None, "i"), ("ァ", None, "a"),
]
MORA_KATA_TO_PHONEMES: dict[str, tuple[Optional[str], str]] = {
    k: (c, v) for k, c, v in _MORA_LIST
}
VOWELS = {"a", "i", "u", "e", "o", "N"}

_REPLACE_MAP = {
    "：": ",", "；": ",", "，": ",", "。": ".", "！": "!", "？": "?", "\n": ".",
    "．": ".", "…": "...", "···": "...", "・・・": "...", "·": ",", "・": ",",
    "、": ",", "$": ".", "“": "'", "”": "'", '"': "'", "‘": "'", "’": "'",
    "（": "'", "）": "'", "(": "'", ")": "'", "《": "'", "》": "'", "【": "'",
    "】": "'", "[": "'", "]": "'", "\u02d7": "-", "\u2010": "-", "\u2012": "-",
    "\u2013": "-", "\u2014": "-", "\u2015": "-", "\u2043": "-", "\u2212": "-",
    "\u23af": "-", "\u23e4": "-", "\u2500": "-", "\u2501": "-", "\u2e3a": "-",
    "\u2e3b": "-", "「": "'", "」": "'",
}
_REPLACE_PATTERN = re.compile("|".join(re.escape(p) for p in _REPLACE_MAP))
_PUNCT_CLEANUP = re.compile(
    r"[^\u3040-\u309F\u30A0-\u30FF\u4E00-\u9FFF\u3400-\u4DBF\u3005"
    r"\u0041-\u005A\u0061-\u007A\uFF21-\uFF3A\uFF41-\uFF5A\u0370-\u03FF\u1F00-\u1FFF"
    + "".join(PUNCTUATIONS)
    + r"]+"
)
_CURRENCY_MAP = {"$": "ドル", "¥": "円", "£": "ポンド", "€": "ユーロ"}
_CURRENCY_PATTERN = re.compile(r"([$¥£€])([0-9.]*[0-9])")
_NUMBER_PATTERN = re.compile(r"[0-9]+(\.[0-9]+)?")
_NUMBER_SEP_PATTERN = re.compile(r"[0-9]{1,3}(,[0-9]{3})+")

_A1_PAT = re.compile(r"/A:([0-9\-]+)\+")
_A2_PAT = re.compile(r"\+(\d+)\+")
_A3_PAT = re.compile(r"\+(\d+)/")
_E3_PAT = re.compile(r"!(\d+)_")
_F1_PAT = re.compile(r"/F:(\d+)_")
_P3_PAT = re.compile(r"\-(.*?)\+")
_KATA_PAT = re.compile(r"[\u30A0-\u30FF]+")
_MORA_PAT = re.compile("|".join(map(re.escape, sorted(MORA_KATA_TO_PHONEMES.keys(), key=len, reverse=True))))
_LONG_PAT = re.compile(r"(\w)(ー*)")


def replace_punctuation(text: str) -> str:
    replaced = _REPLACE_PATTERN.sub(lambda x: _REPLACE_MAP[x.group()], text)
    return _PUNCT_CLEANUP.sub("", replaced)


def normalize_text(text: str) -> str:
    res = unicodedata.normalize("NFKC", text)
    res = _NUMBER_SEP_PATTERN.sub(lambda m: m[0].replace(",", ""), res)
    res = _CURRENCY_PATTERN.sub(lambda m: m[2] + _CURRENCY_MAP.get(m[1], m[1]), res)
    res = _NUMBER_PATTERN.sub(lambda m: num2words(m[0], lang="ja"), res)
    res = res.replace("~", "ー").replace("～", "ー").replace("〜", "ー")
    res = replace_punctuation(res)
    return res.replace("\u3099", "").replace("\u309a", "")


def _num_feat(pat: re.Pattern[str], s: str) -> int:
    m = pat.search(s)
    return int(m.group(1)) if m else -50


def _g2p_prosody(text: str) -> list[str]:
    labels = pyopenjtalk.make_label(pyopenjtalk.run_frontend(text))
    n_total = len(labels)
    phones: list[str] = []
    for n, lab in enumerate(labels):
        m = _P3_PAT.search(lab)
        if not m:
            continue
        p3 = m.group(1)
        if p3 in "AEIOU":
            p3 = p3.lower()
        if p3 == "sil":
            if n == 0:
                phones.append("^")
            elif n == n_total - 1:
                e3 = _num_feat(_E3_PAT, lab)
                phones.append("?" if e3 == 1 else "$")
            continue
        if p3 == "pau":
            phones.append("_")
            continue
        phones.append(p3)
        a1 = _num_feat(_A1_PAT, lab)
        a2 = _num_feat(_A2_PAT, lab)
        a3 = _num_feat(_A3_PAT, lab)
        f1 = _num_feat(_F1_PAT, lab)
        a2_next = _num_feat(_A2_PAT, labels[n + 1]) if n + 1 < n_total else -50
        if a3 == 1 and a2_next == 1 and p3 in "aeiouAEIOUNcl":
            phones.append("#")
        elif a1 == 0 and a2_next == a2 + 1 and a2 != f1:
            phones.append("]")
        elif a2 == 1 and a2_next == 2:
            phones.append("[")
    return phones


def _fix_tone(phrase: list[tuple[str, int]]) -> list[tuple[str, int]]:
    vals = {t for _, t in phrase}
    if not vals or vals == {0} or vals == {0, 1}:
        return phrase
    if vals == {-1, 0}:
        return [(p, 0 if t == -1 else 1) for p, t in phrase]
    return [(p, 1 if t > 0 else 0) for p, t in phrase]


def _g2phone_tone_wo_punct(text: str) -> list[tuple[str, int]]:
    prosodies = _g2p_prosody(text)
    result: list[tuple[str, int]] = []
    current: list[tuple[str, int]] = []
    tone = 0
    for letter in prosodies:
        if letter == "^":
            continue
        if letter in ("$", "?", "_", "#"):
            result.extend(_fix_tone(current))
            current = []
            tone = 0
        elif letter == "[":
            tone += 1
        elif letter == "]":
            tone -= 1
        else:
            if letter == "cl":
                letter = "q"
            current.append((letter, tone))
    if current:
        result.extend(_fix_tone(current))
    return result


def text_to_sep_kata(norm_text: str) -> tuple[list[str], list[str]]:
    parsed = pyopenjtalk.run_frontend(norm_text)
    sep_text: list[str] = []
    sep_kata: list[str] = []
    for parts in parsed:
        word = replace_punctuation(parts["string"])
        yomi = parts["pron"].replace("’", "")
        if not yomi:
            continue
        if yomi == "、":
            yomi = word if set(word).issubset(set(PUNCTUATIONS)) else "'" * max(1, len(word))
        elif yomi == "？":
            yomi = "?"
        sep_text.append(word)
        sep_kata.append(yomi)
    return sep_text, sep_kata


def _kata_to_phonemes(text: str) -> list[str]:
    if set(text).issubset(set(PUNCTUATIONS)):
        return list(text)
    if _KATA_PAT.fullmatch(text) is None:
        return ["'"]
    def _mora(m: re.Match[str]) -> str:
        c, v = MORA_KATA_TO_PHONEMES[m.group()]
        return f" {v}" if c is None else f" {c} {v}"
    spaced = _MORA_PAT.sub(_mora, text)
    spaced = _LONG_PAT.sub(lambda m: m.group(1) + (" " + m.group(1)) * len(m.group(2)), spaced)
    return spaced.strip().split(" ")


def _handle_long(sep_phonemes: list[list[str]]) -> list[list[str]]:
    for i in range(len(sep_phonemes)):
        if not sep_phonemes[i]:
            continue
        if sep_phonemes[i][0] == "ー":
            if i != 0 and sep_phonemes[i - 1] and sep_phonemes[i - 1][-1] in VOWELS:
                sep_phonemes[i][0] = sep_phonemes[i - 1][-1]
            else:
                sep_phonemes[i][0] = "-"
        if "ー" in sep_phonemes[i]:
            for j in range(len(sep_phonemes[i])):
                if sep_phonemes[i][j] == "ー":
                    sep_phonemes[i][j] = sep_phonemes[i][j - 1][-1] if j > 0 else "-"
    return sep_phonemes


def _align_tones(phones_with_punct: list[str], phone_tones: list[tuple[str, int]]) -> list[tuple[str, int]]:
    result: list[tuple[str, int]] = []
    idx = 0
    for phone in phones_with_punct:
        if idx >= len(phone_tones):
            result.append((phone, 0))
        elif phone == phone_tones[idx][0]:
            result.append((phone, phone_tones[idx][1]))
            idx += 1
        elif phone in PUNCTUATIONS:
            result.append((phone, 0))
        else:
            result.append((phone, 0))
    return result


def _distribute_phone(n_phone: int, n_word: int) -> list[int]:
    if n_word <= 0:
        return []
    counts = [0] * n_word
    for _ in range(n_phone):
        idx = counts.index(min(counts))
        counts[idx] += 1
    return counts


def intersperse(items: list[int], item: int) -> list[int]:
    result = [item] * (len(items) * 2 + 1)
    result[1::2] = items
    return result


def prepare_jp_inputs(text: str, add_blank: bool = True) -> tuple[str, list[int], list[int], list[int], list[int]]:
    norm_text = normalize_text(text)
    if not norm_text:
        return "", [], [], [], []
    phone_tones_wo = _g2phone_tone_wo_punct(norm_text)
    sep_text, sep_kata = text_to_sep_kata(norm_text)
    sep_phonemes = _handle_long([_kata_to_phonemes(k) for k in sep_kata])
    phone_w_punct = [p for sub in sep_phonemes for p in sub]
    aligned = _align_tones(phone_w_punct, phone_tones_wo)

    # JP-Extra's DeBERTa represents Japanese as one token per character.
    word2ph: list[int] = []
    for word, phs in zip(sep_text, sep_phonemes):
        word2ph.extend(_distribute_phone(len(phs), len(word)))

    aligned = [("_", 0)] + aligned + [("_", 0)]
    word2ph = [1] + word2ph + [1]

    phones = [SYMBOL_TO_ID.get(p, SYMBOL_TO_ID["UNK"]) for p, _ in aligned]
    tones = [t + JP_TONE_START for _, t in aligned]
    lang_ids = [JP_LANGUAGE_ID] * len(phones)

    if add_blank:
        phones = intersperse(phones, 0)
        tones = intersperse(tones, 0)
        lang_ids = intersperse(lang_ids, 0)
        word2ph = [w * 2 for w in word2ph]
        word2ph[0] += 1

    bert_text = "".join(sep_text)
    return bert_text, phones, tones, lang_ids, word2ph
