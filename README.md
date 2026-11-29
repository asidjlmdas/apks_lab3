# apks_lab3 — I2C Master (VHDL)

Лабораторна робота №3 з дисципліни «Автоматизоване проектування комп'ютерних систем».
Тема: розробка та верифікація послідовних комунікаційних протоколів на ПЛІС.
Виконав: ст. гр. КІ-408 Шевчук Д.О. Варіант 23: **I2C, VHDL**.

I2C Master (Standard mode, 100 кГц, 7-бітна адреса, один байт за транзакцію: запис і читання).
Цільова ПЛІС: Lattice iCE40HX1K-TQ144, тактовий сигнал 12 МГц.

## Структура

| Шлях | Вміст |
|---|---|
| `src/` | `i2c_tick_gen`, `i2c_tx`, `i2c_rx`, `i2c_master` (VHDL-2008) |
| `tb/` | самоперевірний тестбенч `tb_i2c_master` з моделлю Slave (адреса 0x3C) |
| `sim/` | `run_sim.sh` (GHDL), `i2c_timing.py` (часові параметри з VCD), `sim_log.txt`, `timing.txt` |
| `syn/` | `syn_ice40.sh` (Yosys + nextpnr-ice40), `yosys.log`, `nextpnr.log` |
| `docs/img/` | діаграма станів і осцилограми GTKWave |

## Запуск

```bash
./sim/run_sim.sh     # симуляція + аналіз часових параметрів (потрібні ghdl, python3)
./syn/syn_ice40.sh   # синтез (потрібні yosys, ghdl-yosys-plugin, nextpnr-ice40)
```

## Результати

- Тестбенч: 4 тести, 13 перевірок, усі PASS.
- Часові параметри шини відповідають Standard mode (`sim/timing.txt`).
- Синтез: 112 LC з 1280 (81 LUT4, 51 DFF), Fmax = 159,69 МГц (seed 1).
