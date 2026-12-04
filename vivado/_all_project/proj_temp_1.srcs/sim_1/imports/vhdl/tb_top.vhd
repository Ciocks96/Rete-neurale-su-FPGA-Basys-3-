-- Testbench del top: fa la parte del PC. Per ogni riga di vettori_test.txt manda
-- sulla seriale 0x80 e i 64 pixel, poi controlla la cifra sui LED e sul display.
--
-- Per non simulare troppo a lungo usa una seriale molto più veloce di quella vera
-- (CLKS_PER_BIT = 16 invece di 10417): il circuito è lo stesso, cambia solo il
-- numero di cicli per bit.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

entity tb_top is
  generic (
    FILE_VETTORI : string  := "vettori_test.txt";
    N_IMMAGINI   : integer := 450
  );
end entity tb_top;

architecture sim of tb_top is

  constant CPB     : integer := 16;                -- clock per bit, solo in simulazione
  constant PERIODO : time    := 10 ns;
  constant BIT_T   : time    := CPB * PERIODO;

  signal clk  : std_logic := '0';
  signal btnC : std_logic := '0';
  signal RsRx : std_logic := '1';                  -- la linea seriale a riposo è alta
  signal led  : std_logic_vector(15 downto 0);
  signal seg  : std_logic_vector(6 downto 0);
  signal dp   : std_logic;
  signal an   : std_logic_vector(3 downto 0);
  signal finito : boolean := false;

  -- segmenti attesi per le cifre 0..9 (g f e d c b a, attivi bassi)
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
    file f              : text;
    variable stato_file : file_open_status;
    variable riga       : line;
    variable v, attesa  : integer;
    variable n, giuste, errori : integer := 0;

    -- manda un byte come la UART del PC: start (0), 8 bit dal meno significativo, stop (1)
    procedure manda (valore : integer) is
      variable b : std_logic_vector(7 downto 0);
    begin
      b := std_logic_vector(to_unsigned(valore, 8));
      RsRx <= '0';  -- bit di start
      wait for BIT_T;  -- 16 * 10ns
      for i in 0 to 7 loop
        RsRx <= b(i);  -- 8 bit a partire dal meno significativo
        wait for BIT_T;
      end loop;
      RsRx <= '1';  -- stop bit
      wait for BIT_T;
    end procedure;

  begin
    file_open(stato_file, f, FILE_VETTORI, read_mode);
    assert stato_file = open_ok
      report "non trovo il file " & FILE_VETTORI severity failure;

    -- prima della prima immagine il display è spento
    wait for 1 us;
    assert an = "1111" report "display acceso prima della prima immagine" severity error;

    while not endfile(f) and n < N_IMMAGINI loop
      readline(f, riga);
      next when riga'length = 0;

      manda(128);                                  -- 0x80: inizio immagine
      for k in 0 to 63 loop                        -- i 64 pixel
        read(riga, v);
        manda(v);
      end loop;
      for j in 1 to 26 loop                        -- salta h e punteggi
        read(riga, v);
      end loop;
      read(riga, attesa);                          -- cifra della rete (Python)

      wait for 2 us;                               -- la rete impiega 84 cicli (0,84 µs)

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
