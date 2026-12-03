library ieee;
use ieee.std_logic_1164.all;

entity uart_rx_tb is
end entity;

architecture sim of uart_rx_tb is
  constant CLOCK_PERIOD : time := 10 ns;
  constant BIT_PERIOD : time := 1 sec / 9600;
  signal clk : std_logic := '0';
  signal rst : std_logic := '1';
  signal rx : std_logic := '1';
  signal data : std_logic_vector(7 downto 0);
  signal data_valid : std_logic;
  signal count : natural := 0;

  type byte_array is array (natural range <>) of std_logic_vector(7 downto 0);
  constant EXPECTED : byte_array := (x"0F", x"80", x"00", x"0F");

  procedure send_byte(signal line : out std_logic;
                      value : std_logic_vector(7 downto 0);
                      stop : std_logic := '1') is
  begin
    line <= '0';
    wait for BIT_PERIOD;
    for i in 0 to 7 loop
      line <= value(i);
      wait for BIT_PERIOD;
    end loop;
    line <= stop;
    wait for BIT_PERIOD;
    line <= '1';
  end procedure;
begin
  clk <= not clk after CLOCK_PERIOD / 2;

  dut : entity work.uart_rx
    port map (clk => clk, rst => rst, rx => rx,
              data => data, data_valid => data_valid);

  monitor : process (clk)
  begin
    if rising_edge(clk) and data_valid = '1' then
      if count < EXPECTED'length then
        assert data = EXPECTED(count)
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
    rst <= '0';
    wait for BIT_PERIOD;

    -- A short low pulse must not produce a byte.
    rx <= '0';
    wait for BIT_PERIOD / 4;
    rx <= '1';
    wait for BIT_PERIOD;

    -- Valid bytes sent without gaps.
    send_byte(rx, x"0F");
    send_byte(rx, x"80");
    send_byte(rx, x"00");

    -- Invalid stop bit: discard this byte and recover.
    send_byte(rx, x"55", '0');
    wait for BIT_PERIOD;
    send_byte(rx, x"0F");
    wait for BIT_PERIOD;

    assert count = EXPECTED'length report "Missing UART bytes" severity failure;
    report "PASS: UART RX, 9600 baud, four valid bytes and recovery";
    std.env.finish;
    wait;
  end process;
end architecture;
