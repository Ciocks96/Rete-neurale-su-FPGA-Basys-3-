library ieee;
use ieee.std_logic_1164.all;

-- --------------------------------------------------------------------------
-- File che legge il segnale dalla USB (pin B18) ed esegue i seguenti tasks:
-- 1. rileva lo start bit;
-- 2. campiona gli 8 bit di dati;
-- 3. segnala al resto del circuito che è arrivato un byte.
-- --------------------------------------------------------------------------

entity uart_rx is
  generic (
    CLKS_PER_BIT : positive := 5208  -- 100 MHz / 9600, rounded
  );
  port (
    clk        : in  std_logic;
    rst        : in  std_logic;  -- Synchronous, active high
    rx         : in  std_logic;
    data       : out std_logic_vector(7 downto 0);
    data_valid : out std_logic
  );
end entity uart_rx;

architecture rtl of uart_rx is
  type rx_state is (idle, start_bit, data_bits, stop_bit, wait_idle);
  signal state : rx_state := idle;
  signal rx_meta, rx_sync : std_logic := '1';
  signal elapsed : natural range 0 to CLKS_PER_BIT - 1 := 0;
  signal bit_index : natural range 0 to 7 := 0;
  signal received : std_logic_vector(7 downto 0) := (others => '0');

  attribute ASYNC_REG : string;
  attribute ASYNC_REG of rx_meta, rx_sync : signal is "TRUE";
begin
  assert CLKS_PER_BIT >= 4 report "CLKS_PER_BIT must be at least 4"
    severity failure;

  process (clk)
  begin
    if rising_edge(clk) then
      rx_meta <= rx;
      rx_sync <= rx_meta;
    end if;
  end process;

  process (clk)
  begin
    if rising_edge(clk) then
      data_valid <= '0';
      if rst = '1' then
        state     <= wait_idle;
        elapsed   <= 0;
        bit_index <= 0;
        received  <= (others => '0');
        data      <= (others => '0');
      else
        case state is
          when idle =>
            if rx_sync = '0' then
              elapsed <= 0;
              state   <= start_bit;
            end if;

          when start_bit =>
            if elapsed = CLKS_PER_BIT / 2 - 1 then
              elapsed <= 0;
              if rx_sync = '0' then
                bit_index <= 0;
                state     <= data_bits;
              else
                state <= idle;
              end if;
            else
              elapsed <= elapsed + 1;
            end if;

          when data_bits =>
            if elapsed = CLKS_PER_BIT - 1 then
              elapsed <= 0;
              received(bit_index) <= rx_sync;  -- LSB first
              if bit_index = 7 then
                state <= stop_bit;
              else
                bit_index <= bit_index + 1;
              end if;
            else
              elapsed <= elapsed + 1;
            end if;

          when stop_bit =>
            if elapsed = CLKS_PER_BIT - 1 then
              elapsed <= 0;
              if rx_sync = '1' then
                data       <= received;
                data_valid <= '1';
                state      <= idle;
              else
                state <= wait_idle;
              end if;
            else
              elapsed <= elapsed + 1;
            end if;

          when wait_idle =>
            if rx_sync = '1' then
              state <= idle;
            end if;
        end case;
      end if;
    end if;
  end process;
end architecture rtl;
