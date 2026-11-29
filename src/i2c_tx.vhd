-- ============================================================================
--  i2c_tx.vhd : передавач байта (Tx), зсувний регістр з лічильником бітів
--  Байт завантажується імпульсом load, після чого старший біт доступний
--  на виході bit_out. Імпульс shift зсуває регістр на один біт.
--  Вихід last = '1', коли на bit_out стоїть останній (8-й) біт байта.
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity i2c_tx is
    port (
        clk     : in  std_logic;                      -- системний такт
        rst     : in  std_logic;                      -- синхронне скидання
        load    : in  std_logic;                      -- імпульс: завантажити din
        shift   : in  std_logic;                      -- імпульс: перейти до наступного біта
        din     : in  std_logic_vector(7 downto 0);   -- байт для передачі
        bit_out : out std_logic;                      -- поточний біт (старший розряд регістра)
        last    : out std_logic                       -- '1' на останньому біті байта
    );
end entity;

architecture rtl of i2c_tx is
    signal sr  : std_logic_vector(7 downto 0) := (others => '1');  -- зсувний регістр
    signal cnt : unsigned(2 downto 0)         := (others => '0');  -- номер біта 0..7
begin
    process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                sr  <= (others => '1');
                cnt <= (others => '0');
            elsif load = '1' then
                sr  <= din;
                cnt <= (others => '0');
            elsif shift = '1' then
                sr  <= sr(6 downto 0) & '1';          -- зсув уліво, справа '1'
                cnt <= cnt + 1;
            end if;
        end if;
    end process;

    bit_out <= sr(7);
    last    <= '1' when cnt = 7 else '0';
end architecture;
