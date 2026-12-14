-- Calcola a mano il neurone 0 sulla prima immagine di test (prima riga di vettori_test.txt, una cifra 2)
-- e controlla i risultati attesi
--   strato 1, neurone 0: acc1 = 6928  (h = 6928 >> 6 = 108)
--   strato 2, cifra 0: acc2 = 711
-- I pesi sono presi da rete_pkg (colonna 0 di W1 e di W2)

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rete_pkg.all;

entity tb_mac is
end entity tb_mac;

architecture sim of tb_mac is
  
  type pixel_t is array (0 to N_IN - 1) of integer;
  constant PIXEL : pixel_t := (
    0, 0, 7, 15, 14, 3, 0, 0,
    0, 0, 9, 14, 11, 15, 0, 0,
    0, 0, 1, 5, 0, 15, 5, 0,
    0, 0, 0, 0, 0, 15, 5, 0,
    0, 0, 0, 0, 3, 15, 4, 0,
    0, 0, 0, 1, 12, 14, 1, 0,
    0, 0, 5, 12, 15, 15, 14, 1,
    0, 0, 8, 15, 14, 10, 13, 3);

  type h_t is array (0 to N_HID - 1) of integer;
  constant H : h_t := (108, 0, 11, 0, 23, 0, 0, 3, 45, 0, 0, 0, 72, 22, 49, 40);

  constant PERIODO : time := 20 ns;   -- 50 MHz

  signal clk : std_logic := '0';
  signal carica : std_logic := '0';
  signal somma : std_logic := '0';
  signal ingresso : unsigned(H_BIT - 1 downto 0) := (others => '0');
  signal peso : signed(PESO_BIT - 1 downto 0) := (others => '0');
  signal bias : signed(ACC_BIT - 1 downto 0) := (others => '0');
  signal acc : signed(ACC_BIT - 1 downto 0);

  signal fine : boolean := false;

begin

  uut : entity work.mac  -- istanza di mac
    port map (clk => clk, carica => carica, somma => somma,
              ingresso => ingresso, peso => peso, bias => bias, acc => acc);

  clk <= not clk after PERIODO / 2 when not fine;

  process
  begin
    wait until rising_edge(clk);

    -- Strato 1, neurone 0: sommo bias, poi 64 pixel
    carica <= '1';
    bias <= to_signed(B1(0), ACC_BIT);
    wait until rising_edge(clk);  -- necessario per eseguire acc_r <= bias in mac.vhd
    carica <= '0';  -- fase di accumulo
    somma <= '1';
    for k in 0 to N_IN - 1 loop
      ingresso <= to_unsigned(PIXEL(k), H_BIT);
      peso <= signed(W1(k)(PESO_BIT - 1 downto 0));     -- colonna 0 = neurone 0
      wait until rising_edge(clk);
    end loop;
    somma <= '0';
    wait until rising_edge(clk);
    assert to_integer(acc) = 6928  
      report "strato 1: atteso 6928, ottenuto " & integer'image(to_integer(acc))
      severity error;
    report "strato 1, neurone 0: acc1 = " & integer'image(to_integer(acc));

    -- Strato 2, cifra 0: bias, poi 16 valori h
    carica <= '1';
    bias <= to_signed(B2(0), ACC_BIT);
    wait until rising_edge(clk);
    carica <= '0';
    somma <= '1';
    for j in 0 to N_HID - 1 loop
      ingresso <= to_unsigned(H(j), H_BIT);
      peso <= signed(W2(j)(PESO_BIT - 1 downto 0));     -- colonna 0 = cifra 0
      wait until rising_edge(clk);
    end loop;
    somma <= '0';
    wait until rising_edge(clk);
    assert to_integer(acc) = 711
      report "strato 2: atteso 711, ottenuto " & integer'image(to_integer(acc))
      severity error;
    report "strato 2, cifra 0: acc2 = " & integer'image(to_integer(acc));

    report "fine simulazione";
    fine <= true;
    wait;
  end process;

end architecture sim;
