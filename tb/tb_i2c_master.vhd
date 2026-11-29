-- ============================================================================
--  tb_i2c_master.vhd : самоперевірний тестбенч I2C Master
--  Містить поведінкову модель slave (адреса 0x3C), яка:
--    * при записі приймає байт і зберігає його у reg_rx;
--    * при читанні віддає байт READ_BYTE;
--    * на чужу адресу не відповідає (NACK).
--  Тести:  1) запис 0xA5 -> 0x3C   2) читання з 0x3C (очікується 0x5A)
--          3) звернення до неіснуючої адреси 0x11 (очікується ack_error)
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_i2c_master is
end entity;

architecture sim of tb_i2c_master is
    constant CLK_PERIOD : time := 83333 ps;                    -- 12 МГц
    constant SLAVE_ADDR : std_logic_vector(6 downto 0) := "0111100";   -- 0x3C
    constant READ_BYTE  : std_logic_vector(7 downto 0) := x"5A";

    signal clk, rst   : std_logic := '0';
    signal start, rw  : std_logic := '0';
    signal addr       : std_logic_vector(6 downto 0) := (others => '0');
    signal data_wr    : std_logic_vector(7 downto 0) := (others => '0');
    signal data_rd    : std_logic_vector(7 downto 0);
    signal busy, done, ack_error : std_logic;
    signal scl_oe, sda_oe : std_logic;

    signal scl : std_logic;                                    -- шина SCL (open-drain)
    signal sda : std_logic;                                    -- шина SDA (open-drain)

    signal reg_rx   : std_logic_vector(7 downto 0) := (others => '0');  -- байт, прийнятий slave
    signal slv_addr : std_logic_vector(7 downto 0) := (others => '0');  -- адреса+RW, прийняті slave
    signal errors   : natural := 0;
begin
    ---------------------------------------------------------------- шина
    scl <= '0' when scl_oe = '1' else 'Z';
    scl <= 'H';                                                -- підтяжка вгору
    sda <= '0' when sda_oe = '1' else 'Z';
    sda <= 'H';

    clk <= not clk after CLK_PERIOD / 2;

    ---------------------------------------------------------------- DUT
    dut : entity work.i2c_master
        generic map (CLK_HZ => 12_000_000, SCL_HZ => 100_000)
        port map (clk => clk, rst => rst, start => start, rw => rw, addr => addr,
                  data_wr => data_wr, data_rd => data_rd, busy => busy, done => done,
                  ack_error => ack_error, scl_oe => scl_oe, sda_oe => sda_oe,
                  sda_i => to_x01(sda));

    ---------------------------------------------------------------- slave
    slave : process
        variable a   : std_logic_vector(7 downto 0);
        variable d   : std_logic_vector(7 downto 0);
    begin
        sda <= 'Z';
        -- чекаємо умову START: SDA 1->0 при SCL=1
        wait until falling_edge(sda) and to_x01(scl) = '1';
        for i in 7 downto 0 loop                               -- приймаємо адресу + RW
            wait until rising_edge(scl);
            a(i) := to_x01(sda);
        end loop;
        slv_addr <= a;
        wait until falling_edge(scl);
        if a(7 downto 1) = SLAVE_ADDR then
            sda <= '0';                                        -- ACK
            wait until falling_edge(scl);
            if a(0) = '0' then                                 -- master пише
                sda <= 'Z';
                for i in 7 downto 0 loop
                    wait until rising_edge(scl);
                    d(i) := to_x01(sda);
                end loop;
                reg_rx <= d;
                wait until falling_edge(scl);
                sda <= '0';                                    -- ACK на байт даних
                wait until falling_edge(scl);
                sda <= 'Z';
            else                                               -- master читає
                for i in 7 downto 0 loop
                    if READ_BYTE(i) = '0' then sda <= '0'; else sda <= 'Z'; end if;
                    wait until falling_edge(scl);
                end loop;
                sda <= 'Z';                                    -- віддаємо шину для ACK/NACK
            end if;
        end if;
        -- чекаємо STOP: SDA 0->1 при SCL=1
        wait until rising_edge(sda) and to_x01(scl) = '1';
    end process;

    ---------------------------------------------------------------- сценарій
    stim : process
        procedure check(cond : boolean; msg : string) is
        begin
            if cond then
                report "PASS: " & msg severity note;
            else
                report "FAIL: " & msg severity error;
                errors <= errors + 1;
            end if;
        end procedure;

        procedure transaction(a : std_logic_vector(6 downto 0); r : std_logic;
                              d : std_logic_vector(7 downto 0)) is
        begin
            wait until rising_edge(clk);
            addr <= a;  rw <= r;  data_wr <= d;  start <= '1';
            wait until rising_edge(clk);
            start <= '0';
            wait until rising_edge(clk) and done = '1';
            wait for 5 * CLK_PERIOD;
        end procedure;
    begin
        rst <= '1';
        wait for 10 * CLK_PERIOD;
        rst <= '0';
        wait for 10 * CLK_PERIOD;
        check(busy = '0', "after reset the bus is idle (busy = 0)");
        check(to_x01(scl) = '1' and to_x01(sda) = '1', "after reset SCL = SDA = 1");

        -- Тест 1: запис
        report "--- Test 1: write 0xA5 to address 0x3C ---";
        transaction(SLAVE_ADDR, '0', x"A5");
        check(slv_addr = (SLAVE_ADDR & '0'), "slave received address 0x3C with the WRITE flag");
        check(reg_rx = x"A5",   "slave received byte 0xA5");
        check(ack_error = '0',  "ACK received, ack_error = 0");

        -- Тест 2: читання
        report "--- Test 2: read from address 0x3C ---";
        transaction(SLAVE_ADDR, '1', x"00");
        check(slv_addr = (SLAVE_ADDR & '1'), "slave received address 0x3C with the READ flag");
        check(data_rd = READ_BYTE, "master read byte 0x5A");
        check(ack_error = '0',     "ACK received, ack_error = 0");

        -- Тест 3: відсутній пристрій
        report "--- Test 3: address 0x11, no such device ---";
        transaction("0010001", '0', x"FF");
        check(ack_error = '1', "missing ACK -> ack_error = 1");
        check(busy = '0',      "master finished the transaction with STOP");

        -- Тест 4: після помилки шина працює
        report "--- Test 4: write to 0x3C again after the error ---";
        transaction(SLAVE_ADDR, '0', x"0F");
        check(reg_rx = x"0F",  "slave received byte 0x0F");
        check(ack_error = '0', "error flag was cleared");

        wait for 20 * CLK_PERIOD;
        if errors = 0 then
            report "=== ALL TESTS PASSED ===" severity note;
        else
            report "=== FAILED TESTS: " & integer'image(errors) severity error;
        end if;
        std.env.stop;
        wait;
    end process;
end architecture;
