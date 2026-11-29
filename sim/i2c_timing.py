#!/usr/bin/env python3
"""Вимірювання часових параметрів I2C за VCD-файлом симуляції (GHDL).
Використання: python3 i2c_timing.py i2c.vcd
Порівнює виміряні значення з мінімумами Standard mode (100 кГц) зі специфікації I2C."""
import sys

def load(path):
    ids, scope, t, ev = {}, [], 0, {}
    for line in open(path):
        l = line.strip()
        if l.startswith('$scope'):   scope.append(l.split()[2])
        elif l.startswith('$upscope'): scope.pop()
        elif l.startswith('$var') and scope and scope[-1] == 'tb_i2c_master':
            p = l.split(); ids[p[3]] = p[4]
        elif l.startswith('#'):      t = int(l[1:])
        elif l and l[0] in '01xzuwlhH-' and len(l) > 1 and l[1:] in ids:
            ev.setdefault(ids[l[1:]], []).append((t, '1' if l[0] in '1hH' else '0'))
    return ev

def edges(ev, name, rising):
    s, out = ev[name], []
    for (t, v), (_, v0) in zip(s[1:], s[:-1]):
        if v != v0 and (v == '1') == rising: out.append(t)
    return out

def level_at(ev, name, t):
    v = '1'
    for tt, x in ev[name]:
        if tt > t: break
        v = x
    return v

def main(path):
    US = 1e9                                   # у VCD крок 1 фс
    ev = load(path)
    scl_r, scl_f = edges(ev, 'scl', True), edges(ev, 'scl', False)
    sda_f, sda_r = edges(ev, 'sda', False), edges(ev, 'sda', True)
    starts = [t for t in sda_f if level_at(ev, 'scl', t) == '1']
    stops  = [t for t in sda_r if level_at(ev, 'scl', t) == '1']
    t0 = starts[0]
    r = [t for t in scl_r if t > t0][:5]
    f = [t for t in scl_f if t > t0][:6]
    rows = []
    rows.append(('Період SCL', (r[1] - r[0]) / US, '10.0 (100 кГц)', 'номінал'))
    rows.append(('t_HIGH (SCL=1)', (f[1] - r[0]) / US, '>= 4.0', 'min'))
    rows.append(('t_LOW (SCL=0)', (r[1] - f[1]) / US, '>= 4.7', 'min'))
    rows.append(('t_HD;STA (START -> спад SCL)', ([t for t in scl_f if t > t0][0] - t0) / US, '>= 4.0', 'min'))
    st = stops[0]; rr = [t for t in scl_r if t < st][-1]
    rows.append(('t_SU;STO (зріз SCL -> STOP)', (st - rr) / US, '>= 4.0', 'min'))
    # t_BUF: найкоротший проміжок STOP -> наступний START за останнім виміряним
    gaps = [b - a for a, b in zip(stops, starts[1:])]
    rows.append(('t_BUF (STOP -> наступний START), мін. у симуляції', min(gaps) / US, '>= 4.7', 'min'))
    viol = sum(1 for t in sda_f + sda_r
               if level_at(ev, 'scl', t) == '1' and t not in starts and t not in stops)
    limits = {'t_HIGH': 4.0, 't_LOW': 4.7, 't_HD;STA': 4.0, 't_SU;STO': 4.0, 't_BUF': 4.7}
    print(f"{'Параметр':58s} {'Виміряно, мкс':>14s} {'Вимога, мкс':>16s}  Результат")
    for name, val, req, kind in rows:
        key = next((k for k in limits if name.startswith(k)), None)
        ok = '' if key is None else ('OK' if val + 1e-6 >= limits[key] else 'ПОРУШЕННЯ')
        print(f"{name:58s} {val:14.3f} {req:>16s}  {ok}")
    print(f"Зміни SDA при SCL=1 поза START/STOP: {viol}")
    print("START:", len(starts), "STOP:", len(stops))

if __name__ == '__main__':
    main(sys.argv[1])
