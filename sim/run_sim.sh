#!/usr/bin/env bash
# Симуляція I2C Master у GHDL: компіляція, прогін тестбенча, дамп осцилограм
set -e
cd "$(dirname "$0")"
ghdl -a --std=08 ../src/i2c_tick_gen.vhd ../src/i2c_tx.vhd ../src/i2c_rx.vhd \
                 ../src/i2c_master.vhd ../tb/tb_i2c_master.vhd
ghdl -e --std=08 tb_i2c_master
ghdl -r --std=08 tb_i2c_master --vcd=i2c.vcd --wave=i2c.ghw --stop-time=3ms | tee run.log
python3 i2c_timing.py i2c.vcd | tee timing.txt
