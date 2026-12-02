"""UI v0.2 색 치환(2026-12-03): 옛 보라·나무·금색 크롬 색을 디자인 시스템 토큰 값으로 바꾼다.
의미 색(속성 보라·파랑, 등급색, 지도 지형색)은 건드리지 않는다. 사용: python tools/ui_palette_v02.py 파일...
"""
import re
import sys

MAP = {
    # 배경
    "13111a": "1b1e1d", "15131b": "1b1e1d", "17151d": "1b1e1d", "1b1822": "1b1e1d", "1d1a24": "1b1e1d",
    "1e1a24": "1b1e1d", "0f0d14": "1b1e1d", "17151f": "1b1e1d", "1d1a23": "1b1e1d",
    # 패널
    "221d29": "272c29", "262030": "272c29", "2a2530": "272c29", "2b2734": "272c29", "2c2534": "272c29",
    "29232d": "1f2321", "1f1a14": "272c29", "23202a": "2f3531", "39303b": "363d38",
    # 카드·버튼
    "3a3240": "2f3531", "4a4050": "49504a", "453b45": "49504a", "3a3020": "3a3a2f", "4a3c26": "403f33",
    "453a32": "3a3a2f",
    # 테두리
    "5d503d": "49504a", "49404a": "49504a", "5d5866": "6c736b", "6b5e48": "49504a", "7a5a33": "49504a",
    "302b35": "363d38",
    # 글자
    "ded8cb": "deded4", "c8c1d2": "deded4", "8f8798": "a1a99e", "77717c": "6c736b",
    # 강조
    "b89b65": "c1af87", "e7c98a": "c1af87", "f0c890": "c1af87", "f4dfac": "c1af87", "e8b07a": "c1af87",
    # 정상·위험
    "7fae62": "8ea578", "8fd18b": "8ea578", "668553": "8ea578",
    "f0b0a6": "cc8a7e", "e8907a": "cc8a7e", "c98a6a": "cc8a7e", "d45a4a": "cc8a7e", "c0574a": "cc8a7e",
    "c9483d": "cc8a7e",
}

PATTERN = re.compile(r'Color\("([0-9a-fA-F]{6})"\)')


def convert(text: str) -> tuple[str, int]:
    count = 0

    def sub(match: re.Match) -> str:
        nonlocal count
        new = MAP.get(match.group(1).lower())
        if new is None:
            return match.group(0)
        count += 1
        return 'Color("%s")' % new

    return PATTERN.sub(sub, text), count


if __name__ == "__main__":
    for path in sys.argv[1:]:
        with open(path, encoding="utf-8") as handle:
            text = handle.read()
        text, count = convert(text)
        with open(path, "w", encoding="utf-8", newline="") as handle:
            handle.write(text)
        print(path, count)
