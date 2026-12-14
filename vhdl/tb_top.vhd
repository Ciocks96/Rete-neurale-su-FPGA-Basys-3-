-- Testbench del top. Per ogni riga di vettori_test.txt manda sulla seriale
-- 0x80 e i 64 pixel, poi controlla la cifra sui LED e sul display.
--
-- Per non simulare troppo a lungo usa una seriale molto pi� veloce di quella vera
-- (CLKS_PER_BIT = 16 invece di 5208): stesso circuito, ma diverso numero di cicli per bit.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

entity tb_top is
  generic (
    FILE_VETTORI : string  := "vettori_test.txt";
    N_IMMAGINI : integer := 450
  );
end entity tb_top;

architecture sim of tb_top is

  constant CPB : integer := 16;                -- clock per bit, solo in simulazione 
  constant PERIODO : time := 10 ns;
  constant BIT_T : time := CPB * 20 ns;

  signal clk : std_logic := '0';
  signal btnC : std_logic := '0';  -- reset button
  signal RsRx : std_logic := '1';  -- filo fisico porta seriale PC - pin B18 -> a riposo � alta
  signal led : std_logic_vector(15 downto 0);  -- stato dei 16 led della scheda
  signal seg : std_logic_vector(6 downto 0);
  signal dp : std_logic;
  signal an : std_logic_vector(3 downto 0);
  signal finito : boolean := false;

  -- segmenti attesi per le cifre 0..9 (6 5 4 3 2 1 0, attivi bassi)
  type segmenti_t is array (0 to 9) of std_logic_vector(6 downto 0);
  constant SEGMENTI : segmenti_t := ("1000000", "1111001", "0100100", "0110000", "0011001",
                                     "0010010", "0000010", "1111000", "0000000", "0010000");
begin

  uut : entity work.top
    generic map (CLKS_PER_BIT => CPB)
    port map (clk => clk, btnC => btnC, RsRx => RsRx,
              led => led, seg => seg, dp => dp, an => an);

  clk <= not clk after PERIODO / 2 when not finito;

  process
    file f : text;
    variable stato_file : file_open_status;
    variable riga : line;
    variable v, attesa : integer;
    variable n, giuste, errori : integer := 0;

    -- manda un byte per simulare UART del PC: start (0), 8 bit dal meno significativo, stop (1)
    procedure manda (valore : integer) is
      variable b : std_logic_vector(7 downto 0);
    begin
      b := std_logic_vector(to_unsigned(valore, 8));
      RsRx <= '0';  -- start bit -> inizia la Rx
      wait for BIT_T;  -- 16 * 20ns
      for i in 0 to 7 loop
        RsRx <= b(i);  -- 8 bit LSB first
        wait for BIT_T;
      end loop;
      RsRx <= '1';  -- stop bit
      wait for BIT_T;
    end procedure;

  begin
    file_open(stato_file, f, FILE_VETTORI, read_mode);
    assert stato_file = open_ok
      report "non trovo il file " & FILE_VETTORI severity failure;

    -- prima della prima immagine il display mostra il segmento 6
    wait for 5 us;
    assert an = "1110" and seg = "0111111" report "inizializzazione display errata" severity error;

    while not endfile(f) and n < N_IMMAGINI loop
      readline(f, riga);
      next when riga'length = 0;

      manda(128);  -- 0x80: inizio immagine
      for k in 0 to 63 loop  -- i 64 pixel
        read(riga, v);
        manda(v);
      end loop;
      for j in 1 to 26 loop  -- salta h e punteggi
        read(riga, v);
      end loop;
      read(riga, attesa);  -- cifra della NN (Python)

      wait for 3 us;  -- la rete impiega 84 cicli

      if to_integer(unsigned(led(3 downto 0))) = attesa and
         seg = SEGMENTI(attesa) and an = "1110" and led(15) = '0' then
        giuste := giuste + 1;
      else
        if errori < 10 then
          report "immagine " & integer'image(n) & ": attesa " & integer'image(attesa) &
                 ", sui LED " & integer'image(to_integer(unsigned(led(3 downto 0))))
            severity error;
        end if;
        errori := errori + 1;
      end if;
      n := n + 1;
    end loop;

    file_close(f);
    report "fine simulazione: " & integer'image(n) & " immagini mandate sulla seriale, " &
           integer'image(giuste) & " cifre giuste su LED e display (uguali al Python)";
    finito <= true;
    wait;
  end process;

end architecture sim;
