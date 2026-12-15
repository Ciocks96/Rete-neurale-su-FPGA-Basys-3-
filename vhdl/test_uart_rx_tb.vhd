library ieee;
use ieee.std_logic_1164.all;

entity uart_rx_tb is
end entity;

architecture sim of uart_rx_tb is
  constant CLOCK_PERIOD : time := 20 ns;
  constant CLKS_PER_BIT : positive := 5208;
  constant BIT_PERIOD : time := CLKS_PER_BIT * CLOCK_PERIOD;
  signal clk : std_logic := '0';
  signal rst : std_logic := '1';
  signal rx : std_logic := '1';
  signal data : std_logic_vector(7 downto 0);
  signal data_valid : std_logic;
  signal count : natural := 0;
  signal done : boolean := false;

  type byte_array is array (natural range <>) of std_logic_vector(7 downto 0);
  constant EXPECTED : byte_array := (x"0F", x"80", x"00", x"0F");

  -- simula tx seriale su rx
  procedure send_byte(signal line : out std_logic;  
                      value : std_logic_vector(7 downto 0);
                      stop : std_logic := '1') is
  begin
    line <= '0';  -- invia start bit -> rx si abbassa
    wait for BIT_PERIOD;
    for i in 0 to 7 loop
      line <= value(i);  -- invia il byte
      wait for BIT_PERIOD;
    end loop;
    line <= stop;  -- invia stop bit
    wait for BIT_PERIOD;
    line <= '1';  -- imposta linea a riposo
  end procedure;
begin
  clk <= not clk after CLOCK_PERIOD / 2 when not done;

  dut : entity work.uart_rx  -- istanza di uart_rx 
    generic map (CLKS_PER_BIT => CLKS_PER_BIT)
    port map (clk => clk, rst => rst, rx => rx,
              data => data, data_valid => data_valid);

  monitor : process (clk)
  begin
    if rising_edge(clk) and data_valid = '1' then
      if count < EXPECTED'length then
        assert data = EXPECTED(count)  -- data uguale al byte atteso
          report "Wrong byte at position " & integer'image(count + 1)
          severity failure;
        count <= count + 1;
      else
        assert false report "Unexpected byte or repeated data_valid"
          severity failure;
      end if;
    end if;
  end process;

  stimulus : process
  begin
    wait for 103 ns;
    rst <= '0';  -- mantieni il reset attivo
    wait for BIT_PERIOD;

    -- piccolo disturbo -> non deve produrre un byte
    rx <= '0';
    wait for BIT_PERIOD / 4;
    rx <= '1';
    wait for BIT_PERIOD;

    -- Invio di byte validi senza pause
    send_byte(rx, x"0F");
    send_byte(rx, x"80");
    send_byte(rx, x"00");

    -- test di errore di framing con recupero
    send_byte(rx, x"55", '0');  -- uart scarta byte (stop bit basso)
    wait for BIT_PERIOD;
    send_byte(rx, x"0F");
    wait for BIT_PERIOD;

    assert count = EXPECTED'length report "Missing UART bytes" severity failure;
    report "PASS: UART RX, 9600 baud, four valid bytes and recovery";
    std.env.finish;
    wait;
  end process;
end architecture;
