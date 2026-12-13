#!/usr/bin/env python3
"""Tiny static checker for Windows PowerShell 5.1 scripts (no PowerShell available here).

Checks: ASCII-only, balanced (), {}, [] outside strings/comments, terminated strings,
no PowerShell-7-only syntax (&&, ||, ??, ?., ternary), no smart quotes.
"""
import re
import sys


def lint(path):
    src = open(path, "rb").read()
    if src.startswith(b"\xef\xbb\xbf"):
        src = src[3:]
    problems = []
    try:
        text = src.decode("ascii")
    except UnicodeDecodeError as e:
        problems.append(f"non-ASCII byte at offset {e.start}")
        text = src.decode("utf-8", "replace")
    if text.startswith("\ufeff"):
        text = text[1:]
    stack = []
    i, n, line = 0, len(text), 1
    pairs = {")": "(", "}": "{", "]": "["}
    code_chars = []  # code outside strings/comments, for operator scanning

    def push(ch):
        stack.append((ch, line))

    while i < n:
        c = text[i]
        if c == "\n":
            line += 1
            code_chars.append(c)
            i += 1
            continue
        if text.startswith("<#", i):
            j = text.find("#>", i + 2)
            if j < 0:
                problems.append(f"line {line}: unterminated block comment")
                break
            line += text.count("\n", i, j)
            i = j + 2
            continue
        if c == "#":
            j = text.find("\n", i)
            i = n if j < 0 else j
            continue
        if c == "'":
            j = i + 1
            while True:
                k = text.find("'", j)
                if k < 0:
                    problems.append(f"line {line}: unterminated single-quoted string")
                    return problems
                if text.startswith("''", k):
                    j = k + 2
                    continue
                break
            line += text.count("\n", i, k)
            code_chars.append("''")
            i = k + 1
            continue
        if c == '"':
            j = i + 1
            depth = 0
            while j < n:
                ch = text[j]
                if ch == "`":
                    j += 2
                    continue
                if text.startswith("$(", j):
                    depth += 1
                    j += 2
                    continue
                if ch == ")" and depth > 0:
                    depth -= 1
                    j += 1
                    continue
                if ch == '"' and depth == 0:
                    if text.startswith('""', j):
                        j += 2
                        continue
                    break
                j += 1
            if j >= n:
                problems.append(f"line {line}: unterminated double-quoted string")
                return problems
            line += text.count("\n", i, j)
            code_chars.append('""')
            i = j + 1
            continue
        if c in "({[":
            push(c)
        elif c in ")}]":
            if not stack or stack[-1][0] != pairs[c]:
                problems.append(f"line {line}: unbalanced '{c}' (open: {stack[-1] if stack else None})")
            else:
                stack.pop()
        code_chars.append(c)
        i += 1
    for ch, ln in stack:
        problems.append(f"line {ln}: '{ch}' never closed")
    code = "".join(code_chars)
    for ln_no, ln in enumerate(code.split("\n"), 1):
        if re.search(r"&&|\|\||\?\?|\?\.", ln):
            problems.append(f"code line ~{ln_no}: PowerShell 7-only operator: {ln.strip()[:80]}")
        if re.search(r"\s\?\s.*\s:\s", ln) and "::" not in ln:
            problems.append(f"code line ~{ln_no}: possible ternary operator: {ln.strip()[:80]}")
    for m in re.finditer("[\u2018\u2019\u201c\u201d\u2013\u2014]", text):
        problems.append(f"smart quote/dash at offset {m.start()}")
    return problems


if __name__ == "__main__":
    bad = 0
    for p in sys.argv[1:]:
        probs = lint(p)
        print(f"{p}: {'OK' if not probs else str(len(probs)) + ' problem(s)'}")
        for pr in probs:
            print("   -", pr)
        bad += bool(probs)
    sys.exit(1 if bad else 0)
