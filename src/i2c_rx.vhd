-- ============================================================================
--  i2c_rx.vhd : приймач байта (Rx), зсувний регістр з лічильником бітів
--  Імпульс sample записує поточний рівень SDA у молодший розряд регістра
--  (біти приходять зі старшого). Після 8 імпульсів у dout повний байт.
--  Вихід last = '1', коли наступний sample буде восьмим (останнім).
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity i2c_rx is
    port (
        clk    : in  std_logic;                       -- системний такт
        rst    : in  std_logic;                       -- синхронне скидання
        clear  : in  std_logic;                       -- імпульс: обнулити лічильник бітів
        sample : in  std_logic;                       -- імпульс: зафіксувати біт sda_in
        sda_in : in  std_logic;                       -- синхронізований вхід SDA
        dout   : out std_logic_vector(7 downto 0);    -- прийнятий байт
        last   : out std_logic                        -- '1', якщо наступний біт останній
    );
end entity;

architecture rtl of i2c_rx is
    signal sr  : std_logic_vector(7 downto 0) := (others => '0');
    signal cnt : unsigned(2 downto 0)         := (others => '0');
begin
    process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                sr  <= (others => '0');
                cnt <= (others => '0');
            elsif clear = '1' then
                cnt <= (others => '0');
            elsif sample = '1' then
                sr  <= sr(6 downto 0) & sda_in;       -- новий біт справа
                cnt <= cnt + 1;
            end if;
        end if;
    end process;

    dout <= sr;
    last <= '1' when cnt = 7 else '0';
end architecture;
