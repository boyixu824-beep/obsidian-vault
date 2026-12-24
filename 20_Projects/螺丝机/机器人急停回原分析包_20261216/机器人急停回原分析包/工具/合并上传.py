# -*- coding: utf-8 -*-
"""把规则、每台机械手、每套 PLC 各合并成一个文件，给网页版 Gemini 上传用。在本文件夹根目录跑：python 工具/合并上传.py"""
import os, re
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); O = os.path.join(R, '网页版上传'); J = os.path.join
rd = lambda p: open(p, encoding='utf-8-sig').read().replace('\r\n', '\n').rstrip('\n')
def wr(n, t):
    open(J(O, n), 'w', encoding='utf-8', newline='\n').write(t + '\n'); print('%-34s %5d KB' % (n, len(t.encode()) // 1024))

def main():
    os.makedirs(O, exist_ok=True)
    for f in os.listdir(O): os.remove(J(O, f))
    t = [rd(J(R, 'GEMINI.md'))]; g = J(R, '规则与方法')
    t += [rd(J(g, f)) for f in sorted(os.listdir(g))]
    s = J(R, '.gemini', 'skills'); t += ['# 技能：%s\n\n%s' % (d, re.sub(r'^---.*?---\n', '', rd(J(s, d, 'SKILL.md')), flags=re.S)) for d in sorted(os.listdir(s))]
    wr('0_规则和方法.md', '\n\n---\n\n'.join(t)); m = J(R, '资料', '机械手'); p = J(R, '资料', 'PLC')
    for d in sorted(os.listdir(m)):
        for v in sorted(os.listdir(J(m, d))):
            q = J(m, d, v)
            if not os.path.isdir(q): continue
            o = ['%s　%s\n程序每行前面的 4 位数是示教器行号。行首 -- 是屏蔽的行。' % (d, v)]; fs = sorted(os.listdir(q), key=lambda f: (f != 'main.erp', f.endswith('.erd'), f))
            for f in fs:
                x = rd(J(q, f))
                if not x: continue
                o.append('==== %s ====\n%s' % (f, '\n'.join('%04d  %s' % (i, l) for i, l in enumerate(x.split('\n')) if i) if f.endswith('.erp') else re.sub(r'(,a\d+=0\.000000)+', '', x)))
            wr('机械手_%s_%s.txt' % (d, v), '\n\n'.join(o))
    for d in sorted(os.listdir(p)):
        for v in sorted(os.listdir(J(p, d))):
            q = J(p, d, v)
            if not os.path.isdir(q): continue
            o = ['%s PLC　%s\n每行前面的数是 .mnm 文件行号。; 开头的大段是会跑的 ST 程序。' % (d, v)]
            for f in sorted(os.listdir(q)):
                x = rd(J(q, f)); o.append('==== %s ====\n%s' % (f, '\n'.join('%d  %s' % (i, l) for i, l in enumerate(x.split('\n'), 1)) if f.endswith('.mnm') else x))
            if os.path.exists(J(p, d, '动作码对照.md')): o.insert(1, rd(J(p, d, '动作码对照.md')))
            wr('PLC_%s_%s.txt' % (d, v), '\n\n'.join(o))

if __name__ == '__main__': main()
