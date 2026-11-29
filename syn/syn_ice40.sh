#!/usr/bin/env bash
# Синтез для Lattice iCE40HX1K-TQ144: Yosys (+ghdl-плагін) і розміщення nextpnr-ice40
set -e
cd "$(dirname "$0")"
yosys -m ghdl -p "ghdl --std=08 ../src/i2c_tick_gen.vhd ../src/i2c_tx.vhd ../src/i2c_rx.vhd ../src/i2c_master.vhd -e i2c_master; synth_ice40 -top i2c_master -json i2c.json; stat" | tee yosys.log
nextpnr-ice40 --hx1k --package tq144 --json i2c.json --freq 12 --seed 1 2>&1 | tee nextpnr.log
