-- Testbench della rete: legge vettori_test.txt (una riga per immagine) e
-- confronta i risultati della rete con quelli del golden model Python.
--
-- Formato di una riga di vettori_test.txt:
--   64 pixel | 16 valori h | 10 punteggi acc2 | cifra della rete | cifra vera
--
-- Per ogni immagine controlla, bit per bit, i 16 h, i 10 punteggi e la cifra.
-- Alla fine conta anche quante cifre sono giuste rispetto a quella vera
-- (accuratezza: in Python 437 su 450 = 97,11%).
--
-- Il file viene cercato nella cartella in cui gira la simulazione. Se Vivado
-- non lo trova, mettere in FILE_VETTORI il percorso completo, con le barre /,
-- per esempio "C:/progetto_embedded/vhdl/vettori_test.txt".

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use work.rete_pkg.all;

entity tb_rete is
  generic (
    FILE_VETTORI : string := "vettori_test.txt"
  );
end entity tb_rete;

architecture sim of tb_rete is

  constant PERIODO   : time    := 10 ns;      -- 100 MHz
  constant MAX_ERR   : integer := 10;         -- quanti errori stampare al massimo
  constant MAX_CICLI : integer := 1000;       -- se "fine" non arriva, ci si ferma

  signal clk       : std_logic := '0';
  signal rst       : std_logic := '1';
  signal start     : std_logic := '0';
  signal indirizzo : unsigned(5 downto 0);
  signal pixel     : unsigned(PIXEL_BIT - 1 downto 0);
  signal h         : std_logic_vector(N_HID * H_BIT - 1 downto 0);
  signal punteggi  : std_logic_vector(N_OUT * ACC_BIT - 1 downto 0);
  signal cifra     : unsigned(3 downto 0);
  signal fine      : std_logic;
  signal finito    : boolean := false;

  -- L'immagine corrente: fa da "memoria" che risponde all'indirizzo chiesto dalla rete
  type img_t is array (0 to N_IN - 1) of integer;
  signal img : img_t := (others => 0);

begin

  uut : entity work.rete
    port map (clk => clk, rst => rst, start => start, indirizzo => indirizzo,
              pixel => pixel, h => h, punteggi => punteggi, cifra => cifra,
              fine => fine);

  clk <= not clk after PERIODO / 2 when not finito;

  pixel <= to_unsigned(img(to_integer(indirizzo)), PIXEL_BIT);

  process
    file f               : text;
    variable stato_file  : file_open_status;
    variable riga        : line;
    variable v           : integer;
    variable nuova       : img_t;
    variable atteso      : integer;
    variable ottenuto    : integer;
    variable cicli       : integer := 0;
    variable n_img       : integer := 0;    -- immagini provate
    variable n_err       : integer := 0;    -- errori stampati finora
    variable err_h       : integer := 0;    -- h sbagliati
    variable err_p       : integer := 0;    -- punteggi sbagliati
    variable err_c       : integer := 0;    -- cifre diverse dal Python
    variable giuste      : integer := 0;    -- cifre uguali a quella vera

    -- stampa un errore (solo i primi MAX_ERR)
    procedure segnala (cosa : string; att, ott : integer) is
    begin
      if n_err < MAX_ERR then
        report "immagine " & integer'image(n_img) & ", " & cosa &
               ": atteso " & integer'image(att) & ", ottenuto " & integer'image(ott)
          severity error;
      end if;
      n_err := n_err + 1;
    end procedure;

  begin
    file_open(stato_file, f, FILE_VETTORI, read_mode);
    assert stato_file = open_ok
      report "non trovo il file " & FILE_VETTORI & ": vedi il commento in cima a tb_rete.vhd"
      severity failure;

    -- reset per due cicli
    wait until rising_edge(clk);
    wait until rising_edge(clk);
    rst <= '0';
    wait until rising_edge(clk);

    while not endfile(f) loop
      readline(f, riga);
      next when riga'length = 0;            -- salta eventuali righe vuote

      -- 64 pixel
      for k in 0 to N_IN - 1 loop
        read(riga, v);
        nuova(k) := v;
      end loop;
      img <= nuova;

      -- start per un ciclo, poi si aspetta "fine"
      start <= '1';
      wait until rising_edge(clk);
      start <= '0';
      cicli := 1;
      loop
        wait until rising_edge(clk);
        cicli := cicli + 1;
        exit when fine = '1';
        assert cicli < MAX_CICLI
          report "la rete non ha dato fine dopo " & integer'image(MAX_CICLI) & " cicli"
          severity failure;
      end loop;

      -- 16 h
      for j in 0 to N_HID - 1 loop
        read(riga, atteso);
        ottenuto := to_integer(unsigned(h(H_BIT * j + H_BIT - 1 downto H_BIT * j)));
        if ottenuto /= atteso then
          segnala("h[" & integer'image(j) & "]", atteso, ottenuto);
          err_h := err_h + 1;
        end if;
      end loop;

      -- 10 punteggi
      for c in 0 to N_OUT - 1 loop
        read(riga, atteso);
        ottenuto := to_integer(signed(punteggi(ACC_BIT * c + ACC_BIT - 1 downto ACC_BIT * c)));
        if ottenuto /= atteso then
          segnala("punteggio[" & integer'image(c) & "]", atteso, ottenuto);
          err_p := err_p + 1;
        end if;
      end loop;

      -- cifra della rete (Python) e cifra vera
      read(riga, atteso);
      ottenuto := to_integer(cifra);
      if ottenuto /= atteso then
        segnala("cifra", atteso, ottenuto);
        err_c := err_c + 1;
      end if;
      read(riga, v);
      if ottenuto = v then
        giuste := giuste + 1;
      end if;

      n_img := n_img + 1;
    end loop;

    file_close(f);
    report "fine simulazione: " & integer'image(n_img) & " immagini, " &
           integer'image(cicli) & " cicli da start a fine";
    report "differenze dal Python: " & integer'image(err_h) & " h, " &
           integer'image(err_p) & " punteggi, " & integer'image(err_c) & " cifre";
    report "cifre giuste: " & integer'image(giuste) & " su " & integer'image(n_img) &
           " (Python: 437 su 450 = 97,11%)";
    finito <= true;
    wait;
  end process;

end architecture sim;
