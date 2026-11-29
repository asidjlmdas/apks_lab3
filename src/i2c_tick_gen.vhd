-- ============================================================================
--  i2c_tick_gen.vhd : генератор тактових стробів для I2C Master
--  Видає один імпульс (tick) тривалістю в 1 період clk кожні DIV тактів.
--  Частота стробів = 4 * SCL_HZ, тобто кожен біт на шині I2C складається
--  з чотирьох фаз (0..3) по чверті періоду SCL.
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;

entity i2c_tick_gen is
    generic (
        CLK_HZ : positive := 12_000_000;   -- частота системного тактового сигналу, Гц
        SCL_HZ : positive := 100_000       -- потрібна частота SCL, Гц (Standard mode)
    );
    port (
        clk  : in  std_logic;              -- системний такт
        rst  : in  std_logic;              -- синхронне скидання, активний рівень '1'
        tick : out std_logic               -- строб: 1 такт кожні (CLK_HZ / (4*SCL_HZ)) тактів
    );
end entity;

architecture rtl of i2c_tick_gen is
    constant DIV : positive := CLK_HZ / (SCL_HZ * 4);   -- 12e6/(100e3*4) = 30
    signal cnt : integer range 0 to DIV - 1 := 0;        -- лічильник тактів
begin
    process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                cnt  <= 0;
                tick <= '0';
            elsif cnt = DIV - 1 then
                cnt  <= 0;
                tick <= '1';
            else
                cnt  <= cnt + 1;
                tick <= '0';
            end if;
        end if;
    end process;
end architecture;
