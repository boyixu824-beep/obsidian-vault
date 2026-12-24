# -*- coding: utf-8 -*-
"""比较两版机械手程序，按“运动 / 信号和判断 / 其他 / 点位 / 变量”分开列。
用法：python 工具/比较程序.py 旧文件夹 新文件夹
行号是新文件的示教器行号；只在旧文件里有的，行号是旧文件的。"""
import difflib, os, re, sys

MOVE = re.compile(r'^(Mov\w+|SetOverRide|GetCur\w+)\{'); SIG = re.compile(r'^(IF|ELSIF|ELSE|ENDIF|WHILE|ENDWHILE|GOTO|CALL|RUN|Wait\w*|Set\w+|Pulse\w+|\w+:$|t_[pgl]\.)')
STATE = re.compile(r'(riseSts|downSts)=\w+,?|(?<=port=)(\d+),value=\d+')

def rd(p): return [l.rstrip() for l in open(p, encoding='utf-8-sig').read().replace('\r\n', '\n').split('\n')]
def kind(s):
    s = s.strip()
    return '屏蔽' if s.startswith(('--', '//', '/*')) else '运动' if MOVE.match(s) else '信号' if SIG.match(s) else '其他'
def var(p):
    d = {}
    for l in rd(p):
        m = re.match(r'^(\w+(?:\[\d+\])?)=(\{.*)$', l)
        if m: d[m.group(1)] = re.sub(STATE, lambda x: x.group(2) or '', m.group(2))
    return d

def main(a, b):
    fa, fb = ({f for f in os.listdir(d) if f.endswith(('.erp', '.erd'))} for d in (a, b)); n = 0
    for f in sorted(fa ^ fb): print('只在%s里有：%s' % ('旧' if f in fa else '新', f)); n += 1
    for f in sorted(x for x in fa & fb if x.endswith('.erp')):
        x, y = rd(os.path.join(a, f)), rd(os.path.join(b, f)); out = []
        for t, i, j, k, l in difflib.SequenceMatcher(None, x, y, False).get_opcodes():
            if t == 'equal': continue
            out += ['  - %04d [%s] %s' % (q, kind(x[q]), x[q].strip()) for q in range(i, j) if x[q].strip()]
            out += ['  + %04d [%s] %s' % (q, kind(y[q]), y[q].strip()) for q in range(k, l) if y[q].strip()]
        if out:
            mv = sum('[运动]' in o for o in out); n += len(out)
            print('\n## %s：%d 行有变，其中运动行 %d' % (f, len(out), mv)); print('\n'.join(out))
    for f in sorted(x for x in fa & fb if x.endswith('.erd')):
        x, y = var(os.path.join(a, f)), var(os.path.join(b, f)); out = []
        for k in sorted(set(x) | set(y)):
            if x.get(k) == y.get(k): continue
            v = y.get(k) or x[k]; pt = re.search(r'_type="(\w+)"', v); t = '点位' if pt and 'POS' in pt.group(1) else '变量'
            s = lambda z: '（没有）' if z is None else (' '.join('%s=%.1f' % (c, float(q)) for c, q in re.findall(r'\b(d?[xyzabc])=(-?[\d.]+)', z)) if t == '点位' else (re.search(r'value=([^,}]+)', z) or [0, z[:60]])[1])
            out.append('  [%s] %s：%s → %s' % (t, k, s(x.get(k)), s(y.get(k))))
        if out: n += len(out); print('\n## %s：%d 个有变' % (f, len(out))); print('\n'.join(out))
    print('\n一共 %d 处。' % n if n else '两份一样。')

if __name__ == '__main__':
    if len(sys.argv) != 3: raise SystemExit(__doc__)
    main(*sys.argv[1:])
