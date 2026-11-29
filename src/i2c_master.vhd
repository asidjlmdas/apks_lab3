-- ============================================================================
--  i2c_master.vhd : I2C Master (Standard mode, 100 кГц), один master на шині
--  Підтримує транзакції одного байта:
--     запис : START | ADDR+W | ACK | DATA | ACK | STOP
--     читання: START | ADDR+R | ACK | DATA | NACK | STOP
--  Лінії SCL/SDA - open-drain: модуль видає лише ознаки "тягнути до землі"
--  (scl_oe/sda_oe = '1' -> лінія 0, '0' -> лінія відпущена, тягнеться вгору).
--  Кожен біт на шині = 4 фази (ph 0..3) по чверті періоду SCL:
--     ph0: SCL=0, виставляємо SDA   ph1: SCL 0->1   ph2: SCL=1, вибірка SDA
--     ph3: SCL 1->0 (кінець біта)
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity i2c_master is
    generic (
        CLK_HZ : positive := 12_000_000;
        SCL_HZ : positive := 100_000
    );
    port (
        clk       : in  std_logic;
        rst       : in  std_logic;                       -- синхронне скидання
        -- користувацький інтерфейс
        start     : in  std_logic;                       -- імпульс: почати транзакцію
        rw        : in  std_logic;                       -- '0' запис, '1' читання
        addr      : in  std_logic_vector(6 downto 0);    -- 7-бітна адреса slave
        data_wr   : in  std_logic_vector(7 downto 0);    -- байт для запису
        data_rd   : out std_logic_vector(7 downto 0);    -- прочитаний байт
        busy      : out std_logic;                       -- '1' поки йде транзакція
        done      : out std_logic;                       -- імпульс 1 такт: транзакцію завершено
        ack_error : out std_logic;                       -- '1', якщо slave не відповів ACK
        -- лінії шини (open-drain)
        scl_oe    : out std_logic;
        sda_oe    : out std_logic;
        sda_i     : in  std_logic
    );
end entity;

architecture rtl of i2c_master is
    type state_t is (S_IDLE, S_START, S_ADDR, S_ADDR_ACK,
                     S_WR_DATA, S_WR_ACK, S_RD_DATA, S_RD_ACK, S_STOP);
    signal state : state_t := S_IDLE;

    signal ph      : unsigned(1 downto 0) := (others => '0');
    signal tick    : std_logic;
    signal rw_r    : std_logic := '0';
    signal data_r  : std_logic_vector(7 downto 0) := (others => '0');
    signal ack_err : std_logic := '0';                  -- результат вибірки ACK-біта
    signal nack    : std_logic := '0';                  -- прапорець помилки транзакції
    signal rx_end  : std_logic := '0';                  -- щойно прийнято 8-й біт
    signal sda_s1, sda_s2 : std_logic := '1';           -- синхронізатор входу SDA
    signal scl_r, sda_r   : std_logic := '0';
    signal done_r  : std_logic := '0';

    -- сигнали керування модулями Tx / Rx
    signal tx_load, tx_shift, tx_bit, tx_last : std_logic;
    signal tx_din : std_logic_vector(7 downto 0);
    signal rx_clear, rx_sample, rx_last : std_logic;
