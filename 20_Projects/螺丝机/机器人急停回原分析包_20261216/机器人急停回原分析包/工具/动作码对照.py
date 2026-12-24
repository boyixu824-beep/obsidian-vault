# -*- coding: utf-8 -*-
"""列出每个动作码：PLC 哪段第几步发、哪一行等回码，机械手哪一行认。查互等、丢码先看它。
用法：python 工具/动作码对照.py PLC文件夹 左机文件夹 右机文件夹 [输出.md]
PLC 行号是 .mnm 文件行号；机械手行号是示教器行号（文件行号 - 1）。只看没屏蔽的行。"""
import os, re, sys
from collections import defaultdict

def rd(p): return open(p, encoding='utf-8-sig').read().split('\n')

def live(d):
    """从 main 顺着 CALL / RUN 找会跑的程序"""
    out, todo = [], ['main']
    while todo:
        x = todo.pop(0); p = os.path.join(d, x + '.erp')
        if x in out or not os.path.exists(p): continue
        out.append(x)
        todo += [m.group(1) for l in rd(p) for m in [re.match(r'\s*(?:CALL|RUN)\s+(\w+)', l)] if m]
    return out

def plc(d):
    w, b = defaultdict(list), defaultdict(list)
    for f in sorted(os.listdir(d)):
        if not f.endswith('.mnm'): continue
        step = '?'
        for i, l in enumerate(rd(os.path.join(d, f)), 1):
            if re.match(r'(LD|LDP)\b', l): pass
            m = re.match(r'(?:AND|LD)= \S*工位自动步\[#\d+\] #(\d+)', l) or re.match(r'(?:AND|LD)= \S*自动步 #(\d+)', l)
            if m: step = m.group(1)
            m = re.match(r'MOV #(\d+) ([左右])机器人输出变量\[#17\]', l)
            if m and m.group(1) != '0': w[m.group(2), int(m.group(1))].append('%s 第%s步 %d行' % (f[:-4], step, i))
            m = re.match(r'(?:AND|LD|OR)= ([左右])机器人输入变量\[#17\] #(\d+)', l)
            if m: b[m.group(1), int(m.group(2))].append('%s 第%s步 %d行' % (f[:-4], step, i))
    return w, b

def robot(d):
    r = defaultdict(list)
    for p in live(d):
        for i, l in enumerate(rd(os.path.join(d, p + '.erp'))):
            s = l.strip()
            if s.startswith(('--', '//', '/*')) or 'DongZuo' not in s: continue
            for c in set(re.findall(r'(?<![A-Za-z_])t_p\.DongZuo\.value == (\d+)', s)): r[int(c)].append('%s %04d' % (p, i))
            m = re.search(r'DongZuo\.value >= (\d+) and t_p\.DongZuo\.value <= (\d+)', s)
            if m:
                for c in range(int(m.group(1)), int(m.group(2)) + 1): r[c].append('%s %04d' % (p, i))
    return r

def waits(d):
    """机械手每一句等码，各认哪几个"""
    o = []
    for p in live(d):
        for i, l in enumerate(rd(os.path.join(d, p + '.erp'))):
            s = l.strip(); c = [int(x) for x in re.findall(r't_p\.DongZuo\.value == (\d+)', s)]
            if s.startswith('WaitCondition') and c: o.append('| %s %04d | %s |' % (p, i, '、'.join(map(str, sorted(c)))))
    return o

def main(pd, ld, rdir, out=None):
    w, b = plc(pd); rb = {'左': robot(ld), '右': robot(rdir)}; L = ['# 动作码对照（工具生成，换了程序要重做）', '',
        '- PLC 行号是 `.mnm` 文件行号，机械手行号是示教器行号。',
        '- 同一个码有好几段在发：可能互相盖，看它们会不会同时走到那一步。',
        '- “没有”不一定是毛病：可能用变量发、用数组发，或者这个码没用到。要回原文核。']
    cell = lambda a: '<br>'.join(a) if a else '没有'
    for s in '左右':
        L += ['', '## %s机' % s, '', '| 码 | PLC 在哪发 | PLC 在哪等回码 | 机械手哪一行认 |', '|---|---|---|---|']
        for c in sorted({k[1] for k in list(w) + list(b) if k[0] == s} | (set(rb[s]) - {0})):
            if c: L.append('| %d | %s | %s | %s |' % (c, cell(w[s, c]), cell(b[s, c]), cell(rb[s][c])))
    for s, q in (('左', ld), ('右', rdir)):
        L += ['', '## %s机每一句等码，各认哪几个' % s, '', '停在这一句时，PLC 发的码要是不在右边，就是互等。几个位置写法差不多、认的码却不一样的，先怀疑。', '', '| 停在哪 | 认哪几个码 |', '|---|---|'] + waits(q)
    t = '\n'.join(L) + '\n'
    open(out, 'w', encoding='utf-8', newline='\n').write(t) if out else print(t)

if __name__ == '__main__':
    if len(sys.argv) not in (4, 5): raise SystemExit(__doc__)
    main(*sys.argv[1:])
