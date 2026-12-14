library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity frame_rx_tb is
end entity;

architecture sim of frame_rx_tb is
  signal clk : std_logic := '0';
  signal rst, rx_valid, core_busy : std_logic := '0';
  signal rx_byte : std_logic_vector(7 downto 0) := (others => '0');
  signal pixels : std_logic_vector(255 downto 0);
  signal start, receiving : std_logic;

  function pixel_value(index : natural) return natural is
  begin
    return (index + 3 * (index / 16) + 1) mod 16;
  end function;
begin
  clk <= not clk after 5 ns;
  
  -- istanza di frame_rx
  dut : entity work.frame_rx
    port map (clk => clk, rst => rst, rx_byte => rx_byte,
              rx_valid => rx_valid, core_busy => core_busy,
              pixels => pixels, start => start, receiving => receiving);

  stimulus : process
    procedure tick is  -- aspetta rising edge 
    begin
      wait until rising_edge(clk);
      wait for 1 ns;
    end procedure;
    
    -- simula uart_rx
    procedure send_byte(value : natural) is
    begin
      wait until falling_edge(clk);
      rx_byte <= std_logic_vector(to_unsigned(value, 8));
      rx_valid <= '1';
      tick;
      rx_valid <= '0';
    end procedure;

    variable saved_pixels : std_logic_vector(255 downto 0);
  begin
    -- 1. reset iniziale
    rst <= '1';
    tick;
    rst <= '0';

    -- 2. uart manda byte senza marcatore -> scartare
    send_byte(15);
    assert receiving = '0' and start = '0'
      report "Unmarked pixel was accepted" severity failure;
    
    -- 3. uart manda byte non valido
    send_byte(128);  -- marcatore x"80"
    assert receiving = '1' and start = '0'
      report "Start marker was not detected" severity failure;
    send_byte(16);  -- pixel non valido x"10" -> scartare
    assert receiving = '0' and start = '0'
      report "Invalid pixel did not abort the frame" severity failure;

    -- 4. risincronizzazione
    send_byte(128);
    send_byte(15);
    send_byte(128);  -- interruzione = a met� invia il marcatore (scarta il pixel)
    for i in 0 to 63 loop
      send_byte(pixel_value(i));
      if i < 63 then
        assert start = '0' and receiving = '1'
          report "Image started before all 64 pixels arrived" severity failure;
      end if;
    end loop;
    
    assert start = '1' and receiving = '0'
      report "Complete image did not request inference" severity failure;
    for i in 0 to 63 loop
      assert pixels(4 * i + 3 downto 4 * i) =
             std_logic_vector(to_unsigned(pixel_value(i), 4))
        report "Wrong pixel at index " & integer'image(i) severity failure;
    end loop;

    -- 5. Handshake: salva immagine
    saved_pixels := pixels;
    tick;
    assert start = '1' and pixels = saved_pixels  -- aspetta l'ack
      report "Start or pixels changed before acknowledgment" severity failure;

    core_busy <= '1';  -- ack ricevuto -> attiva la NN
    tick;
    assert start = '0' and pixels = saved_pixels
      report "Receiver did not acknowledge busy" severity failure;
    send_byte(128);
    send_byte(15);  -- deve ignorare il pixel perch� la NN � occupata
    assert receiving = '0' and start = '0' and pixels = saved_pixels
      report "Buffer changed while the core was busy" severity failure;

    core_busy <= '0';  -- NN torna libera
    send_byte(128);
    assert receiving = '1' and start = '0'  
      report "Receiver did not accept the next image" severity failure;

    report "PASS: frame_rx received 64 pixels in order";
    std.env.finish;
    wait;
  end process;
end architecture;
