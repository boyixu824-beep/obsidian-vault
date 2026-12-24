# -*- coding: utf-8 -*-
"""把 KV STUDIO 导出的助记符（.mnm，UTF-16）转成 UTF-8，AI 和普通编辑器才好读。
用法：python 工具/转码.py 导出的文件夹 输出文件夹
厂家功能块（伺服参数、Modbus）和回原没关系，不转。原文件不动。"""
import os, re, sys

def read_any(p):
    b = open(p, 'rb').read()
    for e in (('utf-16',) if b[:2] in (b'\xff\xfe', b'\xfe\xff') else ()) + ('utf-8-sig', 'gbk'):
        try: return b.decode(e).replace('\r\n', '\n')
        except UnicodeDecodeError: pass
    raise SystemExit('认不出编码：' + p)

def main(src, dst):
    os.makedirs(dst, exist_ok=True); n = 0; used = ''
    for f in sorted(os.listdir(src)):
        if not f.lower().endswith('.mnm') or re.match(r'(MC_.*PANAS|ModbusTCP)', f): continue
        t = re.sub(r'\b\d{1,3}(\.\d{1,3}){3}\b', '<IP>', read_any(os.path.join(src, f)))
        open(os.path.join(dst, f), 'w', encoding='utf-8', newline='\n').write(t); used += t; n += 1
    print('转了 %d 段程序' % n)
    # 变量表：只留程序里用到的全局变量；数组没写注释的只留第 0 个
    words = set(re.findall(r'[^\s,;:=()\[\]#+*/<>.]+', used))
    for f in os.listdir(src):
        if not f.lower().endswith('.txt'): continue
        rows = [l.split('\t') for l in read_any(os.path.join(src, f)).split('\n')]
        if not rows or rows[0][:2] != ['模块名', '变量名']: continue
        out = ['变量名,类型,地址,断电保持,注释']
        for r in rows[1:]:
            if len(r) > 8 and r[0] == '全局' and '.' not in r[1] and not r[1].startswith('_') and r[1].split('[')[0] in words and ('[' not in r[1] or r[1].endswith('[0]') or r[8]):
                out.append(','.join(x.replace(',', '，') for x in (r[1], r[2], r[3], '是' if r[5] == 'TRUE' else '否', r[8])))
        open(os.path.join(dst, '变量表.csv'), 'w', encoding='utf-8-sig', newline='\n').write('\n'.join(out) + '\n')
        print('变量表 %d 个' % (len(out) - 1))

if __name__ == '__main__':
    if len(sys.argv) != 3: raise SystemExit(__doc__)
    main(*sys.argv[1:])
