# -*- coding: utf-8 -*-
"""查机械手程序有没有写坏。报出来的要回原文核，不一定都是毛病。
用法：python 工具/检查程序.py 程序文件夹 回原程序名（例如 init2、init_2）
**查不出两边互等**，互等看 动作码对照.md。
查：IF / WHILE 配对；GOTO 的标签；CALL 的程序；变量有没有定义；永远走不到的超时报警；步骤号在回原里有没有对应的一支。"""
import os, re, sys

def rd(p): return open(p, encoding='utf-8-sig').read().replace('\r\n', '\n').split('\n')
def code(p): return [(i, s) for i, l in enumerate(rd(p)) for s in [l.strip()] if i and s and not s.startswith(('--', '//', '/*'))]

def main(d, home):
    bad = []; P = lambda *a: bad.append(' '.join(map(str, a)))
    prog = {f[:-4]: code(os.path.join(d, f)) for f in os.listdir(d) if f.endswith('.erp')}; live, todo = [], ['main']
    if home not in prog: raise SystemExit('没有这个回原程序：' + home)
    while todo:
        x = todo.pop(0)
        if x in live: continue
        if x not in prog: P('CALL / RUN 的程序不在：', x); continue
        live.append(x); todo += [m.group(1) for _, s in prog[x] for m in [re.match(r'(?:CALL|RUN)\s+(\w+)', s)] if m]
    print('会跑的程序：', '、'.join(live)); print('不会跑的：', '、'.join(sorted(set(prog) - set(live))) or '没有')
    names = set()
    for f in os.listdir(d):
        if f.endswith('.erd'): names |= {(f[:-4], m.group(1)) for l in rd(os.path.join(d, f)) for m in [re.match(r'(\w+)(?:\[\d+\])?=\{', l)] if m}
    for x in live:
        st, lab, go, n = [], {}, [], 0
        for i, s in prog[x]:
            if re.match(r'(IF|WHILE)\b', s): n += 1; st.append((s.split()[0], n, i))
            elif s in ('ENDIF', 'ENDWHILE'):
                if not st or st[-1][0] != s[3:]: P(x, '%04d' % i, s, '没有对应的开头')
                else: st.pop()
            m = re.match(r'(\w+):$', s)
            if m:
                if m.group(1) in lab: P(x, '%04d' % i, '标签重名', m.group(1))
                lab[m.group(1)] = [q[1] for q in st]
            m = re.match(r'GOTO\s+(\w+)', s)
            if m: go.append((i, m.group(1), [q[1] for q in st]))
            for k, v in re.findall(r'\bt_([pl])\.(\w+)', s):
                if (('prjglobal' if k == 'p' else x), v) not in names: P(x, '%04d' % i, '变量没定义：t_%s.%s' % (k, v))
        for q in st: P(x, '%04d' % q[2], q[0], '没有结尾')
        for i, l, at in go:
            if l not in lab: P(x, '%04d' % i, 'GOTO 的标签不在：', l)
            elif lab[l] != at[:len(lab[l])]: P(x, '%04d' % i, 'GOTO 从外面跳进 IF / WHILE：', l)
        L = prog[x]
        for (i, s), (_, t) in zip(L, L[1:]):
            m = re.match(r'Wait\w+\{.*\bT=0\b.*Ret=([\w.]+)\}', s)
            if m and re.match(r'IF ' + re.escape(m.group(1)) + r'\.value ~= 0', t): P(x, '%04d' % i, '一直等（T=0），后面的超时报警走不到')
    cond = [s for _, s in prog[home] if re.match(r'(IF|ELSIF)\b', s)]
    def has(v, n):
        for c in cond:
            for part in c.split(' or '):
                q = re.findall(re.escape(v) + r'\.value (==|>=|<=|>|<) (\d+)', part)
                if q and all({'==': n == int(b), '>=': n >= int(b), '<=': n <= int(b), '>': n > int(b), '<': n < int(b)}[a] for a, b in q): return True
    used = {}
    for x in live:
        for i, s in prog[x]:
            m = re.match(r'(t_[pg]\.INT_\w+)\.value = (\d+)$', s)
            if m and m.group(2) != '0': used.setdefault(m.group(1), {}).setdefault(int(m.group(2)), []).append('%s %04d' % (x, i))
    print('\n步骤号在回原 %s 里有没有对应的一支：' % home)
    for v in sorted(used):
        if not any(v in c for c in cond): print('  %s：回原不看它' % v[4:]); continue
        miss = {n: w for n, w in sorted(used[v].items()) if not has(v, n)}
        print('  %s：用了 %d 个号，%s' % (v[4:], len(used[v]), '都有' if not miss else '没有的：' + '；'.join('%d（%s）' % (n, '、'.join(w[:2])) for n, w in miss.items())))
    print('\n要看的 %d 条：' % len(bad)); print('\n'.join('  ' + b for b in bad))

if __name__ == '__main__':
    if len(sys.argv) != 3: raise SystemExit(__doc__)
    main(*sys.argv[1:])