begin
    u_tick : entity work.i2c_tick_gen
        generic map (CLK_HZ => CLK_HZ, SCL_HZ => SCL_HZ)
        port map (clk => clk, rst => rst, tick => tick);

    u_tx : entity work.i2c_tx
        port map (clk => clk, rst => rst, load => tx_load, shift => tx_shift,
                  din => tx_din, bit_out => tx_bit, last => tx_last);

    u_rx : entity work.i2c_rx
        port map (clk => clk, rst => rst, clear => rx_clear, sample => rx_sample,
                  sda_in => sda_s2, dout => data_rd, last => rx_last);

    -- ---------- комбінаційне керування Tx/Rx ----------
    tx_din    <= addr & rw when state = S_IDLE else data_r;
    tx_load   <= '1' when (state = S_IDLE and start = '1') or
                          (state = S_ADDR_ACK and tick = '1' and ph = "11"
                           and ack_err = '0' and rw_r = '0') else '0';
    tx_shift  <= '1' when tick = '1' and ph = "11" and
                          (state = S_ADDR or state = S_WR_DATA) else '0';
    rx_clear  <= '1' when state = S_IDLE else '0';
    rx_sample <= '1' when tick = '1' and ph = "10" and state = S_RD_DATA else '0';

    busy      <= '0' when state = S_IDLE else '1';
    done      <= done_r;
    ack_error <= nack;
    scl_oe    <= scl_r;
    sda_oe    <= sda_r;

    -- ---------- скінченний автомат ----------
    process (clk)
    begin
        if rising_edge(clk) then
            done_r <= '0';
            sda_s1 <= sda_i;
            sda_s2 <= sda_s1;

            if rst = '1' then
                state <= S_IDLE;  ph <= (others => '0');
                scl_r <= '0';     sda_r <= '0';
                nack  <= '0';     ack_err <= '0';  rx_end <= '0';
            elsif state = S_IDLE then
                scl_r <= '0';  sda_r <= '0';          -- шина вільна: обидві лінії високі
                ph    <= (others => '0');
                if start = '1' then
                    rw_r   <= rw;
                    data_r <= data_wr;
                    nack   <= '0';
                    state  <= S_START;
                end if;
            elsif tick = '1' then
                ph <= ph + 1;
                case state is
                    when S_START =>                     -- умова START: SDA 1->0 при SCL=1
                        case ph is
                            when "00"   => scl_r <= '0'; sda_r <= '0';
                            when "01"   => sda_r <= '1';
                            when "11"   => scl_r <= '1'; state <= S_ADDR;
                            when others => null;
                        end case;

                    when S_ADDR | S_WR_DATA =>          -- передача байта (старший біт першим)
                        case ph is
                            when "00"   => scl_r <= '1'; sda_r <= not tx_bit;
                            when "01"   => scl_r <= '0';
                            when "11"   => scl_r <= '1';
                                           if tx_last = '1' then
                                               if state = S_ADDR then state <= S_ADDR_ACK;
                                               else state <= S_WR_ACK; end if;
                                           end if;
                            when others => null;
                        end case;

                    when S_ADDR_ACK | S_WR_ACK =>       -- slave тягне SDA вниз = ACK
                        case ph is
                            when "00"   => scl_r <= '1'; sda_r <= '0';
                            when "01"   => scl_r <= '0';
                            when "10"   => ack_err <= sda_s2;
                            when "11"   => scl_r <= '1';
                                           if ack_err = '1' then
                                               nack <= '1'; state <= S_STOP;
                                           elsif state = S_WR_ACK then
                                               state <= S_STOP;
                                           elsif rw_r = '1' then
                                               state <= S_RD_DATA;
                                           else
                                               state <= S_WR_DATA;
                                           end if;
                            when others => null;
                        end case;

                    when S_RD_DATA =>                   -- прийом байта: SDA належить slave
                        case ph is
                            when "00"   => scl_r <= '1'; sda_r <= '0';
                            when "01"   => scl_r <= '0';
                            when "10"   => rx_end <= rx_last;
                            when "11"   => scl_r <= '1';
                                           if rx_end = '1' then state <= S_RD_ACK; end if;
                            when others => null;
                        end case;

                    when S_RD_ACK =>                    -- master відповідає NACK (SDA=1)
                        case ph is
                            when "00"   => scl_r <= '1'; sda_r <= '0';
                            when "01"   => scl_r <= '0';
                            when "11"   => scl_r <= '1'; state <= S_STOP;
                            when others => null;
                        end case;

                    when S_STOP =>                      -- умова STOP: SDA 0->1 при SCL=1
                        -- SCL відпускається у фазі 1, SDA - лише у фазі 3, тож
                        -- t_SU;STO = 2 фази = 5 мкс (за стандартом треба >= 4 мкс).
                        -- Наступний START не раніше ніж через 2 фази = 5 мкс (t_BUF >= 4.7 мкс).
                        case ph is
                            when "00"   => scl_r <= '1'; sda_r <= '1';
                            when "01"   => scl_r <= '0';
                            when "11"   => sda_r <= '0'; state <= S_IDLE; done_r <= '1';
                            when others => null;
                        end case;

                    when others => null;
                end case;
            end if;
        end if;
    end process;
end architecture;
