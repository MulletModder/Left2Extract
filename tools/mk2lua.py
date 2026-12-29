#!/usr/bin/env python3
"""Translate 3DS Maker (.3dsm) scripts to Lua 5.4.
.3dsm is already close to Lua; the differences handled here:
  fn -> function, != -> ~=, const X = v -> X = v,
  list literals [a, b] -> L{a, b} (0-based tables with an explicit length, see runtime.lua)
"""
import re, sys, os

TOK = re.compile(r'''
   (?P<comment>--[^\n]*)
 | (?P<string>"(?:\\.|[^"\\])*")
 | (?P<num>0x[0-9A-Fa-f]+|\d+\.\d*|\.\d+|\d+)
 | (?P<name>[A-Za-z_][A-Za-z_0-9]*)
 | (?P<op>\.\.|==|!=|<=|>=|[-+*/%<>=(),\[\]{}.:#])
 | (?P<ws>[ \t]+)
 | (?P<nl>\n)
 | (?P<other>.)
''', re.X)

def translate(src):
    out = []
    prev = None          # last significant token (type, text)
    stack = []           # bracket stack: 'list' or 'index'
    for m in TOK.finditer(src):
        k = m.lastgroup; t = m.group()
        if k == 'comment' or k == 'ws' or k == 'nl':
            out.append(t); continue
        if k == 'name':
            if t == 'fn': t = 'function'
        if k == 'op':
            if t == '!=': t = '~='
            elif t == '[':
                is_index = prev is not None and (prev[0] in ('name', 'string') or prev[1] in (']', ')', '}')) and prev[1] not in KEYWORDS
                stack.append('index' if is_index else 'list')
                t = '[' if is_index else 'L{'
            elif t == ']':
                kind = stack.pop() if stack else 'index'
                t = ']' if kind == 'index' else '}'
        out.append(t)
        if t != '':
            prev = (k, t)
        if t == 'const':
            pass
    s = ''.join(out)
    # a line-start "const" that the tokenizer could not see as line start
    s = re.sub(r'(?m)^(\s*)const\s+', r'\1', s)
    return s

KEYWORDS = {'and', 'or', 'not', 'return', 'then', 'do', 'else', 'elseif', 'if', 'while', 'in', 'local', 'function', 'end', 'until', 'repeat'}

if __name__ == '__main__':
    outdir = sys.argv[1]
    os.makedirs(outdir, exist_ok=True)
    for f in sys.argv[2:]:
        name = os.path.splitext(os.path.basename(f))[0]
        lua = translate(open(f).read())
        open(os.path.join(outdir, name + '.lua'), 'w').write(lua)
        print(name, len(lua))
